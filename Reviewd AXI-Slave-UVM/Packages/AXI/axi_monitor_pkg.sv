package axi_monitor_pkg;

  import uvm_pkg::*;
  import parameters_pkg::*;
  import axi_transaction_pkg::*;
  `include "uvm_macros.svh"

  // ===========================================================================
  // AXI4 monitor: passive, only samples the interface
  //
  // The write channels (AW/W/B) and the read channels (AR/R) are watched by two
  // independent threads, so overlapping reads and writes are both captured.
  // Each completed burst is published once on mon_ap:
  //   write: after the B handshake   (address, data beats, BRESP)
  //   read : after the last R beat   (address, data beats, RRESP, RLAST)
  //
  // All signals are sampled on the rising edge of ACLK, where the DUT samples.
  // '===' is used in handshake tests so X/Z never counts as a handshake.
  //
  // Assumptions (true for this DUT and driver): AW comes before its W beats, and
  // one burst per channel at a time. A reset aborts the bursts in progress.
  // ===========================================================================
  class axi_monitor extends uvm_monitor;
    `uvm_component_utils(axi_monitor)

    uvm_analysis_port #(axi_transaction) mon_ap;
    virtual axi_if.MON                   mon_if;  // set by the agent from its config

    int unsigned                         trans_count;  // published bursts; also used as trans_id

    function new(string name = "axi_monitor", uvm_component parent);
      super.new(name, parent);
      mon_ap = new("mon_ap", this);
    endfunction

    function void end_of_elaboration_phase(uvm_phase phase);
      super.end_of_elaboration_phase(phase);
      if (mon_if == null) `uvm_fatal(get_type_name(), "mon_if not set by the agent")
    endfunction

    task run_phase(uvm_phase phase);
      fork
        watch(WRITE);
        watch(READ);
      join
    endtask

    // Collects bursts of one direction forever. A reset kills the burst in
    // progress, so a half-collected burst is never published or mixed with the
    // next one.
    task watch(operation_t dir);
      forever begin
        fork
          if (dir == WRITE) collect_write();
          else collect_read();
          @(negedge mon_if.ARESETn);
        join_any
        disable fork;
      end
    endtask

    // Publishes the burst with a unique, increasing ID
    function void publish(axi_transaction tr);
      tr.trans_id = trans_count++;
      `uvm_info(get_type_name(), $sformatf(
                "#%0d %s addr=0x%04h len=%0d resp=%0d",
                tr.trans_id,
                tr.op.name(),
                (tr.op == WRITE) ? tr.AWADDR : tr.ARADDR,
                (tr.op == WRITE) ? tr.AWLEN : tr.ARLEN,
                (tr.op == WRITE) ? tr.BRESP : tr.RRESP
                ), UVM_HIGH)
      mon_ap.write(tr);
    endfunction

    extern task collect_write();
    extern task collect_read();
  endclass

  // ---------------------------------------------------------------------------
  // One write burst: AW handshake, AWLEN+1 W handshakes, B handshake
  // ---------------------------------------------------------------------------
  task axi_monitor::collect_write();
    axi_transaction tr = axi_transaction::type_id::create("wr_tr");

    do
      @(posedge mon_if.ACLK);
    while (!(mon_if.ARESETn === 1'b1 && mon_if.AWVALID === 1'b1 && mon_if.AWREADY === 1'b1));
    tr.op     = WRITE;
    tr.AWADDR = mon_if.AWADDR;
    tr.AWLEN  = mon_if.AWLEN;
    tr.AWSIZE = mon_if.AWSIZE;
    tr.WDATA  = new[tr.AWLEN + 1];

    foreach (tr.WDATA[beat]) begin
      do @(posedge mon_if.ACLK); while (!(mon_if.WVALID === 1'b1 && mon_if.WREADY === 1'b1));
      tr.WDATA[beat] = mon_if.WDATA;
    end

    do @(posedge mon_if.ACLK); while (!(mon_if.BVALID === 1'b1 && mon_if.BREADY === 1'b1));
    tr.BRESP = mon_if.BRESP;

    publish(tr);
  endtask

  // ---------------------------------------------------------------------------
  // One read burst: AR handshake, ARLEN+1 R handshakes.
  // RLAST and RRESP are checked on every beat here, because only the monitor
  // knows the beat number; the published RLAST/RRESP are the last beat's.
  // ---------------------------------------------------------------------------
  task axi_monitor::collect_read();
    axi_transaction tr = axi_transaction::type_id::create("rd_tr");

    do
      @(posedge mon_if.ACLK);
    while (!(mon_if.ARESETn === 1'b1 && mon_if.ARVALID === 1'b1 && mon_if.ARREADY === 1'b1));
    tr.op     = READ;
    tr.ARADDR = mon_if.ARADDR;
    tr.ARLEN  = mon_if.ARLEN;
    tr.ARSIZE = mon_if.ARSIZE;
    tr.RDATA  = new[tr.ARLEN + 1];

    foreach (tr.RDATA[beat]) begin
      do @(posedge mon_if.ACLK); while (!(mon_if.RVALID === 1'b1 && mon_if.RREADY === 1'b1));
      tr.RDATA[beat] = mon_if.RDATA;

      // RLAST must be high on the last beat only
      if (mon_if.RLAST !== (beat == tr.ARLEN))
        `uvm_error(get_type_name(), $sformatf(
                   "RLAST=%b on beat %0d of a %0d-beat read at 0x%04h",
                   mon_if.RLAST,
                   beat,
                   tr.ARLEN + 1,
                   tr.ARADDR
                   ))

      // Legality is decided per burst, so every beat carries the same response
      if (beat > 0 && mon_if.RRESP !== tr.RRESP)
        `uvm_error(get_type_name(), $sformatf(
                   "RRESP changed from %0d to %0d on beat %0d at 0x%04h",
                   tr.RRESP,
                   mon_if.RRESP,
                   beat,
                   tr.ARADDR
                   ))

      tr.RRESP = mon_if.RRESP;
      tr.RLAST = mon_if.RLAST;
    end

    publish(tr);
  endtask

endpackage

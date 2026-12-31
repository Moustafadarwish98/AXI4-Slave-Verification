package axi_driver_pkg;

  import uvm_pkg::*;
  import parameters_pkg::*;
  import axi_transaction_pkg::*;
  `include "uvm_macros.svh"

  // ===========================================================================
  // AXI4 master driver: one transaction at a time
  //
  // Timing convention
  //   - Outputs change on the falling edge; the DUT samples on the rising edge.
  //     Every signal gets half a cycle of setup, so there is no race with the
  //     DUT's posedge logic.
  //   - A handshake is the rising edge where VALID and READY are both 1:
  //         do @(posedge ACLK); while (!READY);   // exits on the handshake edge
  //     The DUT updates READY with non-blocking assignments, so at that edge the
  //     driver reads the same (old) value the DUT used.
  //   - Every channel block starts and ends at a falling edge, so the next block
  //     can drive immediately.
  //
  // axi_write() and axi_read() each drive only their own channels' signals, so a
  // derived driver can run them in parallel (see axi_driver_overlap).
  // ===========================================================================
  class axi_driver extends uvm_driver #(axi_transaction);
    `uvm_component_utils(axi_driver)

    virtual axi_if.TB drv_if;  // set by the agent from its config

    function new(string name = "axi_driver", uvm_component parent);
      super.new(name, parent);
    endfunction

    function void end_of_elaboration_phase(uvm_phase phase);
      super.end_of_elaboration_phase(phase);
      if (drv_if == null) `uvm_fatal(get_type_name(), "drv_if not set by the agent")
    endfunction

    // get_next_item -> drive -> item_done. The sequence's finish_item() returns
    // when item_done() is called.
    task run_phase(uvm_phase phase);
      axi_transaction tr;
      drive_idle();
      drv_if.ARESETn <= 1'b0;  // power-on reset, released by the first reset item
      forever begin
        seq_item_port.get_next_item(tr);
        drive(tr);
        seq_item_port.item_done();
      end
    endtask

    // Decides how an item is executed. Here: completely, before returning.
    // Virtual so a derived driver (factory override) can schedule items
    // differently while reusing the channel tasks.
    virtual task drive(axi_transaction tr);
      if (!tr.ARESETn) do_reset();
      else if (tr.op == WRITE) axi_write(tr);
      else axi_read(tr);
    endtask

    // Returns when no transaction is in progress; the test calls it before
    // dropping its objection. Nothing to wait for here, because drive() only
    // returns once the transaction is complete.
    virtual task wait_idle();
    endtask

    extern function void drive_idle();
    extern task do_reset();
    extern task axi_write(axi_transaction tr);
    extern task axi_read(axi_transaction tr);
  endclass

  // All VALID/READY outputs low
  function void axi_driver::drive_idle();
    drv_if.AWVALID <= 1'b0;
    drv_if.WVALID  <= 1'b0;
    drv_if.WLAST   <= 1'b0;
    drv_if.BREADY  <= 1'b0;
    drv_if.ARVALID <= 1'b0;
    drv_if.RREADY  <= 1'b0;
  endfunction

  // Active-low reset for two cycles, with all channels idle
  task axi_driver::do_reset();
    `uvm_info(get_type_name(), "Reset", UVM_MEDIUM)
    @(negedge drv_if.ACLK);
    drv_if.ARESETn <= 1'b0;
    drive_idle();
    repeat (2) @(negedge drv_if.ACLK);
    drv_if.ARESETn <= 1'b1;
    @(negedge drv_if.ACLK);
  endtask

  // ---------------------------------------------------------------------------
  // Write burst: AW handshake, AWLEN+1 W beats, B handshake
  // ---------------------------------------------------------------------------
  task axi_driver::axi_write(axi_transaction tr);
    `uvm_info(get_type_name(), $sformatf("WRITE addr=0x%04h len=%0d", tr.AWADDR, tr.AWLEN),
              UVM_HIGH)

    // Write address
    @(negedge drv_if.ACLK);
    drv_if.AWADDR  <= tr.AWADDR;
    drv_if.AWLEN   <= tr.AWLEN;
    drv_if.AWSIZE  <= tr.AWSIZE;
    drv_if.AWVALID <= 1'b1;
    do @(posedge drv_if.ACLK); while (!drv_if.AWREADY);
    @(negedge drv_if.ACLK);
    drv_if.AWVALID <= 1'b0;

    // Write data. Back-to-back beats keep WVALID high; wvalid_delay inserts idle
    // cycles (WVALID low) before a beat.
    for (int beat = 0; beat <= tr.AWLEN; beat++) begin
      if (tr.wvalid_delay > 0) begin
        drv_if.WVALID <= 1'b0;
        repeat (tr.wvalid_delay) @(negedge drv_if.ACLK);
      end
      drv_if.WDATA  <= tr.WDATA[beat];
      drv_if.WLAST  <= (beat == tr.AWLEN);
      drv_if.WVALID <= 1'b1;
      do @(posedge drv_if.ACLK); while (!drv_if.WREADY);
      @(negedge drv_if.ACLK);
    end
    drv_if.WVALID <= 1'b0;
    drv_if.WLAST  <= 1'b0;

    // Write response. BREADY may rise before BVALID (legal: READY may wait for
    // VALID or come first), so both orders are exercised.
    repeat (tr.bready_delay) @(negedge drv_if.ACLK);
    drv_if.BREADY <= 1'b1;
    do @(posedge drv_if.ACLK); while (!drv_if.BVALID);
    @(negedge drv_if.ACLK);
    drv_if.BREADY <= 1'b0;
  endtask

  // ---------------------------------------------------------------------------
  // Read burst: AR handshake, ARLEN+1 R beats.
  // The driver only paces RREADY; the monitor records the data.
  // ---------------------------------------------------------------------------
  task axi_driver::axi_read(axi_transaction tr);
    `uvm_info(get_type_name(), $sformatf("READ  addr=0x%04h len=%0d", tr.ARADDR, tr.ARLEN),
              UVM_HIGH)

    // Read address
    @(negedge drv_if.ACLK);
    drv_if.ARADDR  <= tr.ARADDR;
    drv_if.ARLEN   <= tr.ARLEN;
    drv_if.ARSIZE  <= tr.ARSIZE;
    drv_if.ARVALID <= 1'b1;
    do @(posedge drv_if.ACLK); while (!drv_if.ARREADY);
    @(negedge drv_if.ACLK);
    drv_if.ARVALID <= 1'b0;

    // Read data, one handshake per beat. rready_delay holds RREADY low before a beat.
    for (int beat = 0; beat <= tr.ARLEN; beat++) begin
      if (tr.rready_delay > 0) begin
        drv_if.RREADY <= 1'b0;
        repeat (tr.rready_delay) @(negedge drv_if.ACLK);
      end
      drv_if.RREADY <= 1'b1;
      do @(posedge drv_if.ACLK); while (!drv_if.RVALID);
      @(negedge drv_if.ACLK);
    end
    drv_if.RREADY <= 1'b0;
  endtask

endpackage

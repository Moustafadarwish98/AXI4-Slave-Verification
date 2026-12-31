package mem_monitor_pkg;

  import uvm_pkg::*;
  import parameters_pkg::*;
  import mem_transaction_pkg::*;
  `include "uvm_macros.svh"

  // ===========================================================================
  // Monitor on the slave's internal memory port (synchronous, 1-cycle read)
  //
  // Sampled on the rising edge, the same edge where the memory samples:
  //   - a write is complete on the edge it is issued
  //   - a read issued on edge N has its data on mem_rdata at edge N+1,
  //     so the read is published one edge later, with its address remembered
  // A read and a new command can appear on the same edge (back-to-back
  // accesses): the pending read is published first, then the new command.
  // ===========================================================================
  class mem_monitor extends uvm_monitor;
    `uvm_component_utils(mem_monitor)

    uvm_analysis_port #(mem_transaction) mon_ap;
    virtual mem_if.MON                   mon_if;

    function new(string name = "mem_monitor", uvm_component parent);
      super.new(name, parent);
      mon_ap = new("mon_ap", this);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual mem_if.MON)::get(this, "", "mon_if", mon_if))
        `uvm_fatal(get_type_name(), "Virtual interface 'mon_if' not found in config_db")
    endfunction

    task run_phase(uvm_phase phase);
      bit                        rd_pending;  // a read was issued on the previous edge
      logic [MEM_ADDR_WIDTH-1:0] rd_addr;

      forever begin
        @(posedge mon_if.clk);

        if (mon_if.rst_n !== 1'b1) begin
          rd_pending = 1'b0;
          continue;
        end

        if (rd_pending) begin
          publish(1'b0, rd_addr, '0, mon_if.mem_rdata);
          rd_pending = 1'b0;
        end

        if (mon_if.mem_en === 1'b1) begin
          if (mon_if.mem_we === 1'b1) begin
            publish(1'b1, mon_if.mem_addr, mon_if.mem_wdata, '0);
          end else begin
            rd_pending = 1'b1;
            rd_addr    = mon_if.mem_addr;
          end
        end
      end
    endtask

    function void publish(logic we, logic [MEM_ADDR_WIDTH-1:0] addr,
                          logic [DATA_WIDTH-1:0] wdata, logic [DATA_WIDTH-1:0] rdata);
      mem_transaction tr = mem_transaction::type_id::create("mem_tr");
      tr.mem_we    = we;
      tr.mem_addr  = addr;
      tr.mem_wdata = wdata;
      tr.mem_rdata = rdata;
      `uvm_info(get_type_name(), tr.convert2string(), UVM_HIGH)
      mon_ap.write(tr);
    endfunction

  endclass

endpackage

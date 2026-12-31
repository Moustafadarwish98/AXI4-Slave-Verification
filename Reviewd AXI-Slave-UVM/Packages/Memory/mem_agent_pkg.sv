package mem_agent_pkg;

  import uvm_pkg::*;
  import mem_transaction_pkg::*;
  import mem_monitor_pkg::*;
  `include "uvm_macros.svh"

  // ===========================================================================
  // Passive agent on the slave's internal memory port.
  // The AXI slave drives the memory, so the testbench has nothing to drive here:
  // the agent is passive by construction and reports itself as such.
  // ===========================================================================
  class mem_agent extends uvm_agent;
    `uvm_component_utils(mem_agent)

    mem_monitor                          mon;
    uvm_analysis_port #(mem_transaction) ap;   // every memory access observed

    function new(string name = "mem_agent", uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      ap  = new("ap", this);
      mon = mem_monitor::type_id::create("mon", this);
    endfunction

    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      mon.mon_ap.connect(ap);
    endfunction

    virtual function uvm_active_passive_enum get_is_active();
      return UVM_PASSIVE;
    endfunction

  endclass

endpackage

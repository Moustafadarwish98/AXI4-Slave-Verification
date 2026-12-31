package axi_agent_pkg;

  import uvm_pkg::*;
  import axi_transaction_pkg::*;
  import axi_agent_cfg_pkg::*;
  import axi_sequencer_pkg::*;
  import axi_driver_pkg::*;
  import axi_monitor_pkg::*;
  `include "uvm_macros.svh"

  // ===========================================================================
  // AXI master agent
  //   active : sequencer + driver + monitor (generates traffic)
  //   passive: monitor only (observes a bus driven by someone else)
  // Everything the agent needs comes in one axi_agent_cfg object ("cfg" in
  // config_db). The agent copies cfg.is_active into the inherited is_active, so
  // get_is_active() and this code always agree, and hands cfg.vif to its
  // driver and monitor.
  // Users of the agent connect to 'ap', not to the monitor inside it.
  // ===========================================================================
  class axi_agent extends uvm_agent;
    `uvm_component_utils(axi_agent)

    axi_agent_cfg                        cfg;
    axi_sequencer                        sqr;
    axi_driver                           drv;
    axi_monitor                          mon;
    uvm_analysis_port #(axi_transaction) ap;  // every burst the monitor observes

    function new(string name = "axi_agent", uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(axi_agent_cfg)::get(this, "", "cfg", cfg))
        `uvm_fatal(get_type_name(), "axi_agent_cfg 'cfg' not found in config_db")
      if (cfg.vif == null) `uvm_fatal(get_type_name(), "cfg.vif is null")
      is_active = cfg.is_active;  // the inherited field: one source of truth

      ap = new("ap", this);
      mon = axi_monitor::type_id::create("mon", this);
      mon.mon_if = cfg.vif;
      if (get_is_active() == UVM_ACTIVE) begin
        sqr = axi_sequencer::type_id::create("sqr", this);
        drv = axi_driver::type_id::create("drv", this);  // factory: may be an override
        drv.drv_if = cfg.vif;
      end
    endfunction

    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      mon.mon_ap.connect(ap);
      if (get_is_active() == UVM_ACTIVE) drv.seq_item_port.connect(sqr.seq_item_export);
    endfunction

  endclass

endpackage

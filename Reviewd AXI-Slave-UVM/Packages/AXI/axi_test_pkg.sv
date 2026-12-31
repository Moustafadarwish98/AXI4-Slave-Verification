package axi_test_pkg;

  import uvm_pkg::*;
  import axi_agent_cfg_pkg::*;
  import axi_driver_pkg::*;
  import axi_driver_overlap_pkg::*;
  import axi_sequence_pkg::*;
  import axi_rst_sequence_pkg::*;
  import axi_env_pkg::*;
  `include "uvm_macros.svh"

  // ===========================================================================
  // axi_test: reset, then the main sequence, one transaction at a time.
  // ===========================================================================
  class axi_test extends uvm_test;
    `uvm_component_utils(axi_test)

    axi_env       env;
    axi_agent_cfg axi_cfg;

    function new(string name = "axi_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);

      axi_cfg = axi_agent_cfg::type_id::create("axi_cfg");
      if (!uvm_config_db#(virtual axi_if)::get(this, "", "axi_vif", axi_cfg.vif))
        `uvm_fatal(get_type_name(), "Virtual interface 'axi_vif' not found in config_db")
      axi_cfg.is_active = UVM_ACTIVE;
      uvm_config_db#(axi_agent_cfg)::set(this, "env.agt", "cfg", axi_cfg);

      env = axi_env::type_id::create("env", this);
    endfunction

    function void end_of_elaboration_phase(uvm_phase phase);
      super.end_of_elaboration_phase(phase);
      uvm_top.print_topology();
    endfunction

    task run_phase(uvm_phase phase);
      axi_rst_sequence rst_seq = axi_rst_sequence::type_id::create("rst_seq");
      axi_sequence     seq = axi_sequence::type_id::create("seq");

      phase.raise_objection(this);
      rst_seq.start(env.agt.sqr);
      seq.start(env.agt.sqr);
      env.agt.drv.wait_idle();  // the last burst may still be on the bus
      phase.drop_objection(this);
    endtask

  endclass

  // ===========================================================================
  // axi_test_overlap: same stimulus, but the factory replaces the driver with
  // axi_driver_overlap, so reads and writes run on the bus at the same time.
  // ===========================================================================
  class axi_test_overlap extends axi_test;
    `uvm_component_utils(axi_test_overlap)

    function new(string name = "axi_test_overlap", uvm_component parent = null);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      set_type_override_by_type(axi_driver::get_type(), axi_driver_overlap::get_type());
      super.build_phase(phase);
    endfunction

  endclass

endpackage

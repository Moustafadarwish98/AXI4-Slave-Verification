package axi_agent_cfg_pkg;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  // ===========================================================================
  // Configuration of one axi_agent, built by the test and passed to the agent
  // through config_db as a single object.
  //   is_active : UVM_ACTIVE (sequencer + driver + monitor) or UVM_PASSIVE
  //   vif       : the agent's interface; the agent hands it to the driver (TB
  //               modport) and the monitor (MON modport), so they do no lookups
  // ===========================================================================
  class axi_agent_cfg extends uvm_object;
    `uvm_object_utils(axi_agent_cfg)

    uvm_active_passive_enum is_active = UVM_ACTIVE;
    virtual axi_if          vif;

    function new(string name = "axi_agent_cfg");
      super.new(name);
    endfunction

    function string convert2string();
      string vif_state = (vif == null) ? "null" : "set";
      return $sformatf("is_active=%s vif=%s", is_active.name(), vif_state);
    endfunction

  endclass

endpackage

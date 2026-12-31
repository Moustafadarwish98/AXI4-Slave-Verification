package axi_env_pkg;

  import uvm_pkg::*;
  import axi_agent_pkg::*;
  import mem_agent_pkg::*;
  import axi_scoreboard_pkg::*;
  import axi_coverage_pkg::*;
  import mem_scoreboard_pkg::*;
  import mem_coverage_pkg::*;
  `include "uvm_macros.svh"

  // ===========================================================================
  // Environment
  //   agt  : AXI master agent (active in the tests) -> sb, cov
  //   agt2 : passive agent on the slave's internal memory port -> mem_sb, mem_cov
  // The agents get their configuration directly from config_db (set by the test
  // for agt, by the top for agt2's interface); the env only builds and connects.
  // ===========================================================================
  class axi_env extends uvm_env;
    `uvm_component_utils(axi_env)

    axi_agent      agt;
    mem_agent      agt2;
    axi_scoreboard sb;
    axi_coverage   cov;
    mem_scoreboard mem_sb;
    mem_coverage   mem_cov;

    function new(string name = "axi_env", uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      agt     = axi_agent::type_id::create("agt", this);
      agt2    = mem_agent::type_id::create("agt2", this);
      sb      = axi_scoreboard::type_id::create("sb", this);
      cov     = axi_coverage::type_id::create("cov", this);
      mem_sb  = mem_scoreboard::type_id::create("mem_sb", this);
      mem_cov = mem_coverage::type_id::create("mem_cov", this);
    endfunction

    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      agt.ap.connect(sb.analysis_export);
      agt.ap.connect(cov.analysis_export);
      agt2.ap.connect(mem_sb.analysis_export);
      agt2.ap.connect(mem_cov.analysis_export);
    endfunction

  endclass

endpackage

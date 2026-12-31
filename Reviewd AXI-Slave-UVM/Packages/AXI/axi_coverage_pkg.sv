package axi_coverage_pkg;

  import uvm_pkg::*;
  import parameters_pkg::*;
  import axi_transaction_pkg::*;
  `include "uvm_macros.svh"

  // ===========================================================================
  // AXI functional coverage, sampled once per burst published by the monitor.
  // Write fields are only sampled on writes and read fields only on reads
  // ('iff'), so a read never covers a write bin and the reverse.
  // ===========================================================================
  class axi_coverage extends uvm_subscriber #(axi_transaction);
    `uvm_component_utils(axi_coverage)

    axi_transaction trans;  // the burst being sampled

    covergroup axi_cvg;
      option.per_instance = 1;

      cp_operation: coverpoint trans.op {bins write = {WRITE}; bins read = {READ};}

      // Burst length (LEN = beats - 1)
      cp_awlen: coverpoint trans.AWLEN iff (trans.op == WRITE) {
        bins single = {0};
        bins short_len = {[1 : 3]};
        bins medium_len = {[4 : 7]};
        bins long_len = {[8 : 15]};
      }

      cp_arlen: coverpoint trans.ARLEN iff (trans.op == READ) {
        bins single = {0};
        bins short_len = {[1 : 3]};
        bins medium_len = {[4 : 7]};
        bins long_len = {[8 : 15]};
      }

      // Responses: OKAY for legal bursts, SLVERR for illegal ones
      cp_bresp: coverpoint trans.BRESP iff (trans.op == WRITE) {
        bins okay = {2'b00}; bins slverr = {2'b10};
      }

      cp_rresp: coverpoint trans.RRESP iff (trans.op == READ) {
        bins okay = {2'b00}; bins slverr = {2'b10};
      }

      // Every burst length with both responses
      cross_write_resp: cross cp_awlen, cp_bresp;
      cross_read_resp: cross cp_arlen, cp_rresp;
    endgroup
    function new(string name = "axi_coverage", uvm_component parent);
      super.new(name, parent);
      axi_cvg = new();
    endfunction

    // Called by the monitor's analysis port for every completed burst
    function void write(axi_transaction t);
      trans = t;
      axi_cvg.sample();
    endfunction

    function void report_phase(uvm_phase phase);
      super.report_phase(phase);
      `uvm_info(get_type_name(), $sformatf("AXI coverage: %0.2f%%", axi_cvg.get_inst_coverage()),
                UVM_NONE)
    endfunction

  endclass

endpackage

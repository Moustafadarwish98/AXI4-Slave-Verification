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

    // Why a burst is illegal (spec rules), computed in write() before sampling
    typedef enum {LEGAL, OUT_OF_RANGE, CROSSES_4K} burst_kind_e;
    burst_kind_e kind;
    int unsigned addr, len;  // the burst's address and length, whatever its direction

    covergroup axi_cvg;
      option.per_instance = 1;

      cp_operation: coverpoint trans.op {
        bins write = {WRITE};
        bins read  = {READ};
      }

      // Burst length (LEN = beats - 1)
      cp_awlen: coverpoint trans.AWLEN iff (trans.op == WRITE) {
        bins single     = {0};
        bins short_len  = {[1 : 3]};
        bins medium_len = {[4 : 7]};
        bins long_len   = {[8 : 15]};
      }

      cp_arlen: coverpoint trans.ARLEN iff (trans.op == READ) {
        bins single     = {0};
        bins short_len  = {[1 : 3]};
        bins medium_len = {[4 : 7]};
        bins long_len   = {[8 : 15]};
      }

      // Responses: OKAY for legal bursts, SLVERR for illegal ones
      cp_bresp: coverpoint trans.BRESP iff (trans.op == WRITE) {
        bins okay   = {2'b00};
        bins slverr = {2'b10};
      }

      cp_rresp: coverpoint trans.RRESP iff (trans.op == READ) {
        bins okay   = {2'b00};
        bins slverr = {2'b10};
      }

      // Every burst length with both responses
      cross_write_resp: cross cp_awlen, cp_bresp;
      cross_read_resp:  cross cp_arlen, cp_rresp;

      // Each reason for SLVERR, for writes and for reads
      cp_illegal_kind: coverpoint kind {
        bins out_of_range = {OUT_OF_RANGE};
        bins crosses_4k   = {CROSSES_4K};
      }
      cross_op_illegal_kind: cross cp_operation, cp_illegal_kind;

      // A legal burst whose last beat is the last word of the memory
      cp_ends_at_last_word: coverpoint ((addr >> 2) + len) iff (kind == LEGAL) {
        bins last_word = {MEMORY_DEPTH - 1};
      }
      cross_op_last_word: cross cp_operation, cp_ends_at_last_word;
    endgroup

    function new(string name = "axi_coverage", uvm_component parent);
      super.new(name, parent);
      axi_cvg = new();
    endfunction

    // Called by the monitor's analysis port for every completed burst
    function void write(axi_transaction t);
      trans = t;
      addr  = (t.op == WRITE) ? t.AWADDR : t.ARADDR;
      len   = (t.op == WRITE) ? t.AWLEN  : t.ARLEN;
      kind  = get_kind(addr, len);
      axi_cvg.sample();
    endfunction

    // Starts outside the 4 KB memory, or crosses a 4 KB boundary (32-bit beats)
    function burst_kind_e get_kind(int unsigned addr, int unsigned len);
      if ((addr >> 2) >= MEMORY_DEPTH)             return OUT_OF_RANGE;
      if ((addr % 4096) + (len + 1) * 4 > 4096)    return CROSSES_4K;
      return LEGAL;
    endfunction

    function void report_phase(uvm_phase phase);
      super.report_phase(phase);
      `uvm_info(get_type_name(), $sformatf("AXI coverage: %0.2f%%", axi_cvg.get_inst_coverage()),
                UVM_NONE)
    endfunction

  endclass

endpackage

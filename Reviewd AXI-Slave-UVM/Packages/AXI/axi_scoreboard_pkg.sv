package axi_scoreboard_pkg;

  import uvm_pkg::*;
  import parameters_pkg::*;
  import axi_transaction_pkg::*;
  `include "uvm_macros.svh"

  // ===========================================================================
  // End-to-end scoreboard for the AXI4 slave
  //
  // Reference model, written from the specification and never from DUT outputs:
  //   - a burst is legal if it lies entirely inside the memory and does not
  //     cross a 4 KB boundary; legal -> OKAY, illegal -> SLVERR, no memory access
  //   - golden memory: written by every legal write, compared on every legal read
  //   - an illegal read returns zero data (this DUT's specification)
  //   - the memory starts at zero and is not cleared by reset (only the control
  //     logic is reset), so the golden memory is not cleared either
  //
  // Transactions arrive in completion order. That is safe because a read never
  // runs together with a write to the same addresses (driver rule; AXI defines
  // no ordering between the read and write channels), so the order of
  // non-overlapping bursts does not change the expected data.
  //
  // The transaction object is shared with every subscriber: it is only read here.
  // ===========================================================================
  class axi_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(axi_scoreboard)

    uvm_analysis_imp #(axi_transaction, axi_scoreboard) analysis_export;

    localparam logic [1:0] OKAY = 2'b00, SLVERR = 2'b10;
    localparam int BYTES_PER_WORD = DATA_WIDTH / 8;

    logic [DATA_WIDTH-1:0] golden_mem[MEMORY_DEPTH];
    int unsigned n_writes, n_reads, n_illegal, n_errors;

    function new(string name = "axi_scoreboard", uvm_component parent);
      super.new(name, parent);
      analysis_export = new("analysis_export", this);
      foreach (golden_mem[i]) golden_mem[i] = '0;
    endfunction

    // Called by the monitor's analysis port for every completed burst
    function void write(axi_transaction tr);
      if (tr.op == WRITE) check_write(tr);
      else check_read(tr);
    endfunction

    // Spec rule: whole burst inside the memory, and no 4 KB boundary crossing
    function bit is_legal(int unsigned addr, int unsigned len, int unsigned size);
      int unsigned bytes = (len + 1) << size;
      int unsigned last = addr + bytes - 1;
      return (last < MEMORY_DEPTH * BYTES_PER_WORD) && ((addr % 4096) + bytes <= 4096);
    endfunction

    function void check_write(axi_transaction tr);
      bit         legal = is_legal(tr.AWADDR, tr.AWLEN, tr.AWSIZE);
      logic [1:0] exp_resp = legal ? OKAY : SLVERR;

      n_writes++;
      if (!legal) n_illegal++;

      if (tr.BRESP !== exp_resp)
        mismatch(tr, $sformatf("BRESP=%0d, expected %0d", tr.BRESP, exp_resp));

      // The model follows the specification, not the DUT's response
      if (legal) foreach (tr.WDATA[beat]) golden_mem[(tr.AWADDR>>2)+beat] = tr.WDATA[beat];
    endfunction

    function void check_read(axi_transaction tr);
      bit                    legal = is_legal(tr.ARADDR, tr.ARLEN, tr.ARSIZE);
      logic [           1:0] exp_resp = legal ? OKAY : SLVERR;
      logic [DATA_WIDTH-1:0] exp_data;

      n_reads++;
      if (!legal) n_illegal++;

      if (tr.RRESP !== exp_resp)
        mismatch(tr, $sformatf("RRESP=%0d, expected %0d", tr.RRESP, exp_resp));

      foreach (tr.RDATA[beat]) begin
        exp_data = legal ? golden_mem[(tr.ARADDR>>2)+beat] : '0;
        if (tr.RDATA[beat] !== exp_data)
          mismatch(tr, $sformatf(
                   "beat %0d RDATA=0x%08h, expected 0x%08h", beat, tr.RDATA[beat], exp_data));
      end
    endfunction

    function void mismatch(axi_transaction tr, string what);
      n_errors++;
      `uvm_error(get_type_name(), $sformatf(
                 "#%0d %s addr=0x%04h len=%0d: %s",
                 tr.trans_id,
                 tr.op.name(),
                 (tr.op == WRITE) ? tr.AWADDR : tr.ARADDR,
                 (tr.op == WRITE) ? tr.AWLEN : tr.ARLEN,
                 what
                 ))
    endfunction

    function void report_phase(uvm_phase phase);
      super.report_phase(phase);
      `uvm_info(get_type_name(), $sformatf(
                "checked %0d writes, %0d reads (%0d illegal): %0d mismatches",
                n_writes,
                n_reads,
                n_illegal,
                n_errors
                ), UVM_NONE)
      // A scoreboard that saw nothing must not let the test pass
      if (n_writes + n_reads == 0) `uvm_error(get_type_name(), "No transactions were checked")
    endfunction

  endclass

endpackage

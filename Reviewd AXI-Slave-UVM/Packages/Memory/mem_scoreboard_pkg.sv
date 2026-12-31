package mem_scoreboard_pkg;

  import uvm_pkg::*;
  import parameters_pkg::*;
  import mem_transaction_pkg::*;
  `include "uvm_macros.svh"

  // ===========================================================================
  // Block-level check of the internal memory: every read returns the last value
  // written to that word. It proves the memory stores and returns data
  // correctly; it cannot tell whether the slave sent it the right commands
  // (that is the end-to-end axi_scoreboard's job).
  // ===========================================================================
  class mem_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(mem_scoreboard)

    uvm_analysis_imp #(mem_transaction, mem_scoreboard) analysis_export;

    logic [DATA_WIDTH-1:0] golden_mem[MEMORY_DEPTH];
    int unsigned n_writes, n_reads, n_errors;

    function new(string name = "mem_scoreboard", uvm_component parent);
      super.new(name, parent);
      analysis_export = new("analysis_export", this);
      foreach (golden_mem[i]) begin
        golden_mem[i] = '0;  // the memory starts at zero
      end
    endfunction

    function void write(mem_transaction tr);
      if (tr.mem_we) begin
        n_writes++;
        golden_mem[tr.mem_addr] = tr.mem_wdata;
      end else begin
        n_reads++;
        if (tr.mem_rdata !== golden_mem[tr.mem_addr]) begin
          n_errors++;
          `uvm_error(get_type_name(), $sformatf("word 0x%03h read 0x%08h, expected 0x%08h",
                                                tr.mem_addr, tr.mem_rdata, golden_mem[tr.mem_addr]))
        end
      end
    endfunction

    function void report_phase(uvm_phase phase);
      super.report_phase(phase);
      `uvm_info(get_type_name(), $sformatf(
                "checked %0d writes, %0d reads: %0d mismatches", n_writes, n_reads, n_errors),
                UVM_NONE)
    endfunction

  endclass

endpackage

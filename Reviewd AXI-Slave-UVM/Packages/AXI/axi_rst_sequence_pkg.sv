package axi_rst_sequence_pkg;

  import uvm_pkg::*;
  import axi_transaction_pkg::*;
  `include "uvm_macros.svh"

  // One reset item: the driver holds ARESETn low for two cycles with all
  // channels idle. Started by the test before the main sequence.
  class axi_rst_sequence extends uvm_sequence #(axi_transaction);
    `uvm_object_utils(axi_rst_sequence)

    function new(string name = "axi_rst_sequence");
      super.new(name);
    endfunction

    task body();
      axi_transaction tr = axi_transaction::type_id::create("reset_tr");
      start_item(tr);
      tr.ARESETn = 1'b0;  // not randomized: only the reset flag matters
      finish_item(tr);
    endtask

  endclass

endpackage

package axi_sequencer_pkg;

  import uvm_pkg::*;
  import axi_transaction_pkg::*;

  // The standard uvm_sequencer already provides everything this testbench needs:
  // arbitration between sequences and the seq_item_export the driver connects to.
  // A typedef gives the type one name for the agent and the test, without an
  // empty class to maintain.
  typedef uvm_sequencer #(axi_transaction) axi_sequencer;

endpackage

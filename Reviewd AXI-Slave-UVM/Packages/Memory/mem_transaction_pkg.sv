package mem_transaction_pkg;

  import uvm_pkg::*;
  import parameters_pkg::*;
  `include "uvm_macros.svh"

  // One access on the slave's internal memory port, as seen by mem_monitor.
  // Only enabled cycles become transactions, so there is no enable field.
  class mem_transaction extends uvm_sequence_item;

    logic                      mem_we;     // 1: write, 0: read
    logic [MEM_ADDR_WIDTH-1:0] mem_addr;   // word index
    logic [    DATA_WIDTH-1:0] mem_wdata;  // writes only
    logic [    DATA_WIDTH-1:0] mem_rdata;  // reads only (returned one cycle later)

    `uvm_object_utils_begin(mem_transaction)
      `uvm_field_int(mem_we, UVM_DEFAULT)
      `uvm_field_int(mem_addr, UVM_DEFAULT)
      `uvm_field_int(mem_wdata, UVM_DEFAULT)
      `uvm_field_int(mem_rdata, UVM_DEFAULT)
    `uvm_object_utils_end

    function new(string name = "mem_transaction");
      super.new(name);
    endfunction

    function string convert2string();
      return mem_we ? $sformatf("MEM WRITE word=0x%03h data=0x%08h", mem_addr, mem_wdata)
                    : $sformatf("MEM READ  word=0x%03h data=0x%08h", mem_addr, mem_rdata);
    endfunction

  endclass

endpackage

interface mem_if #(
    parameter int MEMORY_DEPTH = parameters_pkg::MEMORY_DEPTH, // REVIEW: never used inside the interface
    parameter int DATA_WIDTH = parameters_pkg::DATA_WIDTH,
    parameter int MEM_ADDR_WIDTH = parameters_pkg::MEM_ADDR_WIDTH
);
  // bit rst_n;                 // REVIEW: 2-state hides X/Z coming from the DUT
  // bit clk;
  // bit mem_we;
  // bit mem_en;
  logic rst_n;
  logic clk;
  logic mem_we;
  logic mem_en;
  logic [MEM_ADDR_WIDTH-1:0] mem_addr;
  logic [DATA_WIDTH-1:0] mem_wdata;
  logic [DATA_WIDTH-1:0] mem_rdata;

  modport DUT(
      input clk,
      input rst_n,
      input mem_addr,
      input mem_wdata,
      output mem_rdata,
      input mem_we,
      input mem_en
  );
  modport TB(
      input clk,
      output rst_n,
      output mem_addr,
      output mem_wdata,
      input mem_rdata,
      output mem_we,
      output mem_en
  );
  modport MON(
      input clk,
      input rst_n,
      input mem_addr,
      input mem_wdata,
      input mem_rdata,
      input mem_we,
      input mem_en
  );

endinterface  //mem_interface

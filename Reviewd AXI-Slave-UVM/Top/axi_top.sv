// =============================================================================
// Testbench top: clock, interfaces, DUT, assertions, and the start of UVM.
// The test is chosen with +UVM_TESTNAME (default: axi_test).
// =============================================================================
module axi_top;

  import uvm_pkg::*;
  import parameters_pkg::*;
  import axi_test_pkg::*;  // registers the tests with the factory

  axi_if axi_if ();
  mem_if mem_if ();

  // 100 MHz clock
  initial begin
    axi_if.ACLK = 1'b0;
    forever #5 axi_if.ACLK = ~axi_if.ACLK;
  end

  // ---------------------------------------------------------------------------
  // DUT
  // ---------------------------------------------------------------------------
  axi4_fixed #(
      .DATA_WIDTH  (DATA_WIDTH),
      .ADDR_WIDTH  (ADDR_WIDTH),
      .MEMORY_DEPTH(MEMORY_DEPTH)
  ) dut (
      .ACLK   (axi_if.ACLK),
      .ARESETn(axi_if.ARESETn),

      .AWADDR (axi_if.AWADDR),
      .AWLEN  (axi_if.AWLEN),
      .AWSIZE (axi_if.AWSIZE),
      .AWVALID(axi_if.AWVALID),
      .AWREADY(axi_if.AWREADY),

      .WDATA (axi_if.WDATA),
      .WVALID(axi_if.WVALID),
      .WLAST (axi_if.WLAST),
      .WREADY(axi_if.WREADY),

      .BRESP (axi_if.BRESP),
      .BVALID(axi_if.BVALID),
      .BREADY(axi_if.BREADY),

      .ARADDR (axi_if.ARADDR),
      .ARLEN  (axi_if.ARLEN),
      .ARSIZE (axi_if.ARSIZE),
      .ARVALID(axi_if.ARVALID),
      .ARREADY(axi_if.ARREADY),

      .RDATA (axi_if.RDATA),
      .RRESP (axi_if.RRESP),
      .RVALID(axi_if.RVALID),
      .RLAST (axi_if.RLAST),
      .RREADY(axi_if.RREADY)
  );

  // ---------------------------------------------------------------------------
  // Passive tap on the DUT's internal memory port, watched by the memory agent
  // ---------------------------------------------------------------------------
  assign mem_if.clk       = axi_if.ACLK;
  assign mem_if.rst_n     = axi_if.ARESETn;
  assign mem_if.mem_en    = dut.mem_en;
  assign mem_if.mem_we    = dut.mem_we;
  assign mem_if.mem_addr  = dut.mem_addr;
  assign mem_if.mem_wdata = dut.mem_wdata;
  assign mem_if.mem_rdata = dut.mem_rdata;

  // ---------------------------------------------------------------------------
  // Protocol assertions
  // ---------------------------------------------------------------------------
  axi4_slave_sva #(
      .ADDR_WIDTH  (ADDR_WIDTH),
      .DATA_WIDTH  (DATA_WIDTH),
      .MEMORY_DEPTH(MEMORY_DEPTH)
  ) u_axi4_sva (
      .ACLK   (axi_if.ACLK),
      .ARESETn(axi_if.ARESETn),
      .AWADDR (axi_if.AWADDR),
      .AWLEN  (axi_if.AWLEN),
      .AWSIZE (axi_if.AWSIZE),
      .AWVALID(axi_if.AWVALID),
      .AWREADY(axi_if.AWREADY),
      .WDATA  (axi_if.WDATA),
      .WVALID (axi_if.WVALID),
      .WLAST  (axi_if.WLAST),
      .WREADY (axi_if.WREADY),
      .BRESP  (axi_if.BRESP),
      .BVALID (axi_if.BVALID),
      .BREADY (axi_if.BREADY),
      .ARADDR (axi_if.ARADDR),
      .ARLEN  (axi_if.ARLEN),
      .ARSIZE (axi_if.ARSIZE),
      .ARVALID(axi_if.ARVALID),
      .ARREADY(axi_if.ARREADY),
      .RDATA  (axi_if.RDATA),
      .RRESP  (axi_if.RRESP),
      .RVALID (axi_if.RVALID),
      .RLAST  (axi_if.RLAST),
      .RREADY (axi_if.RREADY)
  );

  // ---------------------------------------------------------------------------
  // UVM: publish the interfaces, then start the test
  // ---------------------------------------------------------------------------
  initial begin
    uvm_config_db#(virtual axi_if)::set(null, "uvm_test_top", "axi_vif", axi_if);
    uvm_config_db#(virtual mem_if.MON)::set(null, "uvm_test_top.env.agt2.*", "mon_if", mem_if.MON);
    run_test("axi_test");
  end

endmodule

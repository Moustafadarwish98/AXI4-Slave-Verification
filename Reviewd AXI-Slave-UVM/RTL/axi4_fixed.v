// =============================================================================
// AXI4 memory-mapped slave in front of a 4 KB synchronous memory
//
// - Two independent FSMs (write: AW/W/B, read: AR/R) share one memory port.
// - INCR bursts, 32-bit beats (AWSIZE/ARSIZE = 2).
// - Burst legality is decided once, at the address handshake:
//     range    : the start word must be inside the memory
//     boundary : the burst must not cross a 4 KB boundary
//   An illegal burst completes the handshakes without touching the memory and
//   answers SLVERR.
// - Memory port arbitration: a write beat has priority; a read waits one cycle.
//
// Bugs found in the provided RTL and fixed (see REVIEW_LOG.md):
//   legality re-evaluated on the incremented address, missing read-latency
//   wait state, shared memory port without arbitration.
// =============================================================================
`default_nettype none

module axi4_fixed #(
    parameter DATA_WIDTH   = 32,
    parameter ADDR_WIDTH   = 16,
    parameter MEMORY_DEPTH = 1024
) (
    input wire ACLK,
    input wire ARESETn,

    // Write address channel
    input  wire [ADDR_WIDTH-1:0] AWADDR,
    input  wire [           7:0] AWLEN,
    input  wire [           2:0] AWSIZE,
    input  wire                  AWVALID,
    output reg                   AWREADY,

    // Write data channel
    input  wire [DATA_WIDTH-1:0] WDATA,
    input  wire                  WVALID,
    input  wire                  WLAST,
    output reg                   WREADY,

    // Write response channel
    output reg  [1:0] BRESP,
    output reg        BVALID,
    input  wire       BREADY,

    // Read address channel
    input  wire [ADDR_WIDTH-1:0] ARADDR,
    input  wire [           7:0] ARLEN,
    input  wire [           2:0] ARSIZE,
    input  wire                  ARVALID,
    output reg                   ARREADY,

    // Read data channel
    output reg  [DATA_WIDTH-1:0] RDATA,
    output reg  [           1:0] RRESP,
    output reg                   RVALID,
    output reg                   RLAST,
    input  wire                  RREADY
);

  localparam MEM_ADDR_WIDTH = $clog2(MEMORY_DEPTH);
  localparam [1:0] RESP_OKAY = 2'b00, RESP_SLVERR = 2'b10;

  // Memory port
  reg mem_en, mem_we;
  reg  [MEM_ADDR_WIDTH-1:0] mem_addr;
  reg  [    DATA_WIDTH-1:0] mem_wdata;
  wire [    DATA_WIDTH-1:0] mem_rdata;

  // Burst tracking
  reg [ADDR_WIDTH-1:0] write_addr, read_addr;
  reg [7:0] write_burst_len, read_burst_len;
  reg [7:0] write_burst_cnt, read_burst_cnt;
  reg [2:0] write_size, read_size;
  wire [ADDR_WIDTH-1:0] write_addr_incr = (1 << write_size);  // bytes per beat
  wire [ADDR_WIDTH-1:0] read_addr_incr = (1 << read_size);

  // Burst legality, captured at the address handshake
  reg write_addr_valid, write_boundary_cross;
  reg read_addr_valid, read_boundary_cross;
  wire write_legal = write_addr_valid && !write_boundary_cross;
  wire read_legal = read_addr_valid && !read_boundary_cross;

  axi4_memory #(
      .DATA_WIDTH(DATA_WIDTH),
      .ADDR_WIDTH(MEM_ADDR_WIDTH),
      .DEPTH     (MEMORY_DEPTH)
  ) mem_inst (
      .clk      (ACLK),
      .rst_n    (ARESETn),
      .mem_en   (mem_en),
      .mem_we   (mem_we),
      .mem_addr (mem_addr),
      .mem_wdata(mem_wdata),
      .mem_rdata(mem_rdata)
  );

  // FSM states
  localparam W_IDLE = 3'd0, W_ADDR = 3'd1, W_DATA = 3'd2, W_RESP = 3'd3;
  localparam R_IDLE = 3'd0, R_ADDR = 3'd1, R_WAIT = 3'd2, R_DATA = 3'd3;
  reg [2:0] write_state, read_state;

  // The write FSM uses the memory port on every accepted beat of a legal burst.
  // A read must not access the memory in that cycle.
  wire write_uses_mem = (write_state == W_DATA) && WVALID && WREADY && write_legal;

  always @(posedge ACLK or negedge ARESETn) begin
    if (!ARESETn) begin
      AWREADY              <= 1'b1;
      WREADY               <= 1'b0;
      BVALID               <= 1'b0;
      BRESP                <= RESP_OKAY;
      ARREADY              <= 1'b1;
      RVALID               <= 1'b0;
      RRESP                <= RESP_OKAY;
      RDATA                <= {DATA_WIDTH{1'b0}};
      RLAST                <= 1'b0;

      write_state          <= W_IDLE;
      read_state           <= R_IDLE;

      mem_en               <= 1'b0;
      mem_we               <= 1'b0;
      mem_addr             <= {MEM_ADDR_WIDTH{1'b0}};
      mem_wdata            <= {DATA_WIDTH{1'b0}};

      write_addr           <= {ADDR_WIDTH{1'b0}};
      read_addr            <= {ADDR_WIDTH{1'b0}};
      write_burst_len      <= 8'd0;
      read_burst_len       <= 8'd0;
      write_burst_cnt      <= 8'd0;
      read_burst_cnt       <= 8'd0;
      write_size           <= 3'd0;
      read_size            <= 3'd0;

      write_addr_valid     <= 1'b0;
      write_boundary_cross <= 1'b0;
      read_addr_valid      <= 1'b0;
      read_boundary_cross  <= 1'b0;
    end else begin
      mem_en <= 1'b0;
      mem_we <= 1'b0;

      // -----------------------------------------------------------------
      // Write FSM: IDLE -> ADDR -> DATA -> RESP
      // -----------------------------------------------------------------
      case (write_state)
        W_IDLE: begin
          AWREADY <= 1'b1;
          WREADY  <= 1'b0;
          BVALID  <= 1'b0;
          if (AWVALID && AWREADY) begin
            write_addr           <= AWADDR;
            write_burst_len      <= AWLEN;
            write_burst_cnt      <= AWLEN;
            write_size           <= AWSIZE;
            // Decide legality once, from the original start address
            write_addr_valid     <= (AWADDR >> 2) < MEMORY_DEPTH;
            write_boundary_cross <= ((AWADDR & 12'hFFF) + (AWLEN << AWSIZE)) > 12'hFFF;
            AWREADY              <= 1'b0;
            write_state          <= W_ADDR;
          end
        end

        W_ADDR: begin
          WREADY      <= 1'b1;
          write_state <= W_DATA;
        end

        W_DATA: begin
          if (WVALID && WREADY) begin
            if (write_legal) begin
              mem_en    <= 1'b1;
              mem_we    <= 1'b1;
              mem_addr  <= write_addr >> 2;  // byte address -> word index
              mem_wdata <= WDATA;
`ifdef DUT_DEBUG
              $display("[DUT WRITE] word=%0h data=%08h", write_addr >> 2, WDATA);
`endif
            end
            if (WLAST || write_burst_cnt == 0) begin
              WREADY      <= 1'b0;
              BRESP       <= write_legal ? RESP_OKAY : RESP_SLVERR;
              BVALID      <= 1'b1;
              write_state <= W_RESP;
            end else begin
              write_addr      <= write_addr + write_addr_incr;
              write_burst_cnt <= write_burst_cnt - 1'b1;
            end
          end
        end

        W_RESP: begin
          if (BREADY && BVALID) begin
            BVALID      <= 1'b0;
            BRESP       <= RESP_OKAY;
            write_state <= W_IDLE;
          end
        end

        default: write_state <= W_IDLE;
      endcase

      // -----------------------------------------------------------------
      // Read FSM: IDLE -> ADDR -> WAIT -> DATA (-> ADDR for the next beat)
      // R_ADDR issues the memory read for every beat; R_WAIT absorbs the
      // memory's one-cycle read latency.
      // -----------------------------------------------------------------
      case (read_state)
        R_IDLE: begin
          ARREADY <= 1'b1;
          RVALID  <= 1'b0;
          RLAST   <= 1'b0;
          if (ARVALID && ARREADY) begin
            read_addr           <= ARADDR;
            read_burst_len      <= ARLEN;
            read_burst_cnt      <= ARLEN;
            read_size           <= ARSIZE;
            read_addr_valid     <= (ARADDR >> 2) < MEMORY_DEPTH;
            read_boundary_cross <= ((ARADDR & 12'hFFF) + (ARLEN << ARSIZE)) > 12'hFFF;
            ARREADY             <= 1'b0;
            read_state          <= R_ADDR;
          end
        end

        R_ADDR: begin
          if (read_legal) begin
            if (!write_uses_mem) begin  // port free: issue this beat's read
              mem_en     <= 1'b1;
              mem_addr   <= read_addr >> 2;
              read_state <= R_WAIT;
            end  // port busy: retry next cycle
          end else begin
            read_state <= R_WAIT;  // illegal burst: no memory access
          end
        end

        R_WAIT: read_state <= R_DATA;

        R_DATA: begin
          RDATA  <= read_legal ? mem_rdata : {DATA_WIDTH{1'b0}};
          RRESP  <= read_legal ? RESP_OKAY : RESP_SLVERR;
          RVALID <= 1'b1;
          RLAST  <= (read_burst_cnt == 0);
          if (RREADY && RVALID) begin
            RVALID <= 1'b0;
            if (read_burst_cnt > 0) begin
              read_addr      <= read_addr + read_addr_incr;
              read_burst_cnt <= read_burst_cnt - 1'b1;
              read_state     <= R_ADDR;
            end else begin
              RLAST      <= 1'b0;
              read_state <= R_IDLE;
            end
          end
        end

        default: read_state <= R_IDLE;
      endcase
    end
  end

endmodule

`default_nettype wire

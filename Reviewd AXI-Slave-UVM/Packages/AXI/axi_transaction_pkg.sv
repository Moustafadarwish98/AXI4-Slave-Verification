package axi_transaction_pkg;

  import uvm_pkg::*;
  import parameters_pkg::*;
  `include "uvm_macros.svh"

  // ===========================================================================
  // One transaction class for both directions; 'op' selects WRITE or READ.
  // Used by the driver (stimulus) and by the monitor (what was observed), so bus
  // fields are 4-state 'logic' to keep X/Z from the DUT visible.
  // The VALID/READY handshake is not stored here: it is how a transfer happens on
  // the pins, owned by the driver and checked by the assertions.
  // ===========================================================================
  class axi_transaction extends uvm_sequence_item;

    // Control
    rand bit                       ARESETn;      // 0: this item is a reset request
    rand operation_t               op;

    // Write request
    rand logic    [ADDR_WIDTH-1:0] AWADDR;
    rand logic    [           7:0] AWLEN;        // beats - 1 (INCR: up to 256 beats)
    rand logic    [           2:0] AWSIZE;       // bytes per beat = 2^AWSIZE
    rand logic    [DATA_WIDTH-1:0] WDATA[];      // one word per beat

    // Read request
    rand logic    [ADDR_WIDTH-1:0] ARADDR;
    rand logic    [           7:0] ARLEN;
    rand logic    [           2:0] ARSIZE;

    // Responses (filled by the monitor)
    logic         [           1:0] BRESP;
    logic         [DATA_WIDTH-1:0] RDATA[];
    logic         [           1:0] RRESP;
    logic                          RLAST;

    // Handshake timing used by the driver
    rand int unsigned              wvalid_delay; // idle cycles before each WVALID
    rand int unsigned              bready_delay; // idle cycles before BREADY
    rand int unsigned              rready_delay; // idle cycles before RREADY

    // Bookkeeping
    int unsigned                   trans_id;     // set by the monitor

    // Timing and IDs are excluded from compare(): two transfers with the same
    // address, data and response are equal whatever their timing or ID.
    `uvm_object_utils_begin(axi_transaction)
      `uvm_field_int(ARESETn, UVM_DEFAULT)
      `uvm_field_enum(operation_t, op, UVM_DEFAULT)
      `uvm_field_int(AWADDR, UVM_DEFAULT)
      `uvm_field_int(AWLEN, UVM_DEFAULT)
      `uvm_field_int(AWSIZE, UVM_DEFAULT)
      `uvm_field_array_int(WDATA, UVM_DEFAULT)
      `uvm_field_int(ARADDR, UVM_DEFAULT)
      `uvm_field_int(ARLEN, UVM_DEFAULT)
      `uvm_field_int(ARSIZE, UVM_DEFAULT)
      `uvm_field_int(BRESP, UVM_DEFAULT)
      `uvm_field_array_int(RDATA, UVM_DEFAULT)
      `uvm_field_int(RRESP, UVM_DEFAULT)
      `uvm_field_int(RLAST, UVM_DEFAULT)
      `uvm_field_int(wvalid_delay, UVM_DEFAULT | UVM_NOCOMPARE)
      `uvm_field_int(bready_delay, UVM_DEFAULT | UVM_NOCOMPARE)
      `uvm_field_int(rready_delay, UVM_DEFAULT | UVM_NOCOMPARE)
      `uvm_field_int(trans_id, UVM_DEFAULT | UVM_NOCOMPARE)
    `uvm_object_utils_end

    function new(string name = "axi_transaction");
      super.new(name);
      ARESETn        = 1'b1;
      WDATA          = new[0];
      RDATA          = new[0];
      BRESP          = 2'b00;
      RRESP          = 2'b00;
      RLAST          = 1'b0;
    endfunction

    // ------------------------------------------------------------------------
    // Constraints
    // ------------------------------------------------------------------------

    // About 2% of items are resets
    constraint reset_c {ARESETn dist {1 :/ 98, 0 :/ 2};}

    // Default mix; soft so a sequence can force the operation inline
    constraint op_c {soft op dist {WRITE :/ 60, READ :/ 40};}

    // 32-bit transfers only (4 bytes per beat)
    constraint size_c {
      AWSIZE == 3'b010;
      ARSIZE == 3'b010;
    }

    // Word-aligned addresses (two lowest bits are 0)
    constraint alignment_c {
      AWADDR[1:0] == 2'b00;
      ARADDR[1:0] == 2'b00;
    }

    // Burst length (LEN = beats - 1): 23% single, 75% 2-6 beats, 2% 7-256 beats.
    // Weights apply to the values left legal by the hard constraints.
    constraint len_dist_c {
      soft AWLEN dist {0 :/ 23, [1 : 5] :/ 75, [6 : $] :/ 2};
      soft ARLEN dist {0 :/ 23, [1 : 5] :/ 75, [6 : $] :/ 2};
    }

    // One data word per write beat; no data for reads
    constraint data_size_c {
      if (op == WRITE) WDATA.size() == AWLEN + 1;
      else             WDATA.size() == 0;
    }

    // Range: the last beat must still be inside the memory
    constraint memory_range_c {
      (AWADDR >> 2) + AWLEN < MEMORY_DEPTH;
      (ARADDR >> 2) + ARLEN < MEMORY_DEPTH;
    }

    // Boundary: (offset in the 4 KB page) + (burst bytes) must fit in the page.
    // With a 4 KB memory this is implied by the range rule, but it is a separate
    // AXI rule and the illegal sequences switch each one off independently.
    constraint boundary_c {
      ((AWADDR & 16'h0FFF) + ((AWLEN + 1) << AWSIZE)) <= 16'h1000;
      ((ARADDR & 16'h0FFF) + ((ARLEN + 1) << ARSIZE)) <= 16'h1000;
    }

    // Back-pressure: mostly full speed, sometimes stalls
    constraint delay_c {
      bready_delay inside {[0 : 5]};
      rready_delay inside {[0 : 5]};
      wvalid_delay dist {0 :/ 90, [1 : 5] :/ 10};
    }

  endclass
endpackage

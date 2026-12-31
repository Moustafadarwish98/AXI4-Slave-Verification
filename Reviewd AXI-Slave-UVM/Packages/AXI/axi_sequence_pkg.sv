package axi_sequence_pkg;

  import uvm_pkg::*;

  import axi_transaction_pkg::*;
  import parameters_pkg::*;

  `include "uvm_macros.svh"

  // ===========================================================================
  // Main stimulus: directed corner cases once, then constrained-random traffic
  // (90% legal, 10% illegal of four kinds: boundary crossing and out of range,
  // for writes and reads). The test can set num_trans and illegal_pct.
  // ===========================================================================
  class axi_sequence extends uvm_sequence #(axi_transaction);
    `uvm_object_utils(axi_sequence)

    int unsigned num_trans   = 20000;  // random items; the test may change it
    int unsigned illegal_pct = 10;  // % of random items that are illegal

    function new(string name = "axi_sequence");
      super.new(name);
    endfunction

    // body() runs when the test calls seq.start(sequencer). It is a task because
    // start_item() waits for the sequencer's grant and finish_item() waits for the
    // driver's item_done().
    task body();
      axi_transaction trans;

      // 1. Directed corner cases, once
      send_directed_extremes();

      // 2. Constrained-random traffic
      repeat (num_trans) begin
        trans = axi_transaction::type_id::create("trans");
        start_item(trans);  // wait for the grant
        if ($urandom_range(0, 99) < illegal_pct) randomize_illegal(trans);  // late randomization
        else if (!trans.randomize()) `uvm_fatal("SEQ", "Legal randomization failed")
        finish_item(trans);  // returns after item_done()
      end
    endtask

    // ---------------------------------------------------------------------------
    // Illegal burst of one of four kinds. Range and boundary constraints are
    // switched off for THIS object only.
    // ---------------------------------------------------------------------------
    function void randomize_illegal(axi_transaction trans);
      bit ok;
      trans.memory_range_c.constraint_mode(0);
      trans.boundary_c.constraint_mode(0);
      case ($urandom_range(
          0, 3
      ))
        0:  // WRITE that crosses the 4 KB boundary (0x1000 itself is also out of range)
        ok = trans.randomize() with {
          ARESETn == 1;
          op == WRITE;
          AWLEN inside {[4 : 15]};
          AWADDR inside {[16'h0FF0 : 16'h1000]};
        };
        1:  // READ that crosses the 4 KB boundary
        ok = trans.randomize() with {
          ARESETn == 1;
          op == READ;
          ARLEN inside {[4 : 15]};
          ARADDR inside {[16'h0FF0 : 16'h1000]};
        };
        2:  // WRITE outside the memory
        ok = trans.randomize() with {
          ARESETn == 1;
          op == WRITE;
          AWLEN inside {[0 : 3]};
          AWADDR inside {[16'h1000 : 16'hFFFC]};
        };
        default:  // READ outside the memory
        ok = trans.randomize() with {
          ARESETn == 1;
          op == READ;
          ARLEN inside {[0 : 3]};
          ARADDR inside {[16'h1000 : 16'hFFFC]};
        };
      endcase
      if (!ok) `uvm_fatal("SEQ", "Illegal randomization failed")
    endfunction

    // ---------------------------------------------------------------------------
    // Data values random stimulus almost never hits (exactly 0x0 or 0xFFFFFFFF is
    // a 1-in-4-billion chance per word), plus a read-back of the all-ones word.
    // ---------------------------------------------------------------------------
    task send_directed_extremes();
      send_single(WRITE, 16'h0020, 32'h0000_0000);  // closes cp_wdata::zero
      send_single(WRITE, 16'h0024, 32'hFFFF_FFFF);  // closes cp_wdata::ones
      send_single(READ, 16'h0024, 32'h0);  // read-back: closes cp_rdata::ones
    endtask

    task send_single(operation_t kind, logic [ADDR_WIDTH-1:0] addr, logic [DATA_WIDTH-1:0] data);
      axi_transaction trans = axi_transaction::type_id::create("trans_directed");
      start_item(trans);
      if (kind == WRITE) begin
        if (!trans.randomize() with {
              ARESETn == 1;
              op == WRITE;
              AWLEN == 0;
              AWADDR == addr;
              WDATA[0] == data;
            })
          `uvm_fatal("SEQ", "Directed WRITE randomization failed")
      end else begin
        if (!trans.randomize() with {
              ARESETn == 1;
              op == READ;
              ARLEN == 0;
              ARADDR == addr;
            })
          `uvm_fatal("SEQ", "Directed READ randomization failed")
      end
      finish_item(trans);
    endtask

  endclass
endpackage

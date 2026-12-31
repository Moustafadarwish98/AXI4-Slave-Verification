package axi_driver_overlap_pkg;

  import uvm_pkg::*;
  import axi_transaction_pkg::*;
  import parameters_pkg::*;
  import axi_driver_pkg::*;
  `include "uvm_macros.svh"

  // ===========================================================================
  // Factory override of axi_driver: the write and read channels work in parallel.
  //
  // AXI has independent write (AW/W/B) and read (AR/R) channels. The base driver
  // runs one transaction at a time, so the DUT never sees a read and a write
  // together, and the shared memory port of the slave is never contended.
  // This driver starts a write or read in its own thread and returns at once, so
  // the next item can start on the other channel.
  //
  // Rules:
  //   - one burst per channel at a time (the slave has no outstanding support)
  //   - a read and a write to overlapping addresses are not run together:
  //     AXI gives no ordering between the read and write channels, so a real
  //     master that needs the result waits for the first one to finish. This
  //     also keeps the expected read data unambiguous for the scoreboard.
  //   - a reset waits until both channels are idle
  //
  // Only drive() and wait_idle() change; run_phase and the channel tasks are
  // inherited unchanged.
  // ===========================================================================
  class axi_driver_overlap extends axi_driver;
    `uvm_component_utils(axi_driver_overlap)

    // Burst in progress on each channel: set in drive(), cleared by its thread
    protected bit          w_busy,  r_busy;
    protected int unsigned w_first, w_last;  // byte range of the current write
    protected int unsigned r_first, r_last;  // byte range of the current read

    function new(string name = "axi_driver_overlap", uvm_component parent);
      super.new(name, parent);
    endfunction

    // Returns as soon as the item is started, so item_done() lets the sequence
    // send the next one. tr is this call's own argument: every call has its own
    // copy, so the forked thread keeps the right item even after drive() returns.
    virtual task drive(axi_transaction tr);
      int unsigned first, last;

      if (!tr.ARESETn) begin
        wait (!w_busy && !r_busy);
        do_reset();
      end else if (tr.op == WRITE) begin
        first = tr.AWADDR;
        last  = first + ((tr.AWLEN + 1) << tr.AWSIZE) - 1;
        wait (!w_busy);
        if (r_busy && overlaps(first, last, r_first, r_last)) wait (!r_busy);
        w_busy  = 1'b1;
        w_first = first;
        w_last  = last;
        fork
          begin
            axi_write(tr);
            w_busy = 1'b0;
          end
        join_none
      end else begin
        first = tr.ARADDR;
        last  = first + ((tr.ARLEN + 1) << tr.ARSIZE) - 1;
        wait (!r_busy);
        if (w_busy && overlaps(first, last, w_first, w_last)) wait (!w_busy);
        r_busy  = 1'b1;
        r_first = first;
        r_last  = last;
        fork
          begin
            axi_read(tr);
            r_busy = 1'b0;
          end
        join_none
      end
    endtask

    virtual task wait_idle();
      wait (!w_busy && !r_busy);
    endtask

    // Two byte ranges overlap if each one starts before the other ends
    protected function bit overlaps(int unsigned a_first, a_last, b_first, b_last);
      return (a_first <= b_last) && (b_first <= a_last);
    endfunction

  endclass

endpackage

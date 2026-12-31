# Review log

A file-by-file self-review of this project (December 2026): what I found, how I
fixed it, and why it matters. The code in the repository is the reviewed version;
this log records the changes.

## Summary

- **Found and fixed a fifth RTL bug.** The read and write FSMs share one memory
  port with no arbitration, so a read and a write in the same cycle corrupt data.
  The original testbench could not see it, because it never ran reads and writes
  at the same time.
- **Made the testbench able to expose it.** A factory override of the driver runs
  the read and write channels in parallel, and the monitor watches them
  independently. Same stimulus: the original RTL fails, the fixed RTL passes.
- **Made the checks and the coverage honest.** The reference model no longer
  follows DUT outputs, coverage no longer counts values the DUT never produced,
  and an assertion that could never fail now works.
- **Simplified.** Removed an unused configuration class, FIFOs and threads that
  were not needed, duplicated counters, and log messages printed on every beat.

---

## 1. RTL (`axi4_fixed.v`)

| # | Problem | Fix | Why it matters |
|---|---------|-----|----------------|
| 1.1 | **Bug 5:** the read and write FSMs share one memory port with no arbitration. A write beat and a read in the same cycle stored the write data at the read address, and the read returned stale data | A write beat has priority; the read waits in `R_ADDR` while the port is busy. Every read beat is now issued from one state | Proven with the directed test `tb_overlap.sv` (original RTL: 3 errors, fixed: 0) and with the UVM overlap test (see Results) |
| 1.2 | Undeclared names became implicit 1-bit wires; unused assigns and an unused `mem_rdata_reg` | Removed; `` `default_nettype none `` added | A typo is now a compile error |
| 1.3 | Legality registers not reset | Added to the reset branch | No X before the first burst |
| 1.4 | `$display` calls in the RTL flooded the log | Wrapped in `` `ifdef DUT_DEBUG `` | The RTL is silent unless debugging |

## 2. Parameters and interfaces

| # | File | Problem | Fix | Why it matters |
|---|------|---------|-----|----------------|
| 2.1 | `parameters_pkg.sv` | `MEM_ADDR_WIDTH` hard-coded to 10 | `$clog2(MEMORY_DEPTH)` | Changing the depth cannot leave a stale width |
| 2.2 | `axi_interface.sv` | Parameter defaults duplicated; `MEMORY_DEPTH` unused | Defaults taken from `parameters_pkg` | One source of truth |
| 2.3 | `mem_if.sv` | 2-state `bit` on signals driven by the DUT | `logic` | `bit` turns X/Z into 0 and hides DUT bugs |

## 3. Transaction and sequences

| # | File | Problem | Fix | Why it matters |
|---|------|---------|-----|----------------|
| 3.1 | `axi_transaction_pkg.sv` | VALID/READY/WLAST stored in the transaction | Removed | A transaction describes *what* is transferred; the handshake (*how*) belongs to the driver and the assertions |
| 3.2 | `axi_transaction_pkg.sv` | `ready_c` constrained `BREADY`/`RREADY`, which are not `rand`, so it did nothing | Removed; READY timing comes from `bready_delay`/`rready_delay` | Dead constraints mislead readers |
| 3.3 | `axi_transaction_pkg.sv` | Random write data generated for reads too | `if (op == WRITE) WDATA.size() == AWLEN + 1; else WDATA.size() == 0;` | Clearer intent, no wasted randomization |
| 3.4 | `axi_transaction_pkg.sv` | Comment said "1-16 beats" while `[6:$]` allows 256; stray `;` after constraints | Comment corrected; `;` removed | Comments must match the code |
| 3.5 | `axi_transaction_pkg.sv` | Delays and `trans_id` took part in `compare()` | `UVM_NOCOMPARE` | Equal transfers compare equal whatever their timing or ID |
| 3.6 | `axi_transaction_pkg.sv` | `expected_bresp`/`expected_rresp` fields written by the scoreboard (see 7.2) | Removed | The transaction only carries what the monitor observes |
| 3.7 | `axi_sequence_pkg.sv` | The 3 directed items ran inside the 20000-item loop: 60000 of 80000 items were the same three transfers | Sent once, before the random loop | 75% of the simulation tested nothing new |
| 3.8 | `axi_sequence_pkg.sv` | The 2% reset constraint could turn directed and illegal items into resets | Inline `ARESETn == 1` on every directed and illegal item | A directed item must constrain everything its purpose depends on |
| 3.9 | `axi_sequence_pkg.sv` | `assert(randomize())` | `if (!randomize()) uvm_fatal` | `$assertoff` would also skip the `randomize()` call |
| 3.10 | `axi_sequence_pkg.sv` | `constraint_mode(1)` at the end of every pass | Removed | Constraint modes are per object, and the object is new every pass |
| 3.11 | `axi_sequence_pkg.sv` | 20000 hard-coded; illegal-item logic inlined in the loop | `num_trans`/`illegal_pct` fields; `randomize_illegal()` and `send_directed_extremes()` helpers | `body()` reads like a plan |
| 3.12 | `axi_rst_sequence_pkg.sv` | Log message in the constructor and after the item | Removed | Quieter log |

## 4. Driver

| # | File | Problem | Fix | Why it matters |
|---|------|---------|-----|----------------|
| 4.1 | `axi_driver_pkg.sv` | One transaction at a time, so reads and writes never overlapped and bug 5 was invisible | New factory override `axi_driver_overlap`: write and read run in parallel threads, one burst per channel, never two overlapping address ranges at once. Only `drive()` and `wait_idle()` change | The same stimulus now exposes bug 5 (see Results) |
| 4.2 | `axi_driver_pkg.sv` | Mixed timing: some outputs changed after the rising edge, others after the falling edge; WVALID dropped between back-to-back beats | Drive on the falling edge, sample on the rising edge; every channel block starts and ends on a falling edge | Easy to read in a waveform and to explain; back-to-back beats really are back-to-back |
| 4.3 | `axi_driver_pkg.sv` | BREADY/RREADY only raised after VALID | READY raised after its random delay, before or after VALID | Both legal orders are exercised |
| 4.4 | `axi_driver_pkg.sv` | VALID outputs and ARESETn X at time 0 | `drive_idle()` at start; ARESETn held low until the first reset item | No X on control inputs of the DUT |
| 4.5 | `axi_driver_pkg.sv` | No way for the test to know the driver is finished | Virtual `wait_idle()` (empty in the serial driver) | The test ends with the last burst instead of a fixed `#100ns` |
| 4.6 | `axi_driver_pkg.sv` | Unused config lookup; a `UVM_LOW` message per beat; redundant `automatic` | Removed; one `UVM_HIGH` message per transaction | Small logs for 20000 transactions |
| 4.7 | `axi_driver_delay_pkg.sv` | Override that only inserted idle cycles, already covered by the transaction's delays | Deleted; replaced by `axi_driver_overlap` | The factory override now changes real behaviour |

## 5. Monitors

| # | File | Problem | Fix | Why it matters |
|---|------|---------|-----|----------------|
| 5.1 | `axi_monitor_pkg.sv` | One loop watched AW and AR and followed one burst to the end: with overlapping traffic it lost bursts and mixed beats; simultaneous AW and AR handshakes dropped the read | Two independent threads, `watch(WRITE)` and `watch(READ)`, each publishing its own completed bursts | With overlapping traffic the old monitor captured 183/189 writes and 25/107 reads and reported 3 false errors; the new one captures all of them |
| 5.2 | `axi_monitor_pkg.sv` | RLAST recorded only on the last beat | RLAST checked on every beat; RRESP must be the same on every beat | Only the monitor knows the beat number |
| 5.3 | `axi_monitor_pkg.sv` | A reset in the middle of a burst would attach the remaining beats to the next burst | Each burst collected in `fork ... join_any` with `@(negedge ARESETn)`, then `disable fork` | A half-collected burst is never published |
| 5.4 | `axi_monitor_pkg.sv` | `ref` on class handles; `sprint()` per beat | Removed; one `UVM_HIGH` message per burst | A handle is already a reference; small logs |
| 5.5 | `mem_monitor_pkg.sv`, `mem_transaction_pkg.sv` | Pipeline state as class members; `mem_en` field always 1; `bit` for `mem_we` | State local to `run_phase`; `mem_en` removed; `logic` | X on the memory port is no longer turned into a read |

## 6. Agents and configuration

| # | File | Problem | Fix | Why it matters |
|---|------|---------|-----|----------------|
| 6.1 | `axi_agent_pkg.sv` | The agent re-declared `is_active`, shadowing the field of `uvm_agent`; `get_is_active()` and the agent's copy were two different variables | Inherited field used through `get_is_active()` | One variable; base-class code sees the real mode |
| 6.2 | `axi_agent_pkg.sv`, `mem_agent_pkg.sv` | The env connected to the monitor inside the agent (`agt.mon.mon_ap`) | Agent-level analysis port `ap` | The env depends on the agent, not on its internals |
| 6.3 | `axi_agent_cfg_pkg.sv` (new) | Top published two modport handles with wildcards and set `is_active` separately; driver and monitor each looked up their interface | `axi_agent_cfg` (`is_active`, `vif`) built by the test; the agent copies `cfg.is_active` into the inherited field and hands the interface to its driver and monitor | One object configures the agent; a missing interface fails once, at elaboration |
| 6.4 | `axi_sequencer_pkg.sv` | Empty class derived from `uvm_sequencer` | `typedef uvm_sequencer #(axi_transaction) axi_sequencer` | Nothing to maintain |
| 6.5 | `mem_agent_pkg.sv` | Passive-only agent looked up `is_active` and handled the active case | `get_is_active()` returns `UVM_PASSIVE` | There is nothing to drive on the memory port |
| 6.6 | `common_config_pkg.sv` | Class holding only an unused event, passed through config_db and also assigned directly | Deleted | It configured nothing |

## 7. Scoreboards

| # | File | Problem | Fix | Why it matters |
|---|------|---------|-----|----------------|
| 7.1 | `axi_scoreboard_pkg.sv` | Golden memory updated when the DUT answered OKAY, not when the spec says the write is legal | Updated on the model's own legality decision | The reference model must never depend on DUT outputs |
| 7.2 | `axi_scoreboard_pkg.sv` | Wrote expected responses into the monitor's transaction, an object shared with every subscriber | Expected values are local variables | Subscribers read the shared object, never modify it |
| 7.3 | `axi_scoreboard_pkg.sv` | Analysis FIFO and `run_phase` loop for checks that take no time; tasks with `ref` outputs | `uvm_analysis_imp` and `write()`; functions only | No time involved, so no FIFO or thread |
| 7.4 | `axi_scoreboard_pkg.sv` | 15 counters (`pass_count` already disagreed with the others), a failed-transaction table, `$display` report in `extract_phase` | 4 counters, one `uvm_error` per mismatch with ID, address and beat, summary in `report_phase` | The report server already counts errors |
| 7.5 | `axi_scoreboard_pkg.sv` | RLAST checked again; check for reset items the monitor never publishes; `==` comparisons | RLAST left to the monitor; dead check removed; `!==` | One owner per check; X is a mismatch, never a pass |
| 7.6 | `axi_scoreboard_pkg.sv` | A test that produced no transactions passed | Error in `report_phase` when nothing was checked | A silent scoreboard must not look like a passing one |
| 7.7 | `mem_scoreboard_pkg.sv` | Same pattern (`extract_phase`, pass counter, `bit` golden memory) | Same fixes | Consistent with the AXI scoreboard |
| 7.8 | (finding) | The memory scoreboard passes on the original RTL: the memory stored the wrong commands consistently | Documented | A block-level check proves the block is self-consistent, not that it received the right commands; the end-to-end AXI scoreboard is what catches bug 5 |

## 8. Coverage

| # | File | Problem | Fix | Why it matters |
|---|------|---------|-----|----------------|
| 8.1 | `axi_coverage_pkg.sv` | Every coverpoint sampled on every burst: reads "covered" BRESP=OKAY and writes "covered" RLAST=0 from constructor defaults | `iff (trans.op == WRITE)` / `iff (trans.op == READ)` on direction-specific coverpoints; `cp_rlast` removed | Coverage no longer counts values the DUT never produced |
| 8.2 | `axi_coverage_pkg.sv` | Size and alignment coverpoints forced to 100% by the constraints; operation x length crosses repeating the length coverpoints | Removed; length x response crosses kept | Coverage measures the DUT, not the constraints |
| 8.3 | `axi_coverage_pkg.sv`, `mem_coverage_pkg.sv` | Analysis FIFO and `run_phase` loop to sample; report in `extract_phase` | `uvm_subscriber`: `write()` stores the transaction and samples; `report_phase` | Simpler, same result |
| 8.4 | `axi_coverage_pkg.sv` | The SLVERR bin was full as soon as any illegal burst happened, whatever the reason; no bin for a legal burst ending on the last word (the corner behind bug 3) | `cp_illegal_kind` (out of range, crosses 4 KB) and `cp_ends_at_last_word`, each crossed with the operation | Each reason for SLVERR and the memory's last word are now shown to be exercised for writes and for reads |

## 9. Assertions (`axi4_slave_sva.sv`)

| # | Problem | Fix | Why it matters |
|---|---------|-----|----------------|
| 9.1 | `a_reset_outputs` could never fire: the module-wide `default disable iff (!ARESETn)` turned it off during reset, the only time it checks anything | `disable iff (1'b0)` in that property | An assertion that can never fail looks like a check but is not one |
| 9.2 | No evidence that reads and writes overlapped; passing assertions print nothing | Two `cover property` (AW+AR handshakes in one cycle, W+R beats in one cycle); `assertion_report.txt` from the merged coverage database | Shows how often each assertion was checked and each cover was hit |

## 10. Environment, test, top and scripts

| # | File | Problem | Fix | Why it matters |
|---|------|---------|-----|----------------|
| 10.1 | `axi_env_pkg.sv` | Fetched and redistributed `common_config`; connected to monitors inside the agents | Only builds and connects, through `agt.ap` and `agt2.ap` | The env has one job |
| 10.2 | `axi_test_pkg.sv` | Fork with a branch that only printed; fixed `#100ns` drain | No fork; `wait_idle()` before dropping the objection; `axi_test_overlap` added | The test ends when the traffic ends |
| 10.3 | `axi_top.sv` | Imports in `$unit` scope (two for unused packages); comment "ACTIVE" above a line setting PASSIVE; `is_active` set from the top | Imports inside the module; one interface handle published; `is_active` lines removed | The top knows the hardware, the test decides the configuration |
| 10.4 | `axi_top.sv` | `$dumpvars` on every run | Removed; Questa records waves itself | Runs are not slowed down by a full VCD |
| 10.5 | `run.do`, `files.txt` | One test; a line for a deleted test; `coverage open` before `quit`; bare file names, so a fresh clone could not compile | Both tests, each saving a coverage database, merged before the reports; paths relative to `Sim/Questa` | One command runs the whole regression from a fresh clone |

---

## Results

Full regression, 20000 random transactions per test, QuestaSim 10.7c:

| Test | RTL | AXI scoreboard | AXI coverage | Memory coverage |
|------|-----|----------------|--------------|-----------------|
| `axi_test` | fixed | 11799 writes, 7867 reads (1977 illegal): **0 mismatches** | 100% | 100% |
| `axi_test_overlap` | fixed | 11668 writes, 8000 reads (1975 illegal): **0 mismatches** | 100% | 100% |
| `axi_test` | original | passes: reads and writes never overlap, so bug 5 is not exercised | | |
| `axi_test_overlap` | original | **7299 mismatches** (bug 5) | | |

The overlap test finishes about 18% sooner for the same traffic (3.11 ms vs
3.80 ms simulated), because the read and write channels work in parallel.

## Bugs found in the provided RTL

| # | Block | Bug | Fix | Found with |
|---|-------|-----|-----|------------|
| 1 | Memory | Active-low reset checked as active-high | `rst_n` -> `!rst_n` | Original UVM testbench |
| 2 | Memory | Read from `mem_addr - 1` | `memory[mem_addr]` | Original UVM testbench |
| 3 | AXI4 slave | Legality re-evaluated on the incremented address: a legal burst ending at the last word returned SLVERR | Legality registered once at the address handshake | Original UVM testbench |
| 4 | AXI4 slave | Read bursts one beat behind (the memory has a 1-cycle read latency) | `R_WAIT` state added | Original UVM testbench |
| 5 | AXI4 slave | Shared memory port with no arbitration: a read and a write in the same cycle corrupt data | Write beat has priority; the read waits | This review: directed test, then the UVM overlap test |

# AXI4 Slave Verification (UVM)

UVM verification environment for an AXI4 memory-mapped slave in front of a 4 KB
synchronous memory. The RTL was provided with bugs; the testbench found five of
them, and all five are fixed in `RTL/axi4_fixed.v`.

## The DUT

- AXI4 slave with independent write (AW, W, B) and read (AR, R) channels
- 1024 x 32-bit memory (4 KB), one-cycle read latency
- INCR bursts of 1 to 256 beats, 32-bit transfers (`AxSIZE = 2`), word-aligned addresses
- A burst is answered with **SLVERR** if it starts outside the memory or crosses a
  4 KB boundary; illegal bursts complete all handshakes, do not touch the memory,
  and return zero read data
- One memory port shared by the two channels: a write beat has priority, a read waits

## Testbench architecture

```
                         axi_test / axi_test_overlap
                                    |
                                 axi_env
        +---------------------------+----------------------------+
        |                                                        |
   axi_agent (active)                                  agt2: mem_agent (passive)
   sequencer -> driver --> axi_if --> DUT --> internal memory port --> mem_monitor
                monitor <-- axi_if                                        |
        |                                                                 |
        +--> axi_scoreboard   (end-to-end reference model)                +--> mem_scoreboard
        +--> axi_coverage                                                 +--> mem_coverage

   axi4_slave_sva: protocol assertions on the AXI interface
```

| Component | Role |
|-----------|------|
| `axi_transaction` | One burst (write or read) with constraints for legal traffic, burst lengths and handshake delays |
| `axi_sequence` | Directed corner cases once, then 20000 random bursts (90% legal, 10% illegal: out of range or crossing 4 KB) |
| `axi_rst_sequence` | One reset item |
| `axi_driver` | Drives one burst at a time; outputs change on the falling edge, inputs sampled on the rising edge |
| `axi_driver_overlap` | Factory override: runs the write and read channels in parallel, never two overlapping address ranges at once |
| `axi_monitor` | Watches the write and read channels in two independent threads and publishes each completed burst; checks RLAST on every beat |
| `axi_agent` / `axi_agent_cfg` | Agent configured by one object (`is_active`, virtual interface) built by the test |
| `axi_scoreboard` | Reference model from the spec: expected response and a golden memory |
| `axi_coverage` | Burst lengths and responses for each direction |
| `mem_agent`, `mem_scoreboard`, `mem_coverage` | Passive checks of the internal memory port |
| `axi4_slave_sva` | 22 assertions (handshake stability, X checks, WLAST/RLAST placement, response ordering, reset values) and 2 cover properties for read/write overlap |

## Tests

| Test | What it does |
|------|--------------|
| `axi_test` | Reset, directed corners, 20000 random bursts, one at a time |
| `axi_test_overlap` | Same stimulus; the factory replaces the driver with `axi_driver_overlap`, so reads and writes run at the same time |

## How to run (QuestaSim)

```
cd Sim/Questa
vsim -c -do run.do
```

`run.do` compiles everything listed in `files.txt`, runs both tests with random
seeds, merges their coverage, and writes:

| File | Content |
|------|---------|
| `simulation_transcript.txt` | Full log of both runs |
| `functional_coverage.txt` | Covergroup report |
| `assertion_report.txt` | Assertions and cover properties |
| `dut_code_coverage.txt`, `mem_code_coverage.txt` | Code coverage of the slave and the memory |

The seed of each run is printed in the transcript (`Sv_Seed = ...`); rerun a test
with `-sv_seed <n>` to reproduce it.

## Results

20000 random transactions per test:

| Test | RTL | Result | AXI coverage | Memory coverage |
|------|-----|--------|--------------|-----------------|
| `axi_test` | fixed | 0 mismatches | 100% | 100% |
| `axi_test_overlap` | fixed | 0 mismatches | 100% | 100% |
| `axi_test_overlap` | original | 7299 mismatches | | |

## Bugs found in the provided RTL

| # | Bug | Fix |
|---|-----|-----|
| 1 | Memory reset checked as active-high | `!rst_n` |
| 2 | Memory read from `mem_addr - 1` | `memory[mem_addr]` |
| 3 | Burst legality re-evaluated on the incremented address: a legal burst ending at the last word returned SLVERR | Legality registered once at the address handshake |
| 4 | Read data one beat behind (one-cycle memory latency) | `R_WAIT` state |
| 5 | Shared memory port with no arbitration: a read and a write in the same cycle corrupt data | Write beat has priority, the read waits |

Bug 5 was found during a self-review of this project: the original testbench never
ran reads and writes at the same time. `REVIEW_LOG.md` lists every change made in
that review and why.

## Limitations

- INCR bursts only; no FIXED or WRAP
- 32-bit, word-aligned transfers only; no `WSTRB` (no partial writes)
- No AXI IDs; one burst in progress per channel
- The overlap driver never runs a read and a write to the same addresses at the
  same time (AXI defines no ordering between the channels, so the result would be
  ambiguous)

## Repository structure

```
RTL/                 axi4_fixed.v (slave), axi_memory.v, axi_buggy.v
Interfaces/       axi_interface.sv, mem_if.sv
Packages/         parameters_pkg.sv
Packages/AXI/     transaction, sequences, driver(s), monitor, agent, config,
                     scoreboard, coverage, env, tests
Packages/Memory/  memory-side transaction, monitor, agent, scoreboard, coverage
Assertions/       axi4_slave_sva.sv
Top/              axi_top.sv
Sim/              run.do, files.txt, wave.do
Reports/                coverage reports
REVIEW_LOG.md        self-review: every change and the reason for it
```

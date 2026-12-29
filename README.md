# AXI4 DMA Controller — RTL to GDSII

An educational memory-to-memory DMA controller implemented in SystemVerilog, verified using directed, constrained-random and UVM environments, and exercised through a 28 nm ASIC implementation flow.

## Project highlights

| Category | Recorded result |
|---|---|
| Interfaces | 32-bit AXI4 master, AXI4-Lite slave |
| Burst architecture | Configurable 1–16 beat INCR bursts; 16 × 32-bit FIFO |
| System regression | 545/545 tests across five seeds |
| Functional coverage | 100% of defined positive and fault scenario bins |
| Post-route timing | 1 GHz target, single typical PVT corner |
| Setup / hold WNS | +0.002 ns / 0.000 ns (reported precision) |
| Physical checks | 0 Innovus routing DRC and connectivity violations |
| 4 KB transfer throughput | 97.039 MB/s at 100 MHz RTL simulation clock |

## Learning objectives

- Design a memory-to-memory transfer datapath around AXI handshakes.
- Implement burst sizing, 4 KB boundary checking, register programming, status and interrupt generation.
- Verify data integrity, backpressure, error handling and recovery.
- Explore synthesis, timing constraints, placement, clock-tree synthesis, routing and gate-level simulation.

## Architecture

```mermaid
flowchart TD
    SW[AXI4-Lite host] --> REG[AXI-Lite slave and DMA registers]
    REG --> CTRL[DMA control FSM]
    CTRL --> BURST[Burst planner]
    BURST --> CTRL
    CTRL --> RD[AXI read engine]
    CTRL --> WR[AXI write engine]
    MEM1[Source memory] -->|AXI read data| RD
    RD --> FIFO[16 x 32-bit synchronous FIFO]
    FIFO --> WR
    WR -->|AXI write data| MEM2[Destination memory]
    CTRL --> IRQ[Status and interrupt]
    IRQ --> SW
```

The controller validates word-aligned addresses, transfer length and non-overlapping regions; limits each burst by remaining bytes, configured length, and both source/destination 4 KB boundaries; then reads, buffers and writes each burst. The current FSM sequences read and write bursts rather than fully overlapping the engines. Failed transfers trigger error reporting and FIFO cleanup.

## Verification

- Module and system directed tests, randomized transfers and fault scenarios.
- SystemVerilog assertions, reference memory models and UVM AXI-Lite/system verification.
- Recorded five-seed system regression: 109 tests per seed, 545 total, with the defined positive and fault coverage targets met.
- Separate UVM directed, random and error tests plus gate-level functional and post-layout SDF-annotated functional checks.

Run the system regression on an authorized Xcelium installation with `xrun` in PATH:

```bash
bash scripts/run_dma_regression.sh
# Optional explicit seed list:
bash scripts/run_dma_regression.sh 12345 23456
```

The scripts produce local build, log and coverage directories. No simulator binaries, raw institutional logs or proprietary PDK files are needed to read the RTL.

## Recorded performance and physical implementation

| 4 KB transfer burst length | Throughput at 100 MHz |
|---|---:|
| 1 beat | 25.006 MB/s |
| 4 beats | 60.637 MB/s |
| 8 beats | 80.094 MB/s |
| 16 beats | 97.039 MB/s |

This is about 3.88× improvement for the measured transfer between 1 and 16 beats, not a measurement at the 1 GHz physical timing target.

The recorded flow used Cadence Xcelium, SimVision, Genus and Innovus:

`RTL → verification → synthesis → floorplan → placement → CTS → routing → extraction → GDSII → post-layout GLS`

The synthesis frequency sweep met timing up to the highest tested synthesis target of 1.5 GHz; physical implementation was analyzed at 1 GHz, not 1.5 GHz. See the report for PPA and signoff qualifications.

## Evidence and documentation

- [Final project report](docs/FINAL_PROJECT_REPORT.md)
- [Recorded five-seed regression](docs/results/regression_summary.csv)
- [Recorded DMA performance sweep](docs/results/dma_performance.csv)
- [Synthesis sweep (250–1000 MHz)](docs/results/synthesis_sweep_250_1000.csv)
- [Synthesis sweep (1100–1500 MHz)](docs/results/synthesis_sweep_1100_1500.csv)
- [Curated physical implementation summary](docs/results/implementation_summary.md)

## Repository organization

| Directory | Contents |
|---|---|
| `rtl/` | DMA RTL modules |
| `interfaces/`, `assertions/` | SystemVerilog interfaces and protocol assertions |
| `tb/` | Directed/random/UVM testbenches and memory model |
| `filelists/`, `scripts/` | Simulation, synthesis and regression setup |
| `constraints/` | Timing constraints |
| `physical/scripts/`, `physical/mmmc/` | Implementation scripts; local technology inputs required |
| `docs/results/` | Curated, recorded quantitative results |

## Technology requirements and scope

Reproduction of the ASIC implementation requires a licensed tool environment, authorized 28 nm libraries, technology and extraction files, and regenerated design databases/netlists. Configure the site-specific environment variables used in the scripts (such as `DMA_LIBERTY`, `DMA_TECH_LEF`, `DMA_CELL_LEF`, `DMA_QRC_TECH`, `DMA_SITE`, `DMA_PNR_NETLIST`, `DMA_PNR_SDC`, `DMA_CELL_GDS` and `GLS_CELL_LIB`) locally. Supply an authorized GDS mapping file at the path expected by the export script. Post-route GLS uses `xrun` from PATH or an explicit `XRUN` executable and an authorized `GLS_CELL_LIB`.

The current file tree excludes raw implementation databases, generated netlists, GDSII, PDK files, simulator work directories and unreviewed screenshots. A current-branch cleanup is not a Git history purge; repository visibility and earlier commits need separate permission review.

This is an educational ASIC implementation, not a manufacturing-signoff design. The 1 GHz result is specific to the analyzed typical corner; margins are small, SDF path-delay annotation was partial (35.99%), and two minimum metal-density violations remain. Foundry DRC/LVS, multi-corner signoff, IR drop/EM and silicon measurements are not established. Functional coverage refers only to the defined scenario bins and is not RTL code coverage.

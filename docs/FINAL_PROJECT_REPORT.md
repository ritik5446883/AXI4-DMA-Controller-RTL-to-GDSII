# AXI4 DMA Controller
## RTL Design, UVM Verification and 28 nm ASIC Implementation

### Project Objective

Design, verify and physically implement a memory-to-memory
AXI4 DMA controller using an industry-standard ASIC flow.

### Architecture

- 32-bit AXI4 master interface
- AXI4-Lite register programming interface
- Configurable 1-16 beat INCR bursts
- 16 x 32-bit synchronous FIFO
- Independent AXI read and write engines
- DMA control FSM
- Automatic source and destination 4 KB boundary handling
- Interrupt generation
- Error detection and recovery
- Transfer progress tracking

### Verification

- Module-level directed verification completed
- 11 directed system tests passed
- 545/545 system tests across five regression seeds passed
- Positive functional coverage: 100%
- Fault functional coverage: 100%
- UVM AXI-Lite register transactions checked: 29
- UVM directed system copies passed: 6
- UVM randomized copies passed: 68
- UVM fault tests passed: 32
- Functional gate-level simulation passed
- Post-layout SDF-annotated functional tests passed: 6/6
- Destination words checked: 96
- UVM errors and fatal reports: 0

### ASIC Implementation

- Technology: TSMC 28 nm HPC+
- Timing corner: TT, 0.9 V, 25 degrees Celsius
- Target physical-design frequency: 1 GHz
- Clock period: 1 ns
- Final setup WNS: +0.002 ns
- Final hold WNS: 0.000 ns (reported precision)
- Setup and hold violating paths: 0
- TNS: 0 ns
- Total physical instances: 5797
- Non-filler instances: 4164
- Filler instances: 1633
- Die dimensions: 92.205 x 90.1 um
- Die area: 8307.67 um^2
- Clock sinks: 980
- Innovus routing DRC violations: 0
- Connectivity violations: 0
- GDS hierarchy verification: PASS

### Synthesis Frequency Exploration

- Frequency sweep: 250 MHz to 1500 MHz
- Highest tested synthesis frequency meeting timing: 1500 MHz
- Physical implementation target: 1000 MHz
- Synthesis cell count at 1000 MHz: 2856
- Synthesis standard-cell area at 1000 MHz: 3605.49 um^2
- Synthesis estimated power at 1000 MHz: 4.74255 mW

### DMA Performance

Measured using a 100 MHz RTL simulation clock.

- Maximum measured throughput: 101.587 MB/s
- Sustained 4 KB transfer throughput: 97.039 MB/s
- Sustained 4 KB transfer efficiency: 48.52%
  of the sequential read-then-write ideal
- Approximately 3.88x throughput improvement
  using 16-beat bursts versus single-beat transfers

### Generated Deliverables (recorded local implementation)

- axi_dma_top.gds
- axi_dma_top.def
- axi_dma_top.spef
- axi_dma_top.sdf
- axi_dma_top_pnr.v
- axi_dma_top_physical.v

### Final PPA Reports

The recorded final tool reports listed 5,047.056 µm² total instance area (4,164 non-filler instances) and 6.907669 mW estimated power. See [the curated implementation summary](results/implementation_summary.md) for the reported timing and scope. Raw tool outputs and technology-dependent artifacts are excluded from the current repository file tree.

The deliverables above were generated locally; they are not redistributed with the current source tree.

### Tools

- Cadence Xcelium 25.03
- Cadence SimVision
- Cadence Genus 20.10
- Cadence Innovus 21.19
- SystemVerilog, UVM, SVA, Tcl, Bash and Python

### Limitations and Future Work

- Timing closure demonstrated for a single typical PVT corner.
- Functional coverage is not equivalent to RTL code coverage.
- SDF path-delay annotation was 35.99%.
- Overall SDF timing-check annotation was 96.71%.
- Combined setup/hold annotation was 100%.
- SDF and negative timing-check warnings remain.
- Two minimum metal-density violations remain.
- Antenna verification found no violations but has
  incomplete library-data warnings.
- Foundry DRC/LVS, tap-cell compliance, IR drop,
  electromigration and multi-corner signoff remain unverified.
- No silicon fabrication or measurement was performed.

### Conclusion

The AXI4 DMA controller was successfully designed,
functionally verified, synthesized, placed, clock-tree
synthesized, routed and exported to GDSII.

The implementation meets the analyzed 1 GHz static timing
constraints and passes Innovus routing DRC and connectivity
checks. It is a completed educational and portfolio-level
ASIC implementation, not a manufacturing-signoff design.

# AXI4 DMA Controller — RTL-to-GDSII

A memory-to-memory AXI4 DMA controller designed using
SystemVerilog, verified using UVM and implemented using
the TSMC 28 nm HPC+ ASIC design flow.

## Project Highlights

- 32-bit AXI4 master and AXI4-Lite slave
- Configurable 1-16 beat bursts
- FIFO-based data transfer architecture
- Automatic 4 KB boundary handling
- Interrupt generation and fault recovery
- Directed and constrained-random verification
- 545 successful system regression tests
- 100% defined positive and fault functional coverage
- 1 GHz single-corner post-route timing closure
- Zero Innovus routing DRC and connectivity violations
- RTL-to-GDSII implementation completed

## Tools

- Cadence Xcelium and SimVision
- Cadence Genus
- Cadence Innovus
- SystemVerilog, UVM, SVA, Tcl, Python and Bash

## Documentation

- [Final Project Report](docs/FINAL_PROJECT_REPORT.md)
- [DMA Performance Results](docs/results/dma_performance.csv)

## Technology Requirements

This is a private repository containing authorized project
source files, simulation results, synthesis outputs,
physical design databases and GDSII deliverables.

An authorized PDK and EDA environment are required
to reproduce the physical implementation. Do not
redistribute restricted technology files.

This is an educational ASIC implementation project,
not a manufacturing-signoff design.

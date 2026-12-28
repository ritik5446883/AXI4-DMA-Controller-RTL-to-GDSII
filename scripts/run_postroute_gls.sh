#!/usr/bin/env bash

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)

BUILD="$ROOT/build/xcelium_dma_postroute"

mkdir -p "$BUILD" "$ROOT/sim"

XRUN="/App/Cadence/XCELIUM2503/tools/bin/xrun"

CELL_MODEL="/App/MuseTSMC28/HPCIP28/28HPC+IP/STD_CELL/9T/TSMCHOME/digital/Front_End/verilog/tcbn28hpcplusbwp30p140_110a/tcbn28hpcplusbwp30p140.v"

NETLIST="$ROOT/physical/outputs/axi_dma_top_pnr.v"

SDF="$ROOT/physical/outputs/axi_dma_top.sdf"

cd "$BUILD"

cat > dma_postroute.sdf_cmd <<SDFEOF
SDF_FILE = "$SDF",
SCOPE = tb_dma_uvm_system.dut,
LOG_FILE = "$ROOT/sim/dma_postroute_annotation.log",
MTM_CONTROL = "TYPICAL";
SDFEOF

echo "===================================="
echo "DMA POST-LAYOUT TIMING SIMULATION"
echo "===================================="

echo "Netlist: $NETLIST"
echo "SDF: $SDF"
echo "Testbench clock: 100 MHz"
echo "Delay selection: TYPICAL"

"$XRUN" \
    -sv \
    -uvm \
    -access +rwc \
    -timescale 1ns/1ps \
    -svseed 1 \
    -v "$CELL_MODEL" \
    "$NETLIST" \
    -f ../../filelists/dma_gls_system.f \
    -sdf_cmd_file dma_postroute.sdf_cmd \
    -sdf_verbose \
    -scopewise_sdfstats_log "$ROOT/sim/dma_postroute_sdfstats.log" \
    -top tb_dma_uvm_system \
    +UVM_TESTNAME=dma_system_test \
    +UVM_VERBOSITY=UVM_LOW \
    -l "$ROOT/sim/dma_postroute_gls.log"


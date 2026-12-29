#!/usr/bin/env bash

set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

if [[ $# -ne 2 ]]; then

    echo "Usage: $0 <netlist> <test_tag>"

    exit 1

fi

NETLIST="$(realpath "$1")"

TAG="$2"

if [[ ! -r "$NETLIST" ]]; then

    echo "ERROR: Netlist not found"

    exit 1

fi

if [[ -z "${GLS_CELL_LIB:-}" ||
      ! -r "${GLS_CELL_LIB:-}" ]]; then

    echo "ERROR: Configure GLS_CELL_LIB"

    exit 1

fi

BUILD="$ROOT/build/xcelium_gls_$TAG"

LOG="$ROOT/sim/gls_$TAG.log"

mkdir -p "$BUILD" "$ROOT/sim"

cd "$BUILD" || exit 1

xrun -sv \
     -uvm \
     -access +rwc \
     -timescale 1ns/1ps \
     -nospecify \
     -notimingchecks \
     -v "$GLS_CELL_LIB" \
     "$NETLIST" \
     -f ../../filelists/dma_gls_system.f \
     -top tb_dma_uvm_system \
     +UVM_TESTNAME=dma_system_test \
     +UVM_VERBOSITY=UVM_LOW \
     -l "$LOG"


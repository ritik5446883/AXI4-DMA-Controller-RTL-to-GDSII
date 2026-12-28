#!/usr/bin/env bash

set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

FREQUENCIES=(250 500 750 1000)

if [[ $# -gt 0 ]]; then
    FREQUENCIES=("$@")
fi


if [[ -z "${DMA_LIBERTY:-}" ||
      ! -r "${DMA_LIBERTY:-}" ]]; then

    echo "ERROR: Configure DMA_LIBERTY first"

    exit 1

fi


RUN_ID="$(date +%Y%m%d_%H%M%S)_$$"

SWEEP="$ROOT/reports/synthesis/sweep_$RUN_ID"

mkdir -p "$SWEEP"

CSV="$SWEEP/summary.csv"

echo "frequency_mhz,period_ns,io_delay_ns,reported_period_ps,setup_slack_ps,tns_ps,violating_paths,cell_count,cell_area,power_w,status" > "$CSV"


for FREQ in "${FREQUENCIES[@]}"; do

    if [[ ! "$FREQ" =~ ^[1-9][0-9]*$ ]]; then

        echo "Invalid frequency: $FREQ"

        exit 1

    fi

    PERIOD=$(awk -v f="$FREQ" \
        'BEGIN {printf "%.6f",1000/f}')

    HALF=$(awk -v p="$PERIOD" \
        'BEGIN {printf "%.6f",p/2}')

    IO_DELAY=$(awk -v p="$PERIOD" \
        'BEGIN {printf "%.6f",p*0.20}')


    OUT="$SWEEP/${FREQ}MHz"

    BUILD="$ROOT/build/genus_sweep_${RUN_ID}_${FREQ}"

    mkdir -p "$OUT/netlist" "$BUILD"


    # Maintain the same fractional I/O timing budget.

    sed \
        -e "s/-period 10.000/-period $PERIOD/" \
        -e "s/{0.000 5.000}/{0.000 $HALF}/" \
        -e "s/-max 2.000/-max $IO_DELAY/g" \
        "$ROOT/constraints/dma_100mhz.sdc" \
        > "$OUT/dma.sdc"


    echo "========================================"

    echo "Synthesizing at $FREQ MHz"

    echo "Clock period: $PERIOD ns"

    echo "I/O delay: $IO_DELAY ns"


    (
        cd "$BUILD" || exit 1

        export DMA_SWEEP_REPORT="$OUT"

        export DMA_SWEEP_NETLIST="$OUT/netlist"

        export DMA_SWEEP_SDC="$OUT/dma.sdc"

        genus -batch \
              -files "$ROOT/scripts/synth_dma_sweep.tcl"

    ) > "$OUT/genus.log" 2>&1

    RC=$?


    if [[ "$RC" -ne 0 ||
          ! -s "$OUT/qor.rpt" ||
          ! -s "$OUT/power.rpt" ]]; then

        echo "$FREQ,$PERIOD,$IO_DELAY,NA,NA,NA,NA,NA,NA,NA,SYNTHESIS_FAILED" \
            >> "$CSV"

        echo "Synthesis failed at $FREQ MHz"

        continue

    fi


    REPORTED_PERIOD=$(awk \
        '$1=="dma_clk" && NF==2 {print $2; exit}' \
        "$OUT/qor.rpt")


    read -r SLACK TNS VIOLATIONS <<< "$(awk \
        '$1=="dma_clk" && NF==4 {
            print $2,$3,$4; exit
        }' "$OUT/qor.rpt")"


    CELLS=$(awk \
        '$1=="Leaf" && $2=="Instance" && $3=="Count" {
            print $4; exit
        }' "$OUT/qor.rpt")


    AREA=$(awk \
        '$1=="Cell" && $2=="Area" {
            print $3; exit
        }' "$OUT/qor.rpt")


    POWER=$(awk \
        '$1=="Subtotal" {print $5; exit}' \
        "$OUT/power.rpt")


    STATUS="NO_TIMING_RESULT"

    if [[ -n "$SLACK" &&
          -n "$VIOLATIONS" ]]; then

        if awk -v s="$SLACK" \
               -v v="$VIOLATIONS" \
               'BEGIN {exit !(s>=0 && v==0)}'; then

            STATUS="TIMING_MET"

        else

            STATUS="TIMING_VIOLATED"

        fi

    fi


    echo "$FREQ,$PERIOD,$IO_DELAY,$REPORTED_PERIOD,$SLACK,$TNS,$VIOLATIONS,$CELLS,$AREA,$POWER,$STATUS" \
        >> "$CSV"

    echo "Setup slack: $SLACK ps"

    echo "Cell area: $AREA"

    echo "Power: $POWER W"

    echo "Status: $STATUS"

done

echo "========================================"

echo "FREQUENCY SWEEP COMPLETE"

echo "Report: $CSV"

echo "========================================"


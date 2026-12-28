#!/usr/bin/env bash

set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# Default random seeds
SEEDS=(12345 23456 34567 45678 56789)

# Allow custom seeds through command-line arguments
if [[ $# -gt 0 ]]; then
    SEEDS=("$@")
fi

if ! command -v xrun >/dev/null 2>&1; then
    echo "ERROR: xrun not available in PATH"
    exit 1
fi

RUN_ID="$(date +%Y%m%d_%H%M%S)_$$"

REPORT_DIR="$ROOT/regression/fault_${RUN_ID}"

mkdir -p "$REPORT_DIR" || exit 1

CSV="$REPORT_DIR/summary.csv"

echo "seed,status,exit_code,system_tests,random_tests,fault_tests,scenario_coverage,positive_coverage,fault_coverage,coverage_target,destination_words,read_bursts,write_bursts,read_beats,write_beats,discarded_words,cycles,coverage_db" > "$CSV"

TOTAL=0
PASSED=0
FAILED=0
COVERAGE_MET=0


# Extract verification statistics from Xcelium log.
metric() {

    local label="$1"
    local file="$2"

    if [[ ! -r "$file" ]]; then
        echo "NA"
        return
    fi

    awk -F ':' -v label="$label" '

        {
            key = $1

            gsub(/^[[:space:]]+|[[:space:]]+$/,
                 "", key)

            if (key == label) {

                value = $2

                gsub(/^[[:space:]]+|[[:space:]]+$/,
                     "", value)

                result = value
            }
        }

        END {
            if (result != "")
                print result
            else
                print "NA"
        }

    ' "$file"
}


echo "============================================"
echo " AXI4 DMA AUTOMATED REGRESSION"
echo "============================================"
echo "Seeds: ${SEEDS[*]}"
echo "Report directory: $REPORT_DIR"
echo "============================================"


for SEED in "${SEEDS[@]}"; do

    if [[ ! "$SEED" =~ ^[0-9]+$ ]]; then

        echo "Invalid seed: $SEED"

        exit 1

    fi

    TOTAL=$((TOTAL + 1))

    BUILD_DIR="$ROOT/build/fault_${RUN_ID}_${TOTAL}_${SEED}"

    mkdir -p "$BUILD_DIR/sim" || exit 1

    LOG="$REPORT_DIR/seed_${TOTAL}_${SEED}.log"

    CONSOLE="$REPORT_DIR/seed_${TOTAL}_${SEED}.console.log"

    echo ""
    echo "Running seed $SEED ..."

    (
        cd "$BUILD_DIR" || exit 1

        xrun -sv \
             -access +rwc \
             -svseed "$SEED" \
             -coverage all \
             -covtest "fault_seed_${SEED}" \
             -f ../../filelists/dma_fault.f \
             -top tb_axi_dma_fault \
             -l "$LOG"

    ) > "$CONSOLE" 2>&1

    RC=$?

    SYSTEM=$(metric "SYSTEM TESTS PASSED" "$LOG")

    RANDOM_TESTS=$(metric "RANDOM TESTS PASSED" "$LOG")

    FAULTS=$(metric "RANDOM FAULT TESTS PASSED" "$LOG")

    SCENARIO=$(metric "SCENARIO COVERAGE" "$LOG")

    POS_COV=$(metric "POSITIVE FUNCTIONAL COVERAGE" "$LOG")

    FAULT_COV=$(metric "FAULT FUNCTIONAL COVERAGE" "$LOG")

    WORDS=$(metric "DESTINATION WORDS CHECKED" "$LOG")

    AR=$(metric "TOTAL AXI READ BURSTS" "$LOG")

    AW=$(metric "TOTAL AXI WRITE BURSTS" "$LOG")

    R=$(metric "R handshakes" "$LOG")

    W=$(metric "W handshakes" "$LOG")

    DISCARD=$(metric "Discarded words" "$LOG")

    CYCLES=$(metric "Monitored cycles" "$LOG")


    # Determine simulation pass/fail.

    STATUS="FAIL"

    if [[ "$RC" -eq 0 &&
          "$SYSTEM" == "109" &&
          "$RANDOM_TESTS" == "64" &&
          "$FAULTS" == "32" &&
          "$SCENARIO" == "64/64" ]] &&
       grep -qF "COMPLETE DMA VERIFICATION PASSED" "$LOG" &&
       ! grep -Eq '\*[EF],' "$LOG"; then

        STATUS="PASS"

        PASSED=$((PASSED + 1))

    else

        FAILED=$((FAILED + 1))

    fi


    # Functional coverage is tracked separately.

    TARGET="NOT_MET"

    if [[ "$POS_COV" == "100.00%" &&
          "$FAULT_COV" == "100.00%" ]]; then

        TARGET="MET"

        COVERAGE_MET=$((COVERAGE_MET + 1))

    fi


    # Confirm coverage database generation.

    DB="NO"

    if [[ -d "$BUILD_DIR/cov_work" ]] &&
       [[ -n "$(find "$BUILD_DIR/cov_work" \
                     -name '*.ucd' \
                     -print -quit)" ]]; then

        DB="YES"

    fi


    ROW=(

        "$SEED"
        "$STATUS"
        "$RC"
        "$SYSTEM"
        "$RANDOM_TESTS"
        "$FAULTS"
        "$SCENARIO"
        "$POS_COV"
        "$FAULT_COV"
        "$TARGET"
        "$WORDS"
        "$AR"
        "$AW"
        "$R"
        "$W"
        "$DISCARD"
        "$CYCLES"
        "$DB"

    )

    (
        IFS=,
        echo "${ROW[*]}"
    ) >> "$CSV"


    echo "Seed             : $SEED"
    echo "Status           : $STATUS"
    echo "System tests     : $SYSTEM"
    echo "Positive coverage: $POS_COV"
    echo "Fault coverage   : $FAULT_COV"
    echo "Coverage target  : $TARGET"
    echo "Coverage database: $DB"

done


echo ""
echo "============================================"
echo " REGRESSION SUMMARY"
echo "============================================"
echo "Total simulations     : $TOTAL"
echo "Passed simulations    : $PASSED"
echo "Failed simulations    : $FAILED"
echo "Coverage target met   : $COVERAGE_MET"
echo "CSV report            : $CSV"
echo "============================================"

if [[ "$FAILED" -gt 0 ]]; then

    echo "REGRESSION FAILED"
    exit 1

fi

echo "REGRESSION PASSED"


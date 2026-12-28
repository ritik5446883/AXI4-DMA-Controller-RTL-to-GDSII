
set ROOT [file normalize ../..]
set DB_DIR "$ROOT/physical/db"
set RPT_DIR "$ROOT/reports/physical/cts"

file mkdir $RPT_DIR

setMultiCpuUsage -localCpu 4

restoreDesign \
    "$DB_DIR/dma_placed_28nm_trial.enc.dat" \
    axi_dma_top

setDesignMode -process 28

# -----------------------------------
# 1. Pre-CTS validation
# -----------------------------------

checkPlace

set_verify_drc_mode \
    -ignore_trial_route true \
    -limit 10000

verify_drc \
    -report "$RPT_DIR/prects_geometry.rpt"

set fp [open "$RPT_DIR/prects_geometry.rpt" r]
set drc_result [read $fp]
close $fp

if {![string match \
    "*No DRC violations were found*" \
    $drc_result]} {

    puts "STOP: Review pre-CTS geometry violations"
    exit 1
}

verifyConnectivity \
    -nets {VDD VSS} \
    -type special \
    -report "$RPT_DIR/prects_pg.rpt"

set fp [open "$RPT_DIR/prects_pg.rpt" r]
set pg_result [read $fp]
close $fp

if {![string match \
    "*Found no problems or warnings*" \
    $pg_result]} {

    puts "STOP: Review power connectivity"
    exit 1
}

set_verify_drc_mode -ignore_trial_route false

puts "PRE-CTS VALIDATION PASSED"

# -----------------------------------
# 2. Configure clock tree synthesis
# -----------------------------------

set_ccopt_property buffer_cells {
    CKBD1BWP30P140
    CKBD2BWP30P140
    CKBD4BWP30P140
    CKBD8BWP30P140
    CKBD12BWP30P140
}

set_ccopt_property inverter_cells {
    CKND1BWP30P140
    CKND2BWP30P140
    CKND4BWP30P140
    CKND8BWP30P140
}

set_ccopt_property target_skew 0.050
set_ccopt_property target_max_trans 0.100

# -----------------------------------
# 3. Generate clock specification
# -----------------------------------

create_ccopt_clock_tree_spec \
    -file "$RPT_DIR/dma_ccopt.spec"

source "$RPT_DIR/dma_ccopt.spec"

# -----------------------------------
# 4. Execute clock tree synthesis
# -----------------------------------

ccopt_design -cts

puts "CLOCK TREE SYNTHESIS COMPLETED"

globalNetConnect VDD \
    -type pgpin -pin VDD -inst *

globalNetConnect VSS \
    -type pgpin -pin VSS -inst *

# -----------------------------------
# 5. Clock tree reports
# -----------------------------------

report_ccopt_clock_trees \
    -file "$RPT_DIR/clock_trees.rpt"

report_ccopt_skew_groups \
    -file "$RPT_DIR/skew_groups.rpt"

# -----------------------------------
# 6. Timing analysis
# -----------------------------------

timeDesign -postCTS \
    -outDir "$RPT_DIR/setup" \
    -prefix dma_postcts_setup

timeDesign -postCTS -hold \
    -outDir "$RPT_DIR/hold" \
    -prefix dma_postcts_hold

checkPlace

# -----------------------------------
# 7. Save CTS checkpoint
# -----------------------------------

saveDesign "$DB_DIR/dma_cts.enc"

puts "===================================="
puts "CTS CHECKPOINT SAVED"
puts "===================================="

exit


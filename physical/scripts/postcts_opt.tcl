
set ROOT [file normalize ../..]
set DB_DIR "$ROOT/physical/db"
set RPT_DIR "$ROOT/reports/physical/postcts"

file mkdir $RPT_DIR

setMultiCpuUsage -localCpu 4

restoreDesign \
    "$DB_DIR/dma_cts.enc.dat" \
    axi_dma_top

setDesignMode -process 28

puts "===================================="
puts "POST-CTS TIMING OPTIMIZATION"
puts "===================================="

puts "Initial instances: [dbGet top.numInsts]"

# -----------------------------------
# 1. Protect setup timing
# -----------------------------------

setOptMode -fixHoldAllowSetupTnsDegrade false

# -----------------------------------
# 2. Setup optimization
# -----------------------------------

optDesign -postCTS \
    -outDir "$RPT_DIR/setup_optimization"

# -----------------------------------
# 3. Hold optimization
# -----------------------------------

optDesign -postCTS -hold \
    -outDir "$RPT_DIR/hold_optimization" \
    -holdVioData "$RPT_DIR/remaining_hold.rpt"

# -----------------------------------
# 4. Connect newly inserted cells
# -----------------------------------

globalNetConnect VDD \
    -type pgpin -pin VDD -inst *

globalNetConnect VSS \
    -type pgpin -pin VSS -inst *

checkPlace

# -----------------------------------
# 5. Final post-CTS timing reports
# -----------------------------------

puts "FINAL POST-CTS SETUP TIMING"

timeDesign -postCTS \
    -outDir "$RPT_DIR/final_setup" \
    -prefix dma_postcts_setup

puts "FINAL POST-CTS HOLD TIMING"

timeDesign -postCTS -hold \
    -outDir "$RPT_DIR/final_hold" \
    -prefix dma_postcts_hold

# -----------------------------------
# 6. Verify power connectivity
# -----------------------------------

verifyConnectivity \
    -nets {VDD VSS} \
    -type special \
    -report "$RPT_DIR/pg_connectivity.rpt"

puts "Final instances: [dbGet top.numInsts]"

# -----------------------------------
# 7. Save optimized checkpoint
# -----------------------------------

saveDesign "$DB_DIR/dma_postcts_opt.enc"

puts "===================================="
puts "POST-CTS OPTIMIZATION COMPLETED"
puts "===================================="

exit


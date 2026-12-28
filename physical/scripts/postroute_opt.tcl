
set ROOT [file normalize ../..]
set DB_DIR "$ROOT/physical/db"
set RPT_DIR "$ROOT/reports/physical/postroute_opt"

file mkdir $RPT_DIR

setMultiCpuUsage -localCpu 4

restoreDesign \
    "$DB_DIR/dma_routed_analyzed.enc.dat" \
    axi_dma_top

setDesignMode -process 28

setAnalysisMode \
    -analysisType onChipVariation \
    -cppr both

setDelayCalMode -siAware true

setExtractRCMode \
    -engine postRoute \
    -effortLevel medium

setOptMode \
    -fixHoldAllowSetupTnsDegrade false

puts "Initial instances: [dbGet top.numInsts]"

# -----------------------------------
# 1. Repair remaining hold violations
# -----------------------------------

optDesign -postRoute -hold \
    -outDir "$RPT_DIR/optimization" \
    -holdVioData "$RPT_DIR/remaining_hold.rpt"

# -----------------------------------
# 2. Update power connections
# -----------------------------------

globalNetConnect VDD \
    -type pgpin -pin VDD -inst *

globalNetConnect VSS \
    -type pgpin -pin VSS -inst *

checkPlace

# -----------------------------------
# 3. Re-extract parasitics after ECO
# -----------------------------------

extractRC

# -----------------------------------
# 4. Final setup analysis
# -----------------------------------

timeDesign -postRoute \
    -outDir "$RPT_DIR/setup" \
    -prefix dma_final_setup

# -----------------------------------
# 5. Final hold analysis
# -----------------------------------

timeDesign -postRoute -hold \
    -outDir "$RPT_DIR/hold" \
    -prefix dma_final_hold

# -----------------------------------
# 6. Final geometry and connectivity
# -----------------------------------

set_verify_drc_mode \
    -ignore_trial_route false \
    -limit 10000

verify_drc \
    -report "$RPT_DIR/final_drc.rpt"

verifyConnectivity \
    -type all \
    -report "$RPT_DIR/final_connectivity.rpt"

puts "Final instances: [dbGet top.numInsts]"

# -----------------------------------
# 7. Save optimized routed database
# -----------------------------------

saveDesign "$DB_DIR/dma_postroute_opt.enc"

puts "===================================="
puts "POST-ROUTE OPTIMIZATION COMPLETED"
puts "===================================="

exit


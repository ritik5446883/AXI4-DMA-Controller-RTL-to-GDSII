
set ROOT [file normalize ../..]
set DB_DIR "$ROOT/physical/db"
set RPT_DIR "$ROOT/reports/physical/postroute"

file mkdir $RPT_DIR

setMultiCpuUsage -localCpu 4

restoreDesign \
    "$DB_DIR/dma_routed.enc.dat" \
    axi_dma_top

setDesignMode -process 28

# -----------------------------------
# 1. Configure post-route STA
# -----------------------------------

setAnalysisMode \
    -analysisType onChipVariation \
    -cppr both

setDelayCalMode -siAware true

# -----------------------------------
# 2. Extract routed parasitics
# -----------------------------------

setExtractRCMode \
    -engine postRoute \
    -effortLevel medium

extractRC

# -----------------------------------
# 3. Setup timing analysis
# -----------------------------------

puts "POST-ROUTE SETUP TIMING"

timeDesign -postRoute \
    -outDir "$RPT_DIR/setup" \
    -prefix dma_postroute_setup

# -----------------------------------
# 4. Hold timing analysis
# -----------------------------------

puts "POST-ROUTE HOLD TIMING"

timeDesign -postRoute -hold \
    -outDir "$RPT_DIR/hold" \
    -prefix dma_postroute_hold

# -----------------------------------
# 5. Save analyzed routed design
# -----------------------------------

saveDesign "$DB_DIR/dma_routed_analyzed.enc"

puts "===================================="
puts "POST-ROUTE STA COMPLETED"
puts "===================================="

exit


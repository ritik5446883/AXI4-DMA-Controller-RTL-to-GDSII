
set ROOT [file normalize ../..]
set DB_DIR "$ROOT/physical/db"
set RPT_DIR "$ROOT/reports/physical/route"

file mkdir $RPT_DIR

setMultiCpuUsage -localCpu 4

restoreDesign \
    "$DB_DIR/dma_postcts_opt.enc.dat" \
    axi_dma_top

setDesignMode -process 28

puts "===================================="
puts "DMA GLOBAL AND DETAILED ROUTING"
puts "===================================="

checkPlace

# -----------------------------------
# 1. NanoRoute configuration
# -----------------------------------

setNanoRouteMode -routeBottomRoutingLayer 1
setNanoRouteMode -routeTopRoutingLayer 7

setNanoRouteMode -routeWithTimingDriven true
setNanoRouteMode -routeWithSiDriven true

# -----------------------------------
# 2. Global and detailed routing
# -----------------------------------

routeDesign -globalDetail

puts "GLOBAL AND DETAILED ROUTING COMPLETED"

# Save the routed checkpoint before analysis

saveDesign "$DB_DIR/dma_routed.enc"

puts "ROUTED CHECKPOINT SAVED"

# -----------------------------------
# 3. Connectivity verification
# -----------------------------------

verifyConnectivity \
    -type all \
    -error 10000 \
    -warning 10000 \
    -report "$RPT_DIR/connectivity.rpt"

# -----------------------------------
# 4. Physical DRC verification
# -----------------------------------

set_verify_drc_mode \
    -ignore_trial_route false \
    -limit 10000

verify_drc \
    -report "$RPT_DIR/routed_drc.rpt"

# -----------------------------------
# 5. Post-route parasitic extraction
# -----------------------------------

setExtractRCMode \
    -engine postRoute \
    -effortLevel medium

extractRC

puts "POST-ROUTE RC EXTRACTION COMPLETED"

# -----------------------------------
# 6. Post-route static timing analysis
# -----------------------------------

puts "POST-ROUTE SETUP TIMING"

timeDesign -postRoute \
    -outDir "$RPT_DIR/setup" \
    -prefix dma_postroute_setup

puts "POST-ROUTE HOLD TIMING"

timeDesign -postRoute -hold \
    -outDir "$RPT_DIR/hold" \
    -prefix dma_postroute_hold

puts "===================================="
puts "ROUTING AND TIMING ANALYSIS COMPLETED"
puts "===================================="

exit


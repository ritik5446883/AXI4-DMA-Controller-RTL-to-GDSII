
set ROOT [file normalize ../..]
set DB_DIR "$ROOT/physical/db"
set RPT_DIR "$ROOT/reports/physical"

setMultiCpuUsage -localCpu 4

restoreDesign \
    "$DB_DIR/dma_placed.enc.dat" \
    axi_dma_top

puts "===================================="
puts "PLACEMENT LEGALITY CHECK"
puts "===================================="

checkPlace

puts "===================================="
puts "POWER CONNECTIVITY CHECK"
puts "===================================="

verifyConnectivity \
    -nets {VDD VSS} \
    -type special \
    -report "$RPT_DIR/placed_pg_connectivity.rpt"

puts "===================================="
puts "PLACEMENT DRC CHECK"
puts "===================================="

verify_drc \
    -report "$RPT_DIR/placed_drc.rpt"

puts "===================================="
puts "PRE-CTS HOLD ANALYSIS"
puts "===================================="

timeDesign -preCTS -hold \
    -outDir "$RPT_DIR/prects" \
    -prefix dma_prects_hold

puts "===================================="
puts "PLACEMENT VERIFICATION COMPLETED"
puts "===================================="

exit



set ROOT [file normalize ../..]
set DB_DIR "$ROOT/physical/db"
set RPT_DIR "$ROOT/reports/physical"

puts "===================================="
puts "RESTORING DMA POWER PLAN"
puts "===================================="

restoreDesign \
    "$DB_DIR/dma_powerplan.enc.dat" \
    axi_dma_top

puts "POWER PLAN RESTORED"

verifyGeometry \
    -report "$RPT_DIR/powerplan_geometry.rpt"

puts "===================================="
puts "POWER GEOMETRY CHECK COMPLETED"
puts "===================================="

exit


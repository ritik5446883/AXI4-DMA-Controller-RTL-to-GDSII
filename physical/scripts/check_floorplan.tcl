
set ROOT [file normalize ../..]

set DB_DIR $ROOT/physical/db

puts "RESTORING DMA FLOORPLAN"

if {[catch {

    restoreDesign \
        $DB_DIR/dma_floorplan.enc.dat \
        axi_dma_top

} message]} {

    puts stderr "FLOORPLAN RESTORE FAILED: $message"

    exit 1

}

puts "DESIGN: [dbGet top.name]"

puts "FLOORPLAN: [dbGet top.fPlan.box]"

puts "INSTANCES: [llength [dbGet top.insts.name]]"

checkDesign -netlist

puts "===================================="

puts "FLOORPLAN RESTORE PASSED"

puts "===================================="

exit


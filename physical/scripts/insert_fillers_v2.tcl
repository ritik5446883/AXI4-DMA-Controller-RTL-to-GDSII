set ROOT [file normalize ../..]

set RPT_DIR "$ROOT/reports/physical/finishing_v2"

file mkdir $RPT_DIR

setMultiCpuUsage -localCpu 4

puts "===================================="
puts "RESTORING TIMING-CLOSED DMA DESIGN"
puts "===================================="

restoreDesign \
    "$ROOT/physical/db/dma_postroute_opt.enc.dat" \
    axi_dma_top

setDesignMode -process 28

setAnalysisMode \
    -analysisType onChipVariation \
    -cppr both

setDelayCalMode -siAware true

set before [llength [dbGet top.insts.name]]

puts "Initial instances: $before"

# Power and ground connectivity rules

globalNetConnect VDD \
    -type pgpin -pin VDD -inst *

globalNetConnect VSS \
    -type pgpin -pin VSS -inst *

# Filler cells from largest to smallest


set filler_cells [list FILL64BWP30P140 FILL32BWP30P140 FILL16BWP30P140 FILL8BWP30P140 FILL4BWP30P140 FILL3BWP30P140 FILL2BWP30P140]

foreach cell $filler_cells {

    set found [dbGet -e head.libCells.name $cell]

    puts "Library check: $cell -> $found"

    if {[lsearch -exact $found $cell] < 0} {
        error "Missing filler library cell: $cell"
    }
}

puts "===================================="
puts "INSERTING FILLER CELLS"
puts "===================================="

addFiller -cell $filler_cells -prefix DMA_FILL -doDRC true


globalNetConnect VDD \
    -type pgpin -pin VDD -inst *

globalNetConnect VSS \
    -type pgpin -pin VSS -inst *

set after [llength [dbGet top.insts.name]]

puts "===================================="
puts "FILLER INSERTION SUMMARY"
puts "===================================="

puts "Initial instances: $before"
puts "Final instances: $after"
puts "Inserted instances: [expr {$after-$before}]"

if {$after <= $before} {
    error "FILLER INSERTION FAILED: No cells inserted"
}

puts "CHECKING PLACEMENT"

checkPlace

puts "CHECKING DRC"

set_verify_drc_mode \
    -ignore_trial_route false \
    -limit 10000

verify_drc \
    -report "$RPT_DIR/filler_drc.rpt"

puts "CHECKING CONNECTIVITY"

verifyConnectivity \
    -type all \
    -error 10000 \
    -warning 10000 \
    -report "$RPT_DIR/filler_connectivity.rpt"

puts "CHECKING POWER CONNECTIVITY"

verifyConnectivity \
    -nets {VDD VSS} \
    -type special \
    -report "$RPT_DIR/filler_pg.rpt"

puts "EXTRACTING POST-FILLER PARASITICS"

setExtractRCMode \
    -engine postRoute \
    -effortLevel medium

extractRC

puts "POST-FILLER SETUP TIMING"

timeDesign -postRoute \
    -outDir "$RPT_DIR/setup" \
    -prefix dma_filler_setup

puts "POST-FILLER HOLD TIMING"

timeDesign -postRoute -hold \
    -outDir "$RPT_DIR/hold" \
    -prefix dma_filler_hold

saveDesign \
    "$ROOT/physical/db/dma_filled.enc"

puts "===================================="
puts "FILLER INSERTION AND VERIFICATION COMPLETED"
puts "===================================="

exit


#================================================
# AXI4 DMA Controller - Initial Physical Design
#================================================

set ROOT [file normalize ../..]

set REPORT_DIR $ROOT/reports/physical

set DB_DIR $ROOT/physical/db

file mkdir $REPORT_DIR

file mkdir $DB_DIR


# Check physical design input files.

foreach var {

    DMA_TECH_LEF
    DMA_CELL_LEF
    DMA_QRC_TECH
    DMA_LIBERTY
    DMA_PNR_NETLIST
    DMA_PNR_SDC

} {

    if {![info exists ::env($var)]} {

        puts stderr "ERROR: $var not defined"

        exit 1

    }

    if {![file exists $::env($var)]} {

        puts stderr "ERROR: File missing: $::env($var)"

        exit 1

    }

}


# Verify the placement site.

if {![info exists ::env(DMA_SITE)] ||
    $::env(DMA_SITE) eq ""} {

    puts stderr "ERROR: Placement site not defined"

    exit 1

}


# Design initialization

set init_top_cell axi_dma_top

set init_verilog [list $::env(DMA_PNR_NETLIST)]

set init_lef_file [list \
    $::env(DMA_TECH_LEF) \
    $::env(DMA_CELL_LEF) \
]

set init_mmmc_file $ROOT/physical/mmmc/dma_mmmc.tcl

set init_pwr_net VDD

set init_gnd_net VSS


puts "===================================="
puts "INITIALIZING DMA PHYSICAL DESIGN"
puts "===================================="

init_design


# Initial design checks.

checkDesign -netlist


# Floorplan:
# aspect ratio = 1
# utilization  = 55%
# core-to-die margins = 5 um

floorPlan \
    -site $::env(DMA_SITE) \
    -r 1.0 0.55 5.0 5.0 5.0 5.0


puts "===================================="
puts "DMA FLOORPLAN CREATED"
puts "===================================="

puts "Floorplan box: [dbGet top.fPlan.box]"

puts "Instance count: [llength [dbGet top.insts.name]]"


# Save the floorplan checkpoint.

saveDesign $DB_DIR/dma_floorplan.enc


puts "FLOORPLAN CHECKPOINT SAVED"

exit


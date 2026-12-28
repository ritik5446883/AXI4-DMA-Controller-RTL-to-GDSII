
#====================================================
# AXI4 DMA Controller - Power Planning
#====================================================

set ROOT [file normalize ../..]

set DB_DIR $ROOT/physical/db


# Restore validated floorplan.

restoreDesign \
    $DB_DIR/dma_floorplan.enc.dat \
    axi_dma_top


# Connect global power and ground nets.

globalNetConnect VDD \
    -type pgpin \
    -pin VDD \
    -inst *

globalNetConnect VSS \
    -type pgpin \
    -pin VSS \
    -inst *


# Create the core power rings.

addRing \
    -nets {VDD VSS} \
    -type core_rings \
    -follow core \
    -layer {top M5 bottom M5 left M6 right M6} \
    -width 0.6 \
    -spacing 0.5 \
    -offset 0.5


puts "CORE POWER RINGS CREATED"


# Configure stripe vias.

setAddStripeMode \
    -stacked_via_bottom_layer M5 \
    -stacked_via_top_layer M6


# Vertical M6 power stripes.

addStripe \
    -nets {VDD VSS} \
    -layer M6 \
    -direction vertical \
    -width 0.4 \
    -spacing 0.4 \
    -set_to_set_distance 16 \
    -start_from left \
    -start_offset 8


# Horizontal M5 power stripes.

addStripe \
    -nets {VDD VSS} \
    -layer M5 \
    -direction horizontal \
    -width 0.4 \
    -spacing 0.4 \
    -set_to_set_distance 16 \
    -start_from bottom \
    -start_offset 8


puts "POWER STRIPES CREATED"


# Save power planning checkpoint.

saveDesign $DB_DIR/dma_powerplan.enc


puts "===================================="

puts "DMA POWER PLANNING COMPLETED"

puts "===================================="

exit


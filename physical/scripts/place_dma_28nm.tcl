
set ROOT [file normalize ../..]
set DB_DIR "$ROOT/physical/db"
set RPT_DIR "$ROOT/reports/physical"

file mkdir "$RPT_DIR/placement_28nm/prects"

setMultiCpuUsage -localCpu 4

puts "===================================="
puts "DMA PHYSICAL PLACEMENT"
puts "===================================="

restoreDesign \
    "$DB_DIR/dma_powerplan.enc.dat" \
    axi_dma_top

setDesignMode -process 28
set_verify_drc_mode -limit 10000

file mkdir "$RPT_DIR/placement_28nm"

# ------------------------------------
# 1. Group top-level interface pins
# ------------------------------------

set left_pins {}
set right_pins {}
set top_pins {}
set bottom_pins {}

foreach pin [dbGet top.terms.name] {

    if {$pin eq "VDD" || $pin eq "VSS"} {
        continue
    }

    if {[string match "s_axi_*" $pin]} {

        lappend left_pins $pin

    } elseif {[string match "m_axi_ar*" $pin] ||
              [string match "m_axi_r*" $pin]} {

        lappend right_pins $pin

    } elseif {[string match "m_axi_aw*" $pin] ||
              [string match "m_axi_w*" $pin] ||
              [string match "m_axi_b*" $pin]} {

        lappend top_pins $pin

    } else {

        lappend bottom_pins $pin
    }
}

set left_pins [lsort -dictionary $left_pins]
set right_pins [lsort -dictionary $right_pins]
set top_pins [lsort -dictionary $top_pins]
set bottom_pins [lsort -dictionary $bottom_pins]

puts "AXI-Lite pins  : [llength $left_pins]"
puts "AXI read pins  : [llength $right_pins]"
puts "AXI write pins : [llength $top_pins]"
puts "Control pins   : [llength $bottom_pins]"
puts "Control list   : $bottom_pins"

# ------------------------------------
# 2. Physical pin assignment
# ------------------------------------

proc assign_pins {pins side layer} {

    if {[llength $pins] > 0} {

        editPin \
            -pin $pins \
            -side $side \
            -layer $layer \
            -spreadType SIDE \
            -spreadDirection clockwise \
            -fixedPin 1 \
            -fixOverlap 1
    }
}

setPinAssignMode -pinEditInBatch true

assign_pins $left_pins LEFT M3
assign_pins $right_pins RIGHT M3
assign_pins $top_pins TOP M4
assign_pins $bottom_pins BOTTOM M4

setPinAssignMode -pinEditInBatch false

puts "PIN PLACEMENT COMPLETED"

puts "DRC STAGE A: AFTER PIN ASSIGNMENT"

verify_drc -report "$RPT_DIR/placement_28nm/stage_a_pins.rpt"


# ------------------------------------
# 3. Timing-driven cell placement
# ------------------------------------

place_opt_design

puts "STANDARD CELL PLACEMENT COMPLETED"

checkPlace

puts "DRC STAGE B: BEFORE POWER ROUTING"

verify_drc -report "$RPT_DIR/placement_28nm/stage_b_placement.rpt"


# ------------------------------------
# 4. Connect standard-cell power rails
# ------------------------------------

globalNetConnect VDD \
    -type pgpin -pin VDD -inst *

globalNetConnect VSS \
    -type pgpin -pin VSS -inst *

sroute \
    -connect {corePin} \
    -nets {VDD VSS} \
    -corePinTarget {ring} \
    -allowJogging 1 \
    -allowLayerChange 1 \
    -layerChangeRange {M1 M6} \
    -targetViaLayerRange {M1 M6} \
    -crossoverViaLayerRange {M1 M6}

puts "STANDARD CELL POWER ROUTING COMPLETED"

puts "DRC STAGE C: AFTER POWER ROUTING"

verify_drc -report "$RPT_DIR/placement_28nm/stage_c_power.rpt"


# ------------------------------------
# 5. Pre-CTS timing analysis
# ------------------------------------

timeDesign -preCTS \
    -outDir "$RPT_DIR/placement_28nm/prects" \
    -prefix dma_prects

puts "===================================="
puts "PLACEMENT SUMMARY"
puts "===================================="

puts "Instance count: [dbGet top.numInsts]"
puts "Floorplan box: [dbGet top.fPlan.box]"

# ------------------------------------
# 6. Save placement checkpoint
# ------------------------------------

saveDesign "$DB_DIR/dma_placed_28nm_trial.enc"

puts "PLACEMENT CHECKPOINT SAVED"

exit


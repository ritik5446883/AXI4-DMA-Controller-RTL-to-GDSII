set ROOT [file normalize ../..]

set OUT "$ROOT/physical/outputs"
set RPT "$ROOT/reports/physical/export"

file mkdir $OUT
file mkdir $RPT

setMultiCpuUsage -localCpu 4

puts "===================================="
puts "RESTORING FILLED DMA DESIGN"
puts "===================================="

restoreDesign \
    "$ROOT/physical/db/dma_filled.enc.dat" \
    axi_dma_top

setDesignMode -process 28

setAnalysisMode \
    -analysisType onChipVariation \
    -cppr both

setDelayCalMode -siAware true

puts "Final instances: [llength [dbGet top.insts.name]]"
puts "Die box: [dbGet top.fPlan.box]"

# Additional physical verification

puts "CHECKING PROCESS ANTENNA"

if {[catch {
    verifyProcessAntenna -report "$RPT/antenna.rpt"
} msg]} {
    puts "ANTENNA CHECK LIMITATION: $msg"
}

puts "CHECKING METAL DENSITY"

if {[catch {
    verifyMetalDensity -report "$RPT/metal_density.rpt"
} msg]} {
    puts "DENSITY CHECK LIMITATION: $msg"
}

# Extract parasitics

puts "EXTRACTING ROUTED PARASITICS"

setExtractRCMode \
    -engine postRoute \
    -effortLevel medium

extractRC

# Generate SPEF

puts "EXPORTING SPEF"

rcOut \
    -rc_corner RC_TYP \
    -spef "$OUT/axi_dma_top.spef"

# Generate SDF

puts "EXPORTING SDF"

write_sdf \
    -version 3.0 \
    -min_view VIEW_TT \
    -typ_view VIEW_TT \
    -max_view VIEW_TT \
    -recompute_delay_calc \
    "$OUT/axi_dma_top.sdf"

# Filler cell list

set fillers [list FILL64BWP30P140 FILL32BWP30P140 FILL16BWP30P140 FILL8BWP30P140 FILL4BWP30P140 FILL3BWP30P140 FILL2BWP30P140]

# Logical netlist for simulation

puts "EXPORTING LOGICAL NETLIST"

saveNetlist \
    -excludeLeafCell \
    -excludeCellInst $fillers \
    "$OUT/axi_dma_top_pnr.v"

# Physical netlist

puts "EXPORTING PHYSICAL NETLIST"

saveNetlist \
    -phys \
    -includePowerGround \
    -includePhysicalCell $fillers \
    -excludeLeafCell \
    "$OUT/axi_dma_top_physical.v"

# Export DEF

puts "EXPORTING DEF"

defOut \
    -floorplan \
    -netlist \
    -routing \
    "$OUT/axi_dma_top.def"

# Export GDSII

puts "EXPORTING GDSII"

streamOut "$OUT/axi_dma_top.gds" \
    -mapFile "$ROOT/physical/inputs/gdsout_4X2Z.map" \
    -libName DMA28 \
    -merge [list $env(DMA_CELL_GDS)] \
    -units 2000 \
    -mode ALL

# Confirm all files were created

foreach fname {
    axi_dma_top.spef
    axi_dma_top.sdf
    axi_dma_top_pnr.v
    axi_dma_top_physical.v
    axi_dma_top.def
    axi_dma_top.gds
} {
    set path "$OUT/$fname"

    if {![file exists $path] || [file size $path] == 0} {
        error "Missing or empty output: $path"
    }

    puts "EXPORTED: $fname ([file size $path] bytes)"
}

puts "===================================="
puts "DMA RTL-TO-GDSII EXPORT COMPLETED"
puts "===================================="

exit

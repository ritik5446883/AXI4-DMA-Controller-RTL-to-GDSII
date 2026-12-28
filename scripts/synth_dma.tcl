
set ROOT [file normalize ../..]

set REPORT_DIR $ROOT/reports/synthesis

set NETLIST_DIR $ROOT/synthesis/netlist

file mkdir $REPORT_DIR
file mkdir $NETLIST_DIR

if {![info exists ::env(DMA_LIBERTY)]} {
    puts stderr "ERROR: DMA_LIBERTY not set"
    exit 1
}

set LIB_FILE $::env(DMA_LIBERTY)

if {![file exists $LIB_FILE]} {
    puts stderr "ERROR: Liberty file not found"
    exit 1
}

set_db library [list $LIB_FILE]

set_db init_hdl_search_path $ROOT/rtl

set_db syn_generic_effort medium
set_db syn_map_effort medium
set_db syn_opt_effort medium


read_hdl -sv [list \
    $ROOT/rtl/dma_burst_generator.sv \
    $ROOT/rtl/sync_fifo.sv \
    $ROOT/rtl/axi_lite_slave.sv \
    $ROOT/rtl/dma_registers.sv \
    $ROOT/rtl/axi_read_engine.sv \
    $ROOT/rtl/axi_write_engine.sv \
    $ROOT/rtl/dma_control.sv \
    $ROOT/rtl/dma_interrupt.sv \
    $ROOT/rtl/axi_dma_top.sv \
]

elaborate axi_dma_top

check_design -unresolved

read_sdc $ROOT/constraints/dma_100mhz.sdc

report_clocks > $REPORT_DIR/clocks.rpt


puts "STARTING GENERIC SYNTHESIS"

syn_generic


puts "STARTING TECHNOLOGY MAPPING"

syn_map


puts "STARTING SYNTHESIS OPTIMIZATION"

syn_opt


report_area > $REPORT_DIR/area.rpt

report_timing > $REPORT_DIR/timing.rpt

report_power > $REPORT_DIR/power.rpt

report_qor > $REPORT_DIR/qor.rpt


write_hdl > $NETLIST_DIR/axi_dma_top_mapped.v

write_sdc > $NETLIST_DIR/axi_dma_top_mapped.sdc


puts "===================================="
puts "DMA SYNTHESIS COMPLETED"
puts "===================================="

exit


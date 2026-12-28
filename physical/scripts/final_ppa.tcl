set ROOT [file normalize ../..]
set RPT "$ROOT/reports/final"

file mkdir $RPT

setMultiCpuUsage -localCpu 4

restoreDesign \
    "$ROOT/physical/db/dma_filled.enc.dat" \
    axi_dma_top

setDesignMode -process 28

setAnalysisMode \
    -analysisType onChipVariation \
    -cppr both

setDelayCalMode -siAware true

setExtractRCMode \
    -engine postRoute \
    -effortLevel medium

extractRC

puts "===================================="
puts "FINAL DMA IMPLEMENTATION REPORT"
puts "===================================="

puts "Total instances: [llength [dbGet top.insts.name]]"

puts "Die box: [dbGet top.fPlan.box]"

report_area -out_file "$RPT/area.rpt"

report_power \
    -view VIEW_TT \
    -outfile "$RPT/power.rpt"

timeDesign -postRoute \
    -outDir "$RPT/setup" \
    -prefix dma_final_setup

timeDesign -postRoute -hold \
    -outDir "$RPT/hold" \
    -prefix dma_final_hold

summaryReport -outdir "$RPT/design_summary"

puts "===================================="
puts "FINAL PPA REPORTING COMPLETED"
puts "===================================="

exit

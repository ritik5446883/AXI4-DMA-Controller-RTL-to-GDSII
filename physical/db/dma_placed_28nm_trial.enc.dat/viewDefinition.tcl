if {![namespace exists ::IMEX]} { namespace eval ::IMEX {} }
set ::IMEX::dataVar [file dirname [file normalize [info script]]]
set ::IMEX::libVar ${::IMEX::dataVar}/libs

create_library_set -name LIB_TT\
   -timing\
    [list ${::IMEX::libVar}/mmmc/tcbn28hpcplusbwp30p140tt0p9v25c_ccs.lib]
create_rc_corner -name RC_TYP\
   -preRoute_res 1\
   -postRoute_res 1\
   -preRoute_cap 1\
   -postRoute_cap 1\
   -postRoute_xcap 1\
   -preRoute_clkres 0\
   -preRoute_clkcap 0\
   -T 25\
   -qx_tech_file ${::IMEX::libVar}/mmmc/RC_TYP/qrcTechFile
create_delay_corner -name DC_TT\
   -library_set LIB_TT\
   -rc_corner RC_TYP
create_constraint_mode -name MODE_FUNC\
   -sdc_files\
    [list ${::IMEX::dataVar}/mmmc/modes/MODE_FUNC/MODE_FUNC.sdc]
create_analysis_view -name VIEW_TT -constraint_mode MODE_FUNC -delay_corner DC_TT -latency_file ${::IMEX::dataVar}/mmmc/views/VIEW_TT/latency.sdc
set_analysis_view -setup [list VIEW_TT] -hold [list VIEW_TT]

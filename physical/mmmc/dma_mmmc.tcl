
create_library_set \
    -name LIB_TT \
    -timing [list $::env(DMA_LIBERTY)]

create_rc_corner \
    -name RC_TYP \
    -qx_tech_file $::env(DMA_QRC_TECH) \
    -T 25

create_delay_corner \
    -name DC_TT \
    -library_set LIB_TT \
    -rc_corner RC_TYP

create_constraint_mode \
    -name MODE_FUNC \
    -sdc_files [list $::env(DMA_PNR_SDC)]

create_analysis_view \
    -name VIEW_TT \
    -constraint_mode MODE_FUNC \
    -delay_corner DC_TT

set_analysis_view \
    -setup [list VIEW_TT] \
    -hold [list VIEW_TT]


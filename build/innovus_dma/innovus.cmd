#######################################################
#                                                     
#  Innovus Command Logging File                     
#  Created on Mon Dec 28 21:23:24 2026                
#                                                     
#######################################################

#@(#)CDS: Innovus v21.19-s058_1 (64bit) 04/04/2024 09:59 (Linux 3.10.0-693.el7.x86_64)
#@(#)CDS: NanoRoute 21.19-s058_1 NR231113-0413/21_19-UB (database version 18.20.605) {superthreading v2.17}
#@(#)CDS: AAE 21.19-s004 (64bit) 04/04/2024 (Linux 3.10.0-693.el7.x86_64)
#@(#)CDS: CTE 21.19-s010_1 () Mar 27 2024 01:55:37 ( )
#@(#)CDS: SYNTECH 21.19-s002_1 () Sep  6 2023 22:17:00 ( )
#@(#)CDS: CPE v21.19-s026
#@(#)CDS: IQuantus/TQuantus 21.1.1-s966 (64bit) Wed Mar 8 10:22:20 PST 2023 (Linux 3.10.0-693.el7.x86_64)

set_global _enable_mmmc_by_default_flow      $CTE::mmmc_default
suppressMessage ENCEXT-2799
getVersion
set init_top_cell axi_dma_top
set init_verilog /data/BC/buser24/axi4_dma_controller/reports/synthesis/sweep_20261228_205647_3619443/1000MHz/netlist/axi_dma_top_mapped.v
set init_lef_file {{/App/MuseTSMC28/28HPCRF/APR Tech/Cadence/tn28clpr002e1_1_9_1a/PRTF_EDI_28nm_Cad_V19_1a/PR_tech/Cadence/LefHeader/HVH/tsmcn28_7lm4X2ZUTRDL.tlef} /App/MuseTSMC28/HPCIP28/28HPC+IP/STD_CELL/9T/TSMCHOME/digital/Back_End/lef/tcbn28hpcplusbwp30p140_110a/lef/tcbn28hpcplusbwp30p140.lef}
set init_mmmc_file /data/BC/buser24/axi4_dma_controller/physical/mmmc/dma_mmmc.tcl
set init_pwr_net VDD
set init_gnd_net VSS
init_design

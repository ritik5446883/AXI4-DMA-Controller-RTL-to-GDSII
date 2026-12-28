set ROOT [file normalize ../..]

restoreDesign \
    "$ROOT/physical/db/dma_filled.enc.dat" \
    axi_dma_top

fit

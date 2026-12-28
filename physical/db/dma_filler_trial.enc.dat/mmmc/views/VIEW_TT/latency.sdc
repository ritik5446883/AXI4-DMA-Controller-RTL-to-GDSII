set_clock_latency -source -early -max -rise  -0.0381746 [get_ports {clk}] -clock dma_clk 
set_clock_latency -source -early -max -fall  -0.0383285 [get_ports {clk}] -clock dma_clk 
set_clock_latency -source -late -max -rise  -0.0381746 [get_ports {clk}] -clock dma_clk 
set_clock_latency -source -late -max -fall  -0.0383285 [get_ports {clk}] -clock dma_clk 

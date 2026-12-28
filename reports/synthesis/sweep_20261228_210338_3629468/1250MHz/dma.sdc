
set_time_unit -nanoseconds 1.0

create_clock \
    -name dma_clk \
    -period 0.800000 \
    -waveform {0.000 0.400000} \
    [get_ports clk]

set_clock_uncertainty \
    0.100 [get_clocks dma_clk]

set data_inputs [remove_from_collection \
    [all_inputs] \
    [get_ports {clk rst_n}]]

set_input_delay \
    -clock [get_clocks dma_clk] \
    -max 0.160000 \
    $data_inputs

set_input_delay \
    -clock [get_clocks dma_clk] \
    -min 0.000 \
    $data_inputs

set_output_delay \
    -clock [get_clocks dma_clk] \
    -max 0.160000 \
    [all_outputs]

set_output_delay \
    -clock [get_clocks dma_clk] \
    -min 0.000 \
    [all_outputs]

set_false_path -from [get_ports rst_n]


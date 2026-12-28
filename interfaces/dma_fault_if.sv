`timescale 1ns/1ps

interface dma_fault_if;

    bit rd_error_enable = 0;
    bit wr_error_enable = 0;

    logic [31:0] rd_error_addr = 0;
    logic [31:0] wr_error_addr = 0;

endinterface

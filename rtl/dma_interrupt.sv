`timescale 1ns/1ps

module dma_interrupt (

    input logic rst_n,

    // Sticky status flags
    input logic done_sticky,
    input logic error_sticky,

    // Interrupt mask
    input logic [1:0] irq_enable,

    // Masked interrupt sources
    output logic [1:0] irq_pending,

    // Combined processor interrupt
    output logic irq

);

    assign irq_pending = rst_n ?
        ({error_sticky, done_sticky} & irq_enable) :
        2'b00;

    assign irq = |irq_pending;

endmodule

`timescale 1ns/1ps

interface dma_system_if(

    input logic clk,
    input logic rst_n

);

    logic irq;

    // AXI read address
    logic [31:0] araddr;
    logic [7:0]  arlen;
    logic arvalid;
    logic arready;

    // AXI read data
    logic [31:0] rdata;
    logic [3:0]  rid;
    logic [1:0]  rresp;

    logic rvalid;
    logic rready;
    logic rlast;

    // AXI write address
    logic [31:0] awaddr;
    logic [7:0]  awlen;
    logic awvalid;
    logic awready;

    // AXI write data
    logic [31:0] wdata;
    logic [3:0]  wstrb;

    logic wvalid;
    logic wready;
    logic wlast;

    // AXI write response
    logic [3:0] bid;
    logic [1:0] bresp;

    logic bvalid;
    logic bready;


    // Testbench memory access bridge

    bit access_en = 0;
    bit access_write = 0;

    logic [31:0] access_addr;
    logic [31:0] access_wdata;
    logic [31:0] access_rdata;


    task automatic write_word(

        input logic [31:0] addr,
        input logic [31:0] data

    );

        @(negedge clk);

        access_addr = addr;
        access_wdata = data;

        access_write = 1;
        access_en = 1;

        @(negedge clk);

        access_en = 0;

    endtask


    task automatic read_word(

        input logic [31:0] addr,
        output logic [31:0] data

    );

        @(negedge clk);

        access_addr = addr;

        access_write = 0;
        access_en = 1;

        @(negedge clk);

        data = access_rdata;

        access_en = 0;

    endtask

endinterface

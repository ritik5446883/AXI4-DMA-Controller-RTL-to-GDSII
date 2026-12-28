`timescale 1ns/1ps

module tb_dma_uvm;

    import uvm_pkg::*;
    import dma_uvm_pkg::*;

    logic clk = 0;
    logic rst_n = 0;

    logic irq;

    always #5 clk = ~clk;

    initial begin

        repeat (4)
            @(negedge clk);

        rst_n = 1;

    end

    axi_lite_if axil(clk, rst_n);

    axi_dma_top dut (

        .clk(clk),
        .rst_n(rst_n),
        .irq(irq),

        .s_axi_awaddr(axil.awaddr),
        .s_axi_awprot(axil.awprot),
        .s_axi_awvalid(axil.awvalid),
        .s_axi_awready(axil.awready),

        .s_axi_wdata(axil.wdata),
        .s_axi_wstrb(axil.wstrb),
        .s_axi_wvalid(axil.wvalid),
        .s_axi_wready(axil.wready),

        .s_axi_bresp(axil.bresp),
        .s_axi_bvalid(axil.bvalid),
        .s_axi_bready(axil.bready),

        .s_axi_araddr(axil.araddr),
        .s_axi_arprot(axil.arprot),
        .s_axi_arvalid(axil.arvalid),
        .s_axi_arready(axil.arready),

        .s_axi_rdata(axil.rdata),
        .s_axi_rresp(axil.rresp),
        .s_axi_rvalid(axil.rvalid),
        .s_axi_rready(axil.rready),

        .m_axi_arready(1'b0),
        .m_axi_rid(4'd0),
        .m_axi_rdata(32'd0),
        .m_axi_rresp(2'd0),
        .m_axi_rlast(1'b0),
        .m_axi_rvalid(1'b0),

        .m_axi_awready(1'b0),
        .m_axi_wready(1'b0),
        .m_axi_bid(4'd0),
        .m_axi_bresp(2'd0),
        .m_axi_bvalid(1'b0)

    );


    initial begin

        uvm_config_db#(virtual axi_lite_if)::set(

            null,
            "uvm_test_top.*",
            "vif",
            axil

        );

        run_test();

    end


    initial begin

        #100000;

        $fatal(1, "UVM testbench timeout");

    end

endmodule

`timescale 1ns/1ps

module axi_lite_slave (

    input logic clk,
    input logic rst_n,

    // AXI Write Address Channel
    input  logic [31:0] s_axi_awaddr,
    input  logic [2:0]  s_axi_awprot,
    input  logic        s_axi_awvalid,
    output logic        s_axi_awready,

    // AXI Write Data Channel
    input  logic [31:0] s_axi_wdata,
    input  logic [3:0]  s_axi_wstrb,
    input  logic        s_axi_wvalid,
    output logic        s_axi_wready,

    // AXI Write Response Channel
    output logic [1:0]  s_axi_bresp,
    output logic        s_axi_bvalid,
    input  logic        s_axi_bready,

    // AXI Read Address Channel
    input  logic [31:0] s_axi_araddr,
    input  logic [2:0]  s_axi_arprot,
    input  logic        s_axi_arvalid,
    output logic        s_axi_arready,

    // AXI Read Data Channel
    output logic [31:0] s_axi_rdata,
    output logic [1:0]  s_axi_rresp,
    output logic        s_axi_rvalid,
    input  logic        s_axi_rready,

    // Internal register write interface
    output logic        reg_wr_en,
    output logic [31:0] reg_wr_addr,
    output logic [31:0] reg_wr_data,
    output logic [3:0]  reg_wr_strb,
    input  logic [1:0]  reg_wr_resp,

    // Internal register read interface
    output logic        reg_rd_en,
    output logic [31:0] reg_rd_addr,
    input  logic [31:0] reg_rd_data,
    input  logic [1:0]  reg_rd_resp

);

    // Independent write channel buffers
    logic aw_pending;
    logic w_pending;

    logic [31:0] awaddr_buf;
    logic [31:0] wdata_buf;
    logic [3:0]  wstrb_buf;

    // Write channel flow control
    assign s_axi_awready =
        rst_n && !aw_pending && !s_axi_bvalid;

    assign s_axi_wready =
        rst_n && !w_pending && !s_axi_bvalid;

    // Commit only when both buffers contain data
    assign reg_wr_en =
        rst_n && aw_pending &&
        w_pending && !s_axi_bvalid;

    assign reg_wr_addr = awaddr_buf;
    assign reg_wr_data = wdata_buf;
    assign reg_wr_strb = wstrb_buf;

    // Write transaction handling
    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            aw_pending   <= 1'b0;
            w_pending    <= 1'b0;

            awaddr_buf   <= 32'd0;
            wdata_buf    <= 32'd0;
            wstrb_buf    <= 4'd0;

            s_axi_bvalid <= 1'b0;
            s_axi_bresp  <= 2'b00;

        end
        else begin

            // Capture write address
            if (s_axi_awvalid && s_axi_awready) begin

                awaddr_buf <= s_axi_awaddr;
                aw_pending <= 1'b1;

            end

            // Capture write data and strobes
            if (s_axi_wvalid && s_axi_wready) begin

                wdata_buf <= s_axi_wdata;
                wstrb_buf <= s_axi_wstrb;
                w_pending <= 1'b1;

            end

            // Process register write
            if (reg_wr_en) begin

                aw_pending   <= 1'b0;
                w_pending    <= 1'b0;

                s_axi_bvalid <= 1'b1;
                s_axi_bresp  <= reg_wr_resp;

            end
            else if (s_axi_bvalid && s_axi_bready) begin

                s_axi_bvalid <= 1'b0;

            end

        end

    end

    // Read channel flow control
    assign s_axi_arready = rst_n && !s_axi_rvalid;

    assign reg_rd_en =
        s_axi_arvalid && s_axi_arready;

    assign reg_rd_addr = s_axi_araddr;

    // Read transaction handling
    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            s_axi_rdata  <= 32'd0;
            s_axi_rresp  <= 2'b00;
            s_axi_rvalid <= 1'b0;

        end
        else begin

            // Capture register read result
            if (reg_rd_en) begin

                s_axi_rdata  <= reg_rd_data;
                s_axi_rresp  <= reg_rd_resp;
                s_axi_rvalid <= 1'b1;

            end
            else if (s_axi_rvalid && s_axi_rready) begin

                s_axi_rvalid <= 1'b0;

            end

        end

    end

endmodule

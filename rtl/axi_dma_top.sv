`timescale 1ns/1ps

module axi_dma_top (

    input logic clk,
    input logic rst_n,

    //================================================
    // AXI4-LITE SLAVE INTERFACE
    //================================================

    // Write address
    input  logic [31:0] s_axi_awaddr,
    input  logic [2:0]  s_axi_awprot,
    input  logic        s_axi_awvalid,
    output logic        s_axi_awready,

    // Write data
    input  logic [31:0] s_axi_wdata,
    input  logic [3:0]  s_axi_wstrb,
    input  logic        s_axi_wvalid,
    output logic        s_axi_wready,

    // Write response
    output logic [1:0]  s_axi_bresp,
    output logic        s_axi_bvalid,
    input  logic        s_axi_bready,

    // Read address
    input  logic [31:0] s_axi_araddr,
    input  logic [2:0]  s_axi_arprot,
    input  logic        s_axi_arvalid,
    output logic        s_axi_arready,

    // Read data
    output logic [31:0] s_axi_rdata,
    output logic [1:0]  s_axi_rresp,
    output logic        s_axi_rvalid,
    input  logic        s_axi_rready,

    //================================================
    // AXI4 MASTER INTERFACE
    //================================================

    // Read address
    output logic [3:0]  m_axi_arid,
    output logic [31:0] m_axi_araddr,
    output logic [7:0]  m_axi_arlen,
    output logic [2:0]  m_axi_arsize,
    output logic [1:0]  m_axi_arburst,
    output logic        m_axi_arlock,
    output logic [3:0]  m_axi_arcache,
    output logic [2:0]  m_axi_arprot,
    output logic [3:0]  m_axi_arqos,
    output logic [3:0]  m_axi_arregion,
    output logic        m_axi_arvalid,
    input  logic        m_axi_arready,

    // Read data
    input  logic [3:0]  m_axi_rid,
    input  logic [31:0] m_axi_rdata,
    input  logic [1:0]  m_axi_rresp,
    input  logic        m_axi_rlast,
    input  logic        m_axi_rvalid,
    output logic        m_axi_rready,

    // Write address
    output logic [3:0]  m_axi_awid,
    output logic [31:0] m_axi_awaddr,
    output logic [7:0]  m_axi_awlen,
    output logic [2:0]  m_axi_awsize,
    output logic [1:0]  m_axi_awburst,
    output logic        m_axi_awlock,
    output logic [3:0]  m_axi_awcache,
    output logic [2:0]  m_axi_awprot,
    output logic [3:0]  m_axi_awqos,
    output logic [3:0]  m_axi_awregion,
    output logic        m_axi_awvalid,
    input  logic        m_axi_awready,

    // Write data
    output logic [31:0] m_axi_wdata,
    output logic [3:0]  m_axi_wstrb,
    output logic        m_axi_wlast,
    output logic        m_axi_wvalid,
    input  logic        m_axi_wready,

    // Write response
    input  logic [3:0]  m_axi_bid,
    input  logic [1:0]  m_axi_bresp,
    input  logic        m_axi_bvalid,
    output logic        m_axi_bready,

    // Processor interrupt
    output logic irq

);

    //================================================
    // INTERNAL REGISTER INTERFACE
    //================================================

    logic reg_wr_en;
    logic [31:0] reg_wr_addr;
    logic [31:0] reg_wr_data;
    logic [3:0]  reg_wr_strb;
    logic [1:0]  reg_wr_resp;

    logic reg_rd_en;
    logic [31:0] reg_rd_addr;
    logic [31:0] reg_rd_data;
    logic [1:0]  reg_rd_resp;

    //================================================
    // CONFIGURATION AND STATUS
    //================================================

    logic [31:0] cfg_src_addr;
    logic [31:0] cfg_dst_addr;
    logic [31:0] cfg_length;
    logic [4:0]  cfg_max_burst_beats;

    logic start_pulse;

    logic dma_busy;
    logic dma_done;
    logic dma_error;
    logic [3:0]  dma_error_code;
    logic [31:0] dma_bytes_done;

    logic [1:0] irq_enable;
    logic [1:0] irq_pending;

    logic done_sticky;
    logic error_sticky;

    //================================================
    // READ ENGINE COMMAND AND STATUS
    //================================================

    logic rd_cmd_valid;
    logic rd_cmd_ready;
    logic [31:0] rd_cmd_addr;
    logic [4:0]  rd_cmd_beats;

    logic rd_busy;
    logic rd_done;
    logic rd_error;
    logic [3:0] rd_error_code;

    //================================================
    // WRITE ENGINE COMMAND AND STATUS
    //================================================

    logic wr_cmd_valid;
    logic wr_cmd_ready;
    logic [31:0] wr_cmd_addr;
    logic [4:0]  wr_cmd_beats;

    logic wr_busy;
    logic wr_done;
    logic wr_error;
    logic [3:0] wr_error_code;

    //================================================
    // FIFO INTERFACE
    //================================================

    logic [31:0] fifo_in_data;
    logic fifo_in_valid;
    logic fifo_in_ready;

    logic [31:0] fifo_out_data;
    logic fifo_out_valid;
    logic fifo_out_ready;

    logic fifo_full;
    logic fifo_empty;
    logic [4:0] fifo_occupancy;

    logic fifo_discard;

    logic wr_fifo_valid;
    logic wr_fifo_ready;

    // Normal operation: FIFO feeds write engine.
    // Error recovery: discard buffered data.
    assign wr_fifo_valid =
        fifo_out_valid && !fifo_discard;

    assign fifo_out_ready =
        fifo_discard ? 1'b1 : wr_fifo_ready;

    //================================================
    // MODULE INSTANTIATIONS
    //================================================

    axi_lite_slave u_axil (.*);

    dma_registers u_registers (.*);

    dma_control u_control (.*);

    axi_read_engine u_read (

        .cmd_valid (rd_cmd_valid),
        .cmd_ready (rd_cmd_ready),
        .cmd_addr  (rd_cmd_addr),
        .cmd_beats (rd_cmd_beats),

        .*

    );

    sync_fifo #(

        .DATA_WIDTH(32),
        .DEPTH(16)

    ) u_fifo (

        .clk       (clk),
        .rst_n     (rst_n),

        .in_data   (fifo_in_data),
        .in_valid  (fifo_in_valid),
        .in_ready  (fifo_in_ready),

        .out_data  (fifo_out_data),
        .out_valid (fifo_out_valid),
        .out_ready (fifo_out_ready),

        .full      (fifo_full),
        .empty     (fifo_empty),
        .occupancy (fifo_occupancy)

    );

    axi_write_engine u_write (

        .cmd_valid      (wr_cmd_valid),
        .cmd_ready      (wr_cmd_ready),
        .cmd_addr       (wr_cmd_addr),
        .cmd_beats      (wr_cmd_beats),

        .fifo_out_valid (wr_fifo_valid),
        .fifo_out_ready (wr_fifo_ready),

        .*

    );

    dma_interrupt u_interrupt (.*);

endmodule

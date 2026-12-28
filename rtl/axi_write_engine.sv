`timescale 1ns/1ps

module axi_write_engine (

    input logic clk,
    input logic rst_n,

    // Command interface
    input  logic        cmd_valid,
    output logic        cmd_ready,
    input  logic [31:0] cmd_addr,
    input  logic [4:0]  cmd_beats,

    // Status interface
    output logic       wr_busy,
    output logic       wr_done,
    output logic       wr_error,
    output logic [3:0] wr_error_code,

    // AXI4 Write Address Channel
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

    // AXI4 Write Data Channel
    output logic [31:0] m_axi_wdata,
    output logic [3:0]  m_axi_wstrb,
    output logic        m_axi_wlast,
    output logic        m_axi_wvalid,
    input  logic        m_axi_wready,

    // AXI4 Write Response Channel
    input  logic [3:0]  m_axi_bid,
    input  logic [1:0]  m_axi_bresp,
    input  logic        m_axi_bvalid,
    output logic        m_axi_bready,

    // FIFO output interface
    input  logic [31:0] fifo_out_data,
    input  logic        fifo_out_valid,
    output logic        fifo_out_ready

);

    typedef enum logic [1:0] {

        IDLE,
        TRANSFER,
        WAIT_B

    } state_t;

    state_t state;

    localparam logic [3:0] ERR_NONE  = 4'd0;
    localparam logic [3:0] ERR_CMD   = 4'd1;
    localparam logic [3:0] ERR_BRESP = 4'd2;
    localparam logic [3:0] ERR_BID   = 4'd3;

    logic aw_pending;
    logic [4:0] beats_remaining;

    logic aw_fire;
    logic w_fire;

    logic invalid_cmd;
    logic [12:0] end_offset;

    // Command validation
    assign end_offset =
        {1'b0, cmd_addr[11:0]} +
        {6'd0, cmd_beats, 2'b00};

    assign invalid_cmd =
        (cmd_addr[1:0] != 2'b00) ||
        (cmd_beats == 5'd0) ||
        (cmd_beats > 5'd16) ||
        (end_offset > 13'd4096);

    // Command and status interface
    assign cmd_ready = rst_n && (state == IDLE);
    assign wr_busy   = (state != IDLE);

    // Constant AXI attributes
    assign m_axi_awid     = 4'd0;
    assign m_axi_awsize   = 3'b010;
    assign m_axi_awburst  = 2'b01;
    assign m_axi_awlock   = 1'b0;
    assign m_axi_awcache  = 4'b0000;
    assign m_axi_awprot   = 3'b000;
    assign m_axi_awqos    = 4'd0;
    assign m_axi_awregion = 4'd0;

    // Independent write address channel
    assign m_axi_awvalid =
        rst_n &&
        (state == TRANSFER) &&
        aw_pending;

    assign aw_fire =
        m_axi_awvalid && m_axi_awready;

    // Independent write data channel
    assign m_axi_wdata = fifo_out_data;
    assign m_axi_wstrb = 4'b1111;

    assign m_axi_wvalid =
        rst_n &&
        (state == TRANSFER) &&
        (beats_remaining != 5'd0) &&
        fifo_out_valid;

    assign m_axi_wlast =
        rst_n &&
        (state == TRANSFER) &&
        (beats_remaining == 5'd1);

    // FIFO pop occurs only on AXI W handshake
    assign fifo_out_ready =
        rst_n &&
        (state == TRANSFER) &&
        (beats_remaining != 5'd0) &&
        m_axi_wready;

    assign w_fire =
        m_axi_wvalid && m_axi_wready;

    // Accept the response after AW and W complete
    assign m_axi_bready =
        rst_n && (state == WAIT_B);

    // Write engine FSM
    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            state           <= IDLE;

            aw_pending      <= 1'b0;
            beats_remaining <= 5'd0;

            m_axi_awaddr    <= 32'd0;
            m_axi_awlen     <= 8'd0;

            wr_done         <= 1'b0;
            wr_error        <= 1'b0;
            wr_error_code   <= ERR_NONE;

        end
        else begin

            // Result signals are one-cycle pulses
            wr_done       <= 1'b0;
            wr_error      <= 1'b0;
            wr_error_code <= ERR_NONE;

            case (state)

                IDLE: begin

                    if (cmd_valid && cmd_ready) begin

                        if (invalid_cmd) begin

                            wr_done       <= 1'b1;
                            wr_error      <= 1'b1;
                            wr_error_code <= ERR_CMD;

                        end
                        else begin

                            m_axi_awaddr <= cmd_addr;

                            m_axi_awlen <=
                                {3'd0, cmd_beats} - 8'd1;

                            beats_remaining <= cmd_beats;
                            aw_pending <= 1'b1;

                            state <= TRANSFER;

                        end

                    end

                end

                TRANSFER: begin

                    // Address handshake
                    if (aw_fire)
                        aw_pending <= 1'b0;

                    // Data handshake
                    if (w_fire)
                        beats_remaining <=
                            beats_remaining - 5'd1;

                    // Both AW and all W beats complete
                    if ((!aw_pending || aw_fire) &&
                        ((beats_remaining == 5'd0) ||
                         (w_fire &&
                          beats_remaining == 5'd1)))

                        state <= WAIT_B;

                end

                WAIT_B: begin

                    if (m_axi_bvalid &&
                        m_axi_bready) begin

                        wr_done <= 1'b1;

                        if (m_axi_bid != 4'd0) begin

                            wr_error      <= 1'b1;
                            wr_error_code <= ERR_BID;

                        end
                        else if (m_axi_bresp != 2'b00) begin

                            wr_error      <= 1'b1;
                            wr_error_code <= ERR_BRESP;

                        end

                        state <= IDLE;

                    end

                end

                default: begin

                    state <= IDLE;

                end

            endcase

        end

    end

endmodule

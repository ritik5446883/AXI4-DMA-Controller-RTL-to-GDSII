`timescale 1ns/1ps

module axi_read_engine (

    input logic clk,
    input logic rst_n,

    // Command interface from DMA controller
    input  logic        cmd_valid,
    output logic        cmd_ready,
    input  logic [31:0] cmd_addr,
    input  logic [4:0]  cmd_beats,

    // Status interface
    output logic       rd_busy,
    output logic       rd_done,
    output logic       rd_error,
    output logic [3:0] rd_error_code,

    // AXI4 Read Address Channel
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

    // AXI4 Read Data Channel
    input  logic [3:0]  m_axi_rid,
    input  logic [31:0] m_axi_rdata,
    input  logic [1:0]  m_axi_rresp,
    input  logic        m_axi_rlast,
    input  logic        m_axi_rvalid,
    output logic        m_axi_rready,

    // FIFO input interface
    output logic [31:0] fifo_in_data,
    output logic        fifo_in_valid,
    input  logic        fifo_in_ready

);

    typedef enum logic [1:0] {

        IDLE,
        SEND_AR,
        READ_DATA,
        DRAIN

    } state_t;

    state_t state;

    localparam logic [3:0] ERR_NONE  = 4'd0;
    localparam logic [3:0] ERR_CMD   = 4'd1;
    localparam logic [3:0] ERR_RRESP = 4'd2;
    localparam logic [3:0] ERR_RID   = 4'd3;
    localparam logic [3:0] ERR_RLAST = 4'd4;

    logic [4:0] beats_remaining;

    logic [3:0] error_latched;
    logic [3:0] beat_error;
    logic [3:0] effective_error;

    logic expected_last;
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

    // Command/status interface
    assign cmd_ready = rst_n && (state == IDLE);
    assign rd_busy   = (state != IDLE);

    // Constant AXI attributes
    assign m_axi_arid     = 4'd0;
    assign m_axi_arsize   = 3'b010;
    assign m_axi_arburst  = 2'b01;
    assign m_axi_arlock   = 1'b0;
    assign m_axi_arcache  = 4'b0000;
    assign m_axi_arprot   = 3'b000;
    assign m_axi_arqos    = 4'd0;
    assign m_axi_arregion = 4'd0;

    assign m_axi_arvalid =
        rst_n && (state == SEND_AR);

    // FIFO data path
    assign fifo_in_data = m_axi_rdata;

    assign fifo_in_valid =
        rst_n &&
        (state == READ_DATA) &&
        m_axi_rvalid;

    // Apply FIFO backpressure to AXI R channel
    // Extra data during error draining is discarded
    assign m_axi_rready =
        rst_n &&
        (((state == READ_DATA) && fifo_in_ready) ||
          (state == DRAIN));

    assign expected_last = (beats_remaining == 5'd1);

    // Check current read beat
    always_comb begin

        beat_error = ERR_NONE;

        if (m_axi_rid != 4'd0)
            beat_error = ERR_RID;

        else if (m_axi_rlast != expected_last)
            beat_error = ERR_RLAST;

        else if (m_axi_rresp != 2'b00)
            beat_error = ERR_RRESP;

    end

    // Preserve first observed error
    assign effective_error =
        (error_latched != ERR_NONE)
        ? error_latched : beat_error;

    // Read engine state machine
    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            state           <= IDLE;

            m_axi_araddr    <= 32'd0;
            m_axi_arlen     <= 8'd0;

            beats_remaining <= 5'd0;
            error_latched   <= ERR_NONE;

            rd_done         <= 1'b0;
            rd_error        <= 1'b0;
            rd_error_code   <= ERR_NONE;

        end
        else begin

            // Completion and error are result pulses
            rd_done       <= 1'b0;
            rd_error      <= 1'b0;
            rd_error_code <= ERR_NONE;

            case (state)

                IDLE: begin

                    if (cmd_valid && cmd_ready) begin

                        error_latched <= ERR_NONE;

                        if (invalid_cmd) begin

                            rd_done       <= 1'b1;
                            rd_error      <= 1'b1;
                            rd_error_code <= ERR_CMD;

                        end
                        else begin

                            m_axi_araddr <= cmd_addr;

                            m_axi_arlen <=
                                {3'd0, cmd_beats} - 8'd1;

                            beats_remaining <= cmd_beats;

                            state <= SEND_AR;

                        end

                    end

                end

                SEND_AR: begin

                    if (m_axi_arvalid &&
                        m_axi_arready) begin

                        state <= READ_DATA;

                    end

                end

                READ_DATA: begin

                    if (m_axi_rvalid &&
                        m_axi_rready) begin

                        error_latched <= effective_error;

                        if (beats_remaining != 5'd0)
                            beats_remaining <=
                                beats_remaining - 5'd1;

                        // End of AXI transaction
                        if (m_axi_rlast) begin

                            rd_done <= 1'b1;

                            rd_error <=
                                (effective_error != ERR_NONE);

                            rd_error_code <= effective_error;

                            state <= IDLE;

                        end
                        // Expected last beat without RLAST
                        else if (expected_last) begin

                            state <= DRAIN;

                        end

                    end

                end

                DRAIN: begin

                    // Discard excess beats until RLAST
                    if (m_axi_rvalid &&
                        m_axi_rready &&
                        m_axi_rlast) begin

                        rd_done       <= 1'b1;
                        rd_error      <= 1'b1;
                        rd_error_code <= error_latched;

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

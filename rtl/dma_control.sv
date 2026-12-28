`timescale 1ns/1ps

module dma_control (

    input logic clk,
    input logic rst_n,

    // Configuration register interface
    input logic        start_pulse,
    input logic [31:0] cfg_src_addr,
    input logic [31:0] cfg_dst_addr,
    input logic [31:0] cfg_length,
    input logic [4:0]  cfg_max_burst_beats,

    // Status feedback to register bank
    output logic        dma_busy,
    output logic        dma_done,
    output logic        dma_error,
    output logic [3:0]  dma_error_code,
    output logic [31:0] dma_bytes_done,

    // Read engine command interface
    output logic        rd_cmd_valid,
    input  logic        rd_cmd_ready,
    output logic [31:0] rd_cmd_addr,
    output logic [4:0]  rd_cmd_beats,

    // Read engine status
    input logic       rd_done,
    input logic       rd_error,
    input logic [3:0] rd_error_code,

    // Write engine command interface
    output logic        wr_cmd_valid,
    input  logic        wr_cmd_ready,
    output logic [31:0] wr_cmd_addr,
    output logic [4:0]  wr_cmd_beats,

    // Write engine status
    input logic       wr_done,
    input logic       wr_error,
    input logic [3:0] wr_error_code,

    // FIFO status and error recovery
    input  logic [4:0] fifo_occupancy,
    output logic       fifo_discard

);

    typedef enum logic [3:0] {

        IDLE,
        VALIDATE,
        PLAN_BURST,
        ISSUE_READ,
        WAIT_READ,
        ISSUE_WRITE,
        WAIT_WRITE,
        DRAIN_FIFO,
        REPORT_DONE,
        REPORT_ERROR

    } state_t;

    state_t state;

    localparam logic [3:0] ERR_NONE    = 4'h0;
    localparam logic [3:0] ERR_CONFIG  = 4'h1;
    localparam logic [3:0] ERR_RANGE   = 4'h2;
    localparam logic [3:0] ERR_OVERLAP = 4'h3;

    localparam logic [3:0] ERR_RD_CMD  = 4'h4;
    localparam logic [3:0] ERR_RRESP   = 4'h5;
    localparam logic [3:0] ERR_RID     = 4'h6;
    localparam logic [3:0] ERR_RLAST   = 4'h7;

    localparam logic [3:0] ERR_WR_CMD  = 4'h8;
    localparam logic [3:0] ERR_BRESP   = 4'h9;
    localparam logic [3:0] ERR_BID     = 4'hA;

    localparam logic [3:0] ERR_FIFO    = 4'hB;

    // Active transfer configuration
    logic [31:0] src_current;
    logic [31:0] dst_current;
    logic [31:0] remaining_bytes;
    logic [4:0]  max_burst_beats;

    // Burst generator outputs
    logic [4:0] burst_beats;
    logic [7:0] axi_len;
    logic [6:0] burst_bytes;

    logic burst_valid;
    logic config_error;

    // Captured current burst information
    logic [4:0] planned_beats;
    logic [6:0] planned_bytes;

    logic [31:0] planned_bytes_32;

    // Full address range validation
    logic [32:0] src_end;
    logic [32:0] dst_end;

    logic invalid_config;
    logic address_overflow;
    logic regions_overlap;

    assign src_end =
        {1'b0, src_current} +
        {1'b0, remaining_bytes};

    assign dst_end =
        {1'b0, dst_current} +
        {1'b0, remaining_bytes};

    assign invalid_config =
        (src_current[1:0] != 2'b00) ||
        (dst_current[1:0] != 2'b00) ||
        (remaining_bytes[1:0] != 2'b00) ||
        (remaining_bytes == 32'd0) ||
        (max_burst_beats == 5'd0) ||
        (max_burst_beats > 5'd16);

    // An exclusive end address of 2^32 is legal.
    assign address_overflow =
        (src_end > 33'h1_0000_0000) ||
        (dst_end > 33'h1_0000_0000);

    // Half-open intervals: [start, end)
    assign regions_overlap =
        ({1'b0, src_current} < dst_end) &&
        ({1'b0, dst_current} < src_end);

    // Existing burst generator
    dma_burst_generator u_burst_generator (

        .src_addr        (src_current),
        .dst_addr        (dst_current),
        .remaining_bytes (remaining_bytes),
        .max_burst_beats (max_burst_beats),

        .burst_beats     (burst_beats),
        .axi_len         (axi_len),
        .burst_bytes     (burst_bytes),
        .burst_valid     (burst_valid),
        .config_error    (config_error)

    );

    assign planned_bytes_32 =
        {25'd0, planned_bytes};

    // Status output decoding
    assign dma_busy =
        rst_n && (state != IDLE);

    assign dma_done =
        rst_n && (state == REPORT_DONE);

    assign dma_error =
        rst_n && (state == REPORT_ERROR);

    // Read engine command
    assign rd_cmd_valid =
        rst_n && (state == ISSUE_READ);

    assign rd_cmd_addr  = src_current;
    assign rd_cmd_beats = planned_beats;

    // Write engine command
    assign wr_cmd_valid =
        rst_n && (state == ISSUE_WRITE);

    assign wr_cmd_addr  = dst_current;
    assign wr_cmd_beats = planned_beats;

    // FIFO error cleanup
    assign fifo_discard =
        rst_n && (state == DRAIN_FIFO);

    // Main DMA control FSM
    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            state             <= IDLE;

            src_current       <= 32'd0;
            dst_current       <= 32'd0;
            remaining_bytes   <= 32'd0;

            max_burst_beats   <= 5'd16;

            planned_beats     <= 5'd0;
            planned_bytes     <= 7'd0;

            dma_bytes_done    <= 32'd0;
            dma_error_code    <= ERR_NONE;

        end
        else begin

            case (state)

                IDLE: begin

                    if (start_pulse) begin

                        // Capture software configuration
                        src_current <= cfg_src_addr;
                        dst_current <= cfg_dst_addr;

                        remaining_bytes <= cfg_length;

                        max_burst_beats <=
                            cfg_max_burst_beats;

                        dma_bytes_done <= 32'd0;
                        dma_error_code <= ERR_NONE;

                        state <= VALIDATE;

                    end

                end

                VALIDATE: begin

                    if (invalid_config) begin

                        dma_error_code <= ERR_CONFIG;
                        state <= DRAIN_FIFO;

                    end
                    else if (address_overflow) begin

                        dma_error_code <= ERR_RANGE;
                        state <= DRAIN_FIFO;

                    end
                    else if (regions_overlap) begin

                        dma_error_code <= ERR_OVERLAP;
                        state <= DRAIN_FIFO;

                    end
                    else begin

                        state <= PLAN_BURST;

                    end

                end

                PLAN_BURST: begin

                    // FIFO must be empty before new read
                    if (fifo_occupancy != 5'd0) begin

                        dma_error_code <= ERR_FIFO;
                        state <= DRAIN_FIFO;

                    end
                    else if (!burst_valid ||
                             config_error) begin

                        dma_error_code <= ERR_CONFIG;
                        state <= DRAIN_FIFO;

                    end
                    else begin

                        planned_beats <= burst_beats;
                        planned_bytes <= burst_bytes;

                        state <= ISSUE_READ;

                    end

                end

                ISSUE_READ: begin

                    if (rd_cmd_valid &&
                        rd_cmd_ready)

                        state <= WAIT_READ;

                end

                WAIT_READ: begin

                    if (rd_done) begin

                        if (rd_error) begin

                            case (rd_error_code)

                                4'd1:
                                    dma_error_code <= ERR_RD_CMD;

                                4'd2:
                                    dma_error_code <= ERR_RRESP;

                                4'd3:
                                    dma_error_code <= ERR_RID;

                                4'd4:
                                    dma_error_code <= ERR_RLAST;

                                default:
                                    dma_error_code <= ERR_RD_CMD;

                            endcase

                            state <= DRAIN_FIFO;

                        end
                        else if (fifo_occupancy !=
                                 planned_beats) begin

                            dma_error_code <= ERR_FIFO;
                            state <= DRAIN_FIFO;

                        end
                        else begin

                            // Only write a successful read
                            state <= ISSUE_WRITE;

                        end

                    end

                end

                ISSUE_WRITE: begin

                    if (wr_cmd_valid &&
                        wr_cmd_ready)

                        state <= WAIT_WRITE;

                end

                WAIT_WRITE: begin

                    if (wr_done) begin

                        if (wr_error) begin

                            case (wr_error_code)

                                4'd1:
                                    dma_error_code <= ERR_WR_CMD;

                                4'd2:
                                    dma_error_code <= ERR_BRESP;

                                4'd3:
                                    dma_error_code <= ERR_BID;

                                default:
                                    dma_error_code <= ERR_WR_CMD;

                            endcase

                            state <= DRAIN_FIFO;

                        end
                        else if (fifo_occupancy != 5'd0) begin

                            dma_error_code <= ERR_FIFO;
                            state <= DRAIN_FIFO;

                        end
                        else begin

                            // Only successful write bursts
                            // contribute to committed bytes
                            dma_bytes_done <=
                                dma_bytes_done +
                                planned_bytes_32;

                            remaining_bytes <=
                                remaining_bytes -
                                planned_bytes_32;

                            if (remaining_bytes ==
                                planned_bytes_32) begin

                                state <= REPORT_DONE;

                            end
                            else begin

                                // Advance to the next burst
                                src_current <=
                                    src_current +
                                    planned_bytes_32;

                                dst_current <=
                                    dst_current +
                                    planned_bytes_32;

                                state <= PLAN_BURST;

                            end

                        end

                    end

                end

                DRAIN_FIFO: begin

                    // Top-level logic will discard data
                    // until the FIFO becomes empty
                    if (fifo_occupancy == 5'd0)

                        state <= REPORT_ERROR;

                end

                REPORT_DONE: begin

                    state <= IDLE;

                end

                REPORT_ERROR: begin

                    state <= IDLE;

                end

                default: begin

                    state <= IDLE;

                end

            endcase

        end

    end

endmodule

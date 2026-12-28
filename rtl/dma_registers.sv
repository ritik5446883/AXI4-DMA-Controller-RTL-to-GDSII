`timescale 1ns/1ps

module dma_registers (

    input logic clk,
    input logic rst_n,

    // Internal write interface
    input  logic        reg_wr_en,
    input  logic [31:0] reg_wr_addr,
    input  logic [31:0] reg_wr_data,
    input  logic [3:0]  reg_wr_strb,
    output logic [1:0]  reg_wr_resp,

    // Internal read interface
    input  logic        reg_rd_en,
    input  logic [31:0] reg_rd_addr,
    output logic [31:0] reg_rd_data,
    output logic [1:0]  reg_rd_resp,

    // DMA configuration outputs
    output logic [31:0] cfg_src_addr,
    output logic [31:0] cfg_dst_addr,
    output logic [31:0] cfg_length,
    output logic [4:0]  cfg_max_burst_beats,

    output logic        start_pulse,

    // DMA control feedback
    input logic         dma_busy,
    input logic         dma_done,
    input logic         dma_error,
    input logic [3:0]   dma_error_code,
    input logic [31:0]  dma_bytes_done,

    // Interrupt and status signals
    output logic [1:0]  irq_enable,
    output logic        done_sticky,
    output logic        error_sticky

);

    // Register address map
    localparam logic [31:0] ADDR_CONTROL   = 32'h00;
    localparam logic [31:0] ADDR_STATUS    = 32'h04;
    localparam logic [31:0] ADDR_SRC       = 32'h08;
    localparam logic [31:0] ADDR_DST       = 32'h0C;
    localparam logic [31:0] ADDR_LENGTH    = 32'h10;
    localparam logic [31:0] ADDR_MAX_BURST = 32'h14;
    localparam logic [31:0] ADDR_IRQ_EN    = 32'h18;
    localparam logic [31:0] ADDR_BYTES     = 32'h1C;
    localparam logic [31:0] ADDR_ERR_CODE  = 32'h20;

    localparam logic [1:0] OKAY   = 2'b00;
    localparam logic [1:0] SLVERR = 2'b10;

    logic [3:0] error_code_latched;

    logic busy_guard;

    // Lock configuration during a transfer
    // and while START is pending
    assign busy_guard = dma_busy || start_pulse;

    // Byte-enable helper function
    function automatic logic [31:0] merge_bytes(

        input logic [31:0] old_value,
        input logic [31:0] new_value,
        input logic [3:0]  strb

    );

        logic [31:0] result;

        result = old_value;

        for (int i = 0; i < 4; i++) begin

            if (strb[i])
                result[8*i +: 8] =
                    new_value[8*i +: 8];

        end

        return result;

    endfunction

    // Write address and configuration validation
    always_comb begin

        reg_wr_resp = OKAY;

        case (reg_wr_addr)

            ADDR_CONTROL: begin

                if (reg_wr_strb[0] &&
                    reg_wr_data[0] &&
                    busy_guard)

                    reg_wr_resp = SLVERR;

            end

            ADDR_SRC,
            ADDR_DST,
            ADDR_LENGTH: begin

                if (busy_guard && (|reg_wr_strb))
                    reg_wr_resp = SLVERR;

            end

            ADDR_MAX_BURST: begin

                if (busy_guard && (|reg_wr_strb))
                    reg_wr_resp = SLVERR;

                else if (reg_wr_strb[0] &&
                        ((reg_wr_data[4:0] == 5'd0) ||
                         (reg_wr_data[4:0] > 5'd16)))

                    reg_wr_resp = SLVERR;

            end

            ADDR_STATUS,
            ADDR_IRQ_EN: begin

                reg_wr_resp = OKAY;

            end

            default: begin

                reg_wr_resp = SLVERR;

            end

        endcase

    end

    // Register storage and hardware status updates
    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            cfg_src_addr        <= 32'd0;
            cfg_dst_addr        <= 32'd0;
            cfg_length          <= 32'd0;
            cfg_max_burst_beats <= 5'd16;

            start_pulse         <= 1'b0;

            irq_enable          <= 2'b00;
            done_sticky         <= 1'b0;
            error_sticky        <= 1'b0;

            error_code_latched  <= 4'd0;

        end
        else begin

            // START is always a one-cycle pulse
            start_pulse <= 1'b0;

            // Software register writes
            if (reg_wr_en && reg_wr_resp == OKAY) begin

                case (reg_wr_addr)

                    ADDR_CONTROL: begin

                        if (reg_wr_strb[0] &&
                            reg_wr_data[0]) begin

                            start_pulse        <= 1'b1;
                            done_sticky        <= 1'b0;
                            error_sticky       <= 1'b0;
                            error_code_latched <= 4'd0;

                        end

                    end

                    ADDR_STATUS: begin

                        if (reg_wr_strb[0]) begin

                            // Write-one-to-clear
                            if (reg_wr_data[1])
                                done_sticky <= 1'b0;

                            if (reg_wr_data[2]) begin

                                error_sticky <= 1'b0;
                                error_code_latched <= 4'd0;

                            end

                        end

                    end

                    ADDR_SRC: begin

                        cfg_src_addr <= merge_bytes(
                            cfg_src_addr,
                            reg_wr_data,
                            reg_wr_strb
                        );

                    end

                    ADDR_DST: begin

                        cfg_dst_addr <= merge_bytes(
                            cfg_dst_addr,
                            reg_wr_data,
                            reg_wr_strb
                        );

                    end

                    ADDR_LENGTH: begin

                        cfg_length <= merge_bytes(
                            cfg_length,
                            reg_wr_data,
                            reg_wr_strb
                        );

                    end

                    ADDR_MAX_BURST: begin

                        if (reg_wr_strb[0])
                            cfg_max_burst_beats
                                <= reg_wr_data[4:0];

                    end

                    ADDR_IRQ_EN: begin

                        if (reg_wr_strb[0])
                            irq_enable <= reg_wr_data[1:0];

                    end

                    default: begin
                    end

                endcase

            end

            // Hardware events take priority over
            // simultaneous software status clearing
            if (dma_done)
                done_sticky <= 1'b1;

            if (dma_error) begin

                error_sticky       <= 1'b1;
                error_code_latched <= dma_error_code;

            end

        end

    end

    // Combinational register read decoder
    always_comb begin

        reg_rd_data = 32'd0;
        reg_rd_resp = OKAY;

        case (reg_rd_addr)

            ADDR_CONTROL:
                reg_rd_data = 32'd0;

            ADDR_STATUS:
                reg_rd_data = {
                    29'd0,
                    error_sticky,
                    done_sticky,
                    busy_guard
                };

            ADDR_SRC:
                reg_rd_data = cfg_src_addr;

            ADDR_DST:
                reg_rd_data = cfg_dst_addr;

            ADDR_LENGTH:
                reg_rd_data = cfg_length;

            ADDR_MAX_BURST:
                reg_rd_data = {
                    27'd0, cfg_max_burst_beats
                };

            ADDR_IRQ_EN:
                reg_rd_data = {
                    30'd0, irq_enable
                };

            ADDR_BYTES:
                reg_rd_data = dma_bytes_done;

            ADDR_ERR_CODE:
                reg_rd_data = {
                    28'd0, error_code_latched
                };

            default: begin

                reg_rd_data = 32'd0;
                reg_rd_resp = SLVERR;

            end

        endcase

    end

endmodule

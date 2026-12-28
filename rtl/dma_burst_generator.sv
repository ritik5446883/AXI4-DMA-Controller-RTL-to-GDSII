`timescale 1ns/1ps
module dma_burst_generator (

    input  logic [31:0] src_addr,
    input  logic [31:0] dst_addr,
    input  logic [31:0] remaining_bytes,
    input  logic [4:0]  max_burst_beats,

    output logic [4:0]  burst_beats,
    output logic [7:0]  axi_len,
    output logic [6:0]  burst_bytes,
    output logic        burst_valid,
    output logic        config_error

);

    logic [31:0] remaining_beats;
    logic [31:0] src_boundary_beats;
    logic [31:0] dst_boundary_beats;
    logic [31:0] selected_beats;

    always_comb begin

        // Default output values
        burst_beats  = 5'd0;
        axi_len      = 8'd0;
        burst_bytes  = 7'd0;
        burst_valid  = 1'b0;
        config_error = 1'b0;

        // Convert remaining bytes into beats
        remaining_beats = remaining_bytes >> 2;

        // Number of beats before the next 4 KB boundary
        src_boundary_beats =
            (32'd4096 - {20'd0, src_addr[11:0]}) >> 2;

        dst_boundary_beats =
            (32'd4096 - {20'd0, dst_addr[11:0]}) >> 2;

        selected_beats = remaining_beats;

        // Configuration validation
        if ((src_addr[1:0] != 2'b00) ||
            (dst_addr[1:0] != 2'b00) ||
            (remaining_bytes[1:0] != 2'b00) ||
            (max_burst_beats == 5'd0) ||
            (max_burst_beats > 5'd16)) begin

            config_error = 1'b1;

        end
        else if (remaining_bytes != 32'd0) begin

            // Limit by maximum configured burst
            if (selected_beats > {27'd0, max_burst_beats})
                selected_beats = {27'd0, max_burst_beats};

            // Limit by source address boundary
            if (selected_beats > src_boundary_beats)
                selected_beats = src_boundary_beats;

            // Limit by destination address boundary
            if (selected_beats > dst_boundary_beats)
                selected_beats = dst_boundary_beats;

            // Generate burst information
            if (selected_beats != 32'd0) begin

                burst_beats = selected_beats[4:0];

                axi_len = {3'b000, burst_beats} - 8'd1;

                burst_bytes = {burst_beats, 2'b00};

                burst_valid = 1'b1;

            end
        end
    end

endmodule

`timescale 1ns/1ps

module tb_dma_burst_generator;

    logic [31:0] src_addr;
    logic [31:0] dst_addr;
    logic [31:0] remaining_bytes;
    logic [4:0]  max_burst_beats;

    logic [4:0] burst_beats;
    logic [7:0] axi_len;
    logic [6:0] burst_bytes;
    logic burst_valid;
    logic config_error;

    int passed = 0;

    dma_burst_generator dut (.*);

    task automatic check(
        input string test_name,
        input logic [31:0] src,
        input logic [31:0] dst,
        input logic [31:0] length,
        input logic [4:0]  max_burst,
        input logic [4:0]  expected_beats,
        input logic        expected_error
    );

        logic [7:0] expected_len;
        logic [6:0] expected_bytes;
        logic       expected_valid;

        src_addr        = src;
        dst_addr        = dst;
        remaining_bytes = length;
        max_burst_beats = max_burst;

        expected_valid = (expected_beats != 0)
                         && !expected_error;

        expected_len = expected_valid ?
                       ({3'b000, expected_beats} - 8'd1) :
                       8'd0;

        expected_bytes = {expected_beats, 2'b00};

        #10;

        if ((burst_beats  !== expected_beats) ||
            (axi_len      !== expected_len)   ||
            (burst_bytes  !== expected_bytes)||
            (burst_valid  !== expected_valid)||
            (config_error !== expected_error)) begin

            $error("FAILED: %s", test_name);

            $display("Expected beats=%0d, Actual=%0d",
                      expected_beats, burst_beats);

            $fatal(1, "BURST GENERATOR TEST FAILED");

        end

        passed++;

        $display(
            "PASS: %-25s Beats=%0d LEN=%0d Bytes=%0d",
            test_name, burst_beats, axi_len, burst_bytes
        );

    endtask

    initial begin

        $dumpfile("sim/dma_burst_generator.vcd");
        $dumpvars(0, tb_dma_burst_generator);

        check("Full burst",
              'h1000, 'h2000, 256, 16, 16, 0);

        check("Single beat",
              'h1000, 'h2000, 4, 16, 1, 0);

        check("Short final burst",
              'h1000, 'h2000, 20, 16, 5, 0);

        check("Configured burst limit",
              'h1000, 'h2000, 256, 8, 8, 0);

        check("Source 4KB boundary",
              'h0FF0, 'h2000, 128, 16, 4, 0);

        check("Destination 4KB boundary",
              'h1000, 'h2FF8, 128, 16, 2, 0);

        check("Both boundaries",
              'h0FF0, 'h2FF8, 128, 16, 2, 0);

        check("One beat before boundary",
              'h0FFC, 'h2000, 128, 16, 1, 0);

        check("Zero remaining bytes",
              'h1000, 'h2000, 0, 16, 0, 0);

        check("Misaligned source",
              'h1001, 'h2000, 128, 16, 0, 1);

        check("Misaligned destination",
              'h1000, 'h2002, 128, 16, 0, 1);

        check("Misaligned length",
              'h1000, 'h2000, 15, 16, 0, 1);

        check("Invalid burst zero",
              'h1000, 'h2000, 128, 0, 0, 1);

        check("Invalid burst above 16",
              'h1000, 'h2000, 128, 17, 0, 1);

        $display("====================================");
        $display("TOTAL TESTS PASSED: %0d", passed);
        $display("BURST GENERATOR VERIFICATION PASSED");
        $display("====================================");

        $finish;

    end

endmodule

`timescale 1ns/1ps

module tb_dma_control;

    logic clk = 0;
    logic rst_n = 0;

    logic start_pulse = 0;

    logic [31:0] cfg_src_addr = 0;
    logic [31:0] cfg_dst_addr = 0;
    logic [31:0] cfg_length = 0;
    logic [4:0] cfg_max_burst_beats = 16;

    logic dma_busy;
    logic dma_done;
    logic dma_error;
    logic [3:0] dma_error_code;
    logic [31:0] dma_bytes_done;

    logic rd_cmd_valid;
    logic rd_cmd_ready = 0;
    logic [31:0] rd_cmd_addr;
    logic [4:0] rd_cmd_beats;

    logic rd_done = 0;
    logic rd_error = 0;
    logic [3:0] rd_error_code = 0;

    logic wr_cmd_valid;
    logic wr_cmd_ready = 0;
    logic [31:0] wr_cmd_addr;
    logic [4:0] wr_cmd_beats;

    logic wr_done = 0;
    logic wr_error = 0;
    logic [3:0] wr_error_code = 0;

    logic [4:0] fifo_occupancy = 0;
    logic fifo_discard;

    int passed_tests = 0;

    dma_control dut (.*);

    always #5 clk = ~clk;

    // Emulate FIFO discard operation
    always @(posedge clk) begin

        if (rst_n &&
            fifo_discard &&
            fifo_occupancy != 0)

            fifo_occupancy <= fifo_occupancy - 1'b1;

    end

    // Program and start a DMA transfer
    task automatic start_transfer(

        input logic [31:0] src,
        input logic [31:0] dst,
        input logic [31:0] length,
        input logic [4:0] max_burst

    );

        @(negedge clk);

        if (dma_busy)
            $fatal(1, "Controller unexpectedly busy");

        cfg_src_addr        = src;
        cfg_dst_addr        = dst;
        cfg_length          = length;
        cfg_max_burst_beats = max_burst;

        start_pulse = 1;

        @(posedge clk);
        @(negedge clk);

        start_pulse = 0;

        if (!dma_busy)
            $fatal(1, "DMA did not become busy");

    endtask

    // Accept and verify read command
    task automatic accept_read(

        input logic [31:0] addr,
        input logic [4:0] beats,
        input int stall_cycles

    );

        while (rd_cmd_valid !== 1'b1)
            @(negedge clk);

        repeat (stall_cycles) begin

            if (rd_cmd_valid !== 1'b1 ||
                rd_cmd_addr !== addr ||
                rd_cmd_beats !== beats)

                $fatal(1, "Read command unstable");

            @(negedge clk);

        end

        if (rd_cmd_addr !== addr ||
            rd_cmd_beats !== beats)

            $fatal(1,
                "Read command mismatch addr=%h beats=%0d",
                rd_cmd_addr, rd_cmd_beats);

        rd_cmd_ready = 1;

        @(posedge clk);
        @(negedge clk);

        rd_cmd_ready = 0;

        if (wr_cmd_valid)
            $fatal(1, "Write issued before read completion");

    endtask

    // Emulate read completion
    task automatic finish_read(

        input logic [4:0] words,
        input logic error,
        input logic [3:0] code

    );

        @(negedge clk);

        fifo_occupancy = words;

        rd_done       = 1;
        rd_error      = error;
        rd_error_code = code;

        @(posedge clk);
        @(negedge clk);

        rd_done       = 0;
        rd_error      = 0;
        rd_error_code = 0;

    endtask

    // Accept and verify write command
    task automatic accept_write(

        input logic [31:0] addr,
        input logic [4:0] beats,
        input int stall_cycles

    );

        while (wr_cmd_valid !== 1'b1)
            @(negedge clk);

        repeat (stall_cycles) begin

            if (wr_cmd_valid !== 1'b1 ||
                wr_cmd_addr !== addr ||
                wr_cmd_beats !== beats)

                $fatal(1, "Write command unstable");

            @(negedge clk);

        end

        if (wr_cmd_addr !== addr ||
            wr_cmd_beats !== beats)

            $fatal(1,
                "Write command mismatch addr=%h beats=%0d",
                wr_cmd_addr, wr_cmd_beats);

        wr_cmd_ready = 1;

        @(posedge clk);
        @(negedge clk);

        wr_cmd_ready = 0;

    endtask

    // Emulate write completion
    task automatic finish_write(

        input logic [4:0] remaining_words,
        input logic error,
        input logic [3:0] code

    );

        @(negedge clk);

        fifo_occupancy = remaining_words;

        wr_done       = 1;
        wr_error      = error;
        wr_error_code = code;

        @(posedge clk);
        @(negedge clk);

        wr_done       = 0;
        wr_error      = 0;
        wr_error_code = 0;

    endtask

    // Emulate one successful burst pair
    task automatic successful_burst(

        input logic [31:0] src,
        input logic [31:0] dst,
        input logic [4:0] beats

    );

        accept_read(src, beats, 2);

        finish_read(beats, 0, 0);

        accept_write(dst, beats, 3);

        finish_write(0, 0, 0);

        $display(
            "BURST PASS: src=%h dst=%h beats=%0d",
            src, dst, beats
        );

    endtask

    // Verify final DMA result
    task automatic check_result(

        input logic expected_error,
        input logic [3:0] expected_code,
        input logic [31:0] expected_bytes,
        input string tag

    );

        while (!dma_done && !dma_error) begin

            if (rd_cmd_valid || wr_cmd_valid)
                $fatal(1,
                    "%s: Unexpected additional command",
                    tag);

            @(negedge clk);

        end

        if (dma_error !== expected_error ||
            dma_done !== !expected_error ||
            dma_error_code !== expected_code ||
            dma_bytes_done !== expected_bytes ||
            dma_busy !== 1'b1 ||
            fifo_occupancy !== 5'd0)

            $fatal(1,
                "%s: Result mismatch err=%b code=%h bytes=%0d",
                tag, dma_error,
                dma_error_code, dma_bytes_done);

        @(negedge clk);

        if (dma_busy || dma_done || dma_error)
            $fatal(1, "Controller did not return to IDLE");

        passed_tests++;

        $display("PASS: %s", tag);

    endtask

    initial begin

        $dumpfile("sim/dma_control.vcd");
        $dumpvars(0, tb_dma_control);

        repeat (3) @(posedge clk);
        @(negedge clk);

        rst_n = 1;

        // TEST 1: 256-byte transfer
        start_transfer('h1000, 'h2000, 256, 16);

        for (int i = 0; i < 4; i++) begin

            successful_burst(
                32'h1000 + i*64,
                32'h2000 + i*64,
                16
            );

            if (dma_bytes_done !== ((i+1)*64))
                $fatal(1, "Progress count mismatch");

        end

        check_result(0, 0, 256,
                     "256-byte multi-burst transfer");

        // TEST 2: Short final burst
        start_transfer('h1000, 'h2000, 20, 4);

        successful_burst('h1000, 'h2000, 4);
        successful_burst('h1010, 'h2010, 1);

        check_result(0, 0, 20,
                     "Short final burst");

        // TEST 3: Different source/destination
        // 4 KB boundaries
        start_transfer('h0FF0, 'h2FF8, 40, 16);

        successful_burst('h0FF0, 'h2FF8, 2);
        successful_burst('h0FF8, 'h3000, 2);
        successful_burst('h1000, 'h3008, 6);

        check_result(0, 0, 40,
                     "Multiple 4KB boundary splits");

        // TEST 4: Legal last word of memory
        start_transfer('hFFFFFFFC, 'h2000, 4, 16);

        successful_burst('hFFFFFFFC, 'h2000, 1);

        check_result(0, 0, 4,
                     "Legal maximum address");

        // TEST 5: Source overflow
        start_transfer('hFFFFFFFC, 'h2000, 8, 16);

        check_result(1, 2, 0,
                     "Source address overflow");

        // TEST 6: Destination overflow
        start_transfer('h1000, 'hFFFFFFFC, 8, 16);

        check_result(1, 2, 0,
                     "Destination address overflow");

        // TEST 7: Overlapping regions
        start_transfer('h1000, 'h1010, 64, 16);

        check_result(1, 3, 0,
                     "Overlapping regions rejected");

        // TEST 8: Zero transfer length
        start_transfer('h1000, 'h2000, 0, 16);

        check_result(1, 1, 0,
                     "Zero length rejected");

        // TEST 9: Misaligned address
        start_transfer('h1001, 'h2000, 64, 16);

        check_result(1, 1, 0,
                     "Misaligned address rejected");

        // TEST 10: Invalid burst configuration
        start_transfer('h1000, 'h2000, 64, 17);

        check_result(1, 1, 0,
                     "Invalid burst configuration");

        // TEST 11: Read error and FIFO cleanup
        start_transfer('h1000, 'h2000, 16, 4);

        accept_read('h1000, 4, 0);

        finish_read(3, 1, 2);

        check_result(1, 5, 0,
                     "Read error and FIFO discard");

        // TEST 12: Write error after one success
        start_transfer('h1000, 'h2000, 32, 4);

        successful_burst('h1000, 'h2000, 4);

        accept_read('h1010, 4, 0);

        finish_read(4, 0, 0);

        accept_write('h2010, 4, 0);

        finish_write(0, 1, 2);

        check_result(1, 9, 16,
                     "Write error and partial progress");

        // TEST 13: FIFO occupancy mismatch
        start_transfer('h1000, 'h2000, 16, 4);

        accept_read('h1000, 4, 0);

        finish_read(3, 0, 0);

        check_result(1, 11, 0,
                     "FIFO occupancy mismatch");

        // TEST 14: Recovery after error
        start_transfer('h1000, 'h2000, 4, 16);

        successful_burst('h1000, 'h2000, 1);

        check_result(0, 0, 4,
                     "Recovery after previous error");

        // TEST 15: Adjacent but non-overlapping areas
        start_transfer('h1000, 'h1040, 64, 16);

        successful_burst('h1000, 'h1040, 16);

        check_result(0, 0, 64,
                     "Adjacent address regions");

        $display("====================================");
        $display("TESTS PASSED: %0d", passed_tests);
        $display(" DMA CONTROL VERIFICATION PASSED");
        $display("====================================");

        $finish;

    end

    // Watchdog
    initial begin

        #100000;
        $fatal(1, "DMA CONTROL TESTBENCH TIMEOUT");

    end

endmodule

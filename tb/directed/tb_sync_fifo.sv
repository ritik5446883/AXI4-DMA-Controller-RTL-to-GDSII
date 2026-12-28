`timescale 1ns/1ps

module tb_sync_fifo;

    localparam int DEPTH = 16;
    localparam int COUNT_W = $clog2(DEPTH+1);

    logic clk = 0;
    logic rst_n = 0;

    logic [31:0] in_data = 0;
    logic in_valid = 0;
    logic in_ready;

    logic [31:0] out_data;
    logic out_valid;
    logic out_ready = 0;

    logic full;
    logic empty;

    logic [COUNT_W-1:0] occupancy;

    // Reference model
    logic [31:0] model[$];

    int passed_cycles = 0;

    sync_fifo #(
        .DATA_WIDTH(32),
        .DEPTH(DEPTH)
    ) dut (.*);

    always #5 clk = ~clk;

    // Compare DUT status with reference model
    task automatic check_state(input string tag);

        if (occupancy !== COUNT_W'(model.size()))
            $fatal(1, "%s: OCCUPANCY MISMATCH", tag);

        if (full !== (model.size() == DEPTH))
            $fatal(1, "%s: FULL FLAG MISMATCH", tag);

        if (empty !== (model.size() == 0))
            $fatal(1, "%s: EMPTY FLAG MISMATCH", tag);

        if (in_ready !==
            (rst_n && (model.size() < DEPTH)))
            $fatal(1, "%s: IN_READY MISMATCH", tag);

        if (out_valid !==
            (rst_n && (model.size() != 0)))
            $fatal(1, "%s: OUT_VALID MISMATCH", tag);

        if (rst_n && model.size() != 0) begin

            if (out_data !== model[0])
                $fatal(1,
                    "%s: DATA MISMATCH exp=%h act=%h",
                    tag, model[0], out_data);

        end

    endtask

    // Execute one FIFO transaction cycle
    task automatic step(

        input logic push_request,
        input logic pop_request,
        input logic [31:0] value,
        input string tag

    );

        logic push_fire;
        logic pop_fire;
        logic [31:0] discarded;

        @(negedge clk);

        in_valid  = push_request;
        out_ready = pop_request;
        in_data   = value;

        #1;

        check_state(tag);

        push_fire = in_valid && in_ready;
        pop_fire  = out_valid && out_ready;

        @(posedge clk);

        if (pop_fire)
            discarded = model.pop_front();

        if (push_fire)
            model.push_back(value);

        #1;

        check_state(tag);

        passed_cycles++;

    endtask

    task automatic reset_fifo;

        @(negedge clk);

        rst_n     = 0;
        in_valid  = 0;
        out_ready = 0;

        model.delete();

        #1;
        check_state("During reset");

        @(negedge clk);

        rst_n = 1;

        #1;
        check_state("After reset");

    endtask

    initial begin

        $dumpfile("sim/sync_fifo.vcd");
        $dumpvars(0, tb_sync_fifo);

        // TEST 1: Reset
        reset_fifo();
        $display("PASS: Reset");

        // TEST 2: Empty read attempt
        step(0, 1, 0, "Empty read");
        $display("PASS: Underflow prevention");

        // TEST 3: Fill FIFO completely
        for (int i = 0; i < DEPTH; i++)
            step(1, 0, 32'h1000 + i, "Fill FIFO");

        $display("PASS: FIFO full");

        // TEST 4: Write request when full
        step(1, 0, 32'hDEADBEEF, "Full write");
        $display("PASS: Overflow prevention");

        // TEST 5: Simultaneous requests when full
        step(1, 1, 32'hABCDEF01, "Full read/write");
        $display("PASS: Full boundary behavior");

        // TEST 6: Simultaneous read and write
        for (int i = 0; i < 2*DEPTH; i++)
            step(1, 1, 32'h2000 + i, "Concurrent");

        $display("PASS: Concurrent read/write");
        $display("PASS: Pointer wraparound");

        // TEST 7: Drain FIFO
        repeat (DEPTH-1)
            step(0, 1, 0, "Drain FIFO");

        $display("PASS: Data ordering and FIFO drain");

        // TEST 8: Simultaneous requests when empty
        step(1, 1, 32'h12345678, "Empty read/write");

        $display("PASS: Empty boundary behavior");

        // TEST 9: Backpressure
        repeat (5)
            step(0, 0, 0, "Output stalled");

        step(0, 1, 0, "Release backpressure");

        $display("PASS: Backpressure and data stability");

        // TEST 10: Reset while data is buffered
        step(1, 0, 32'hAAAA5555, "Write before reset");
        step(1, 0, 32'h5555AAAA, "Write before reset");

        reset_fifo();

        $display("PASS: Reset during operation");

        $display("==================================");
        $display("CHECKED CYCLES: %0d", passed_cycles);
        $display("SYNC FIFO VERIFICATION PASSED");
        $display("==================================");

        $finish;

    end

endmodule

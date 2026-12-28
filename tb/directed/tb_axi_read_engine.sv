`timescale 1ns/1ps

module tb_axi_read_engine;

    logic clk = 0;
    logic rst_n = 0;

    logic cmd_valid = 0;
    logic cmd_ready;
    logic [31:0] cmd_addr = 0;
    logic [4:0] cmd_beats = 0;

    logic rd_busy;
    logic rd_done;
    logic rd_error;
    logic [3:0] rd_error_code;

    // AXI AR channel
    logic [3:0]  m_axi_arid;
    logic [31:0] m_axi_araddr;
    logic [7:0]  m_axi_arlen;
    logic [2:0]  m_axi_arsize;
    logic [1:0]  m_axi_arburst;
    logic        m_axi_arlock;
    logic [3:0]  m_axi_arcache;
    logic [2:0]  m_axi_arprot;
    logic [3:0]  m_axi_arqos;
    logic [3:0]  m_axi_arregion;
    logic        m_axi_arvalid;
    logic        m_axi_arready = 0;

    // AXI R channel
    logic [3:0]  m_axi_rid = 0;
    logic [31:0] m_axi_rdata = 0;
    logic [1:0]  m_axi_rresp = 0;
    logic        m_axi_rlast = 0;
    logic        m_axi_rvalid = 0;
    logic        m_axi_rready;

    // FIFO consumer
    logic [31:0] fifo_in_data;
    logic fifo_in_valid;
    logic fifo_in_ready = 1;

    // Data received by the FIFO model
    logic [31:0] received[$];

    int checked_beats = 0;
    int passed_tests  = 0;

    axi_read_engine dut (.*);

    always #5 clk = ~clk;

    // Capture accepted FIFO data beats
    always @(posedge clk) begin

        if (rst_n &&
            fifo_in_valid &&
            fifo_in_ready)

            received.push_back(fifo_in_data);

    end

    // Send an internal DMA read command
    task automatic send_cmd(

        input logic [31:0] addr,
        input logic [4:0] beats

    );

        @(negedge clk);

        cmd_addr  = addr;
        cmd_beats = beats;
        cmd_valid = 1;

        do @(posedge clk);
        while (cmd_ready !== 1'b1);

        @(negedge clk);
        cmd_valid = 0;

    endtask

    // Verify AXI address attributes
    task automatic check_ar(

        input logic [31:0] addr,
        input logic [4:0] beats

    );

        if (m_axi_arvalid !== 1'b1 ||
            m_axi_araddr !== addr ||
            m_axi_arlen !== ({3'd0, beats} - 8'd1) ||
            m_axi_arsize !== 3'b010 ||
            m_axi_arburst !== 2'b01 ||
            m_axi_arid !== 4'd0 ||
            m_axi_arlock !== 1'b0 ||
            m_axi_arcache !== 4'd0 ||
            m_axi_arprot !== 3'd0 ||
            m_axi_arqos !== 4'd0 ||
            m_axi_arregion !== 4'd0)

            $fatal(1, "AR channel mismatch");

    endtask

    // Accept AR after optional backpressure
    task automatic accept_ar(

        input logic [31:0] addr,
        input logic [4:0] beats,
        input int stall_cycles

    );

        while (m_axi_arvalid !== 1'b1)
            @(negedge clk);

        check_ar(addr, beats);

        repeat (stall_cycles) begin

            @(negedge clk);

            check_ar(addr, beats);

            if (cmd_ready !== 1'b0)
                $fatal(1, "Unexpected new command");

        end

        m_axi_arready = 1;

        @(posedge clk);
        @(negedge clk);

        m_axi_arready = 0;

        if (m_axi_arvalid !== 1'b0)
            $fatal(1, "ARVALID not cleared");

    endtask

    // Initiate a complete read burst
    task automatic begin_burst(

        input logic [31:0] addr,
        input logic [4:0] beats,
        input int ar_stall

    );

        send_cmd(addr, beats);
        accept_ar(addr, beats, ar_stall);

    endtask

    // Emulate a memory slave response beat
    task automatic send_beat(

        input logic [31:0] data,
        input logic [1:0] resp,
        input logic last,
        input logic [3:0] id,

        input int fifo_stall,
        input logic expect_forward

    );

        int before_count;

        @(negedge clk);

        before_count = received.size();

        m_axi_rdata  = data;
        m_axi_rresp  = resp;
        m_axi_rlast  = last;
        m_axi_rid    = id;
        m_axi_rvalid = 1;

        fifo_in_ready = 0;

        // FIFO backpressure test
        repeat (fifo_stall) begin

            #1;

            if (m_axi_rready !== 1'b0)
                $fatal(1, "RREADY high during FIFO stall");

            if (fifo_in_valid !== 1'b1 ||
                fifo_in_data !== data)
                $fatal(1, "FIFO interface mismatch");

            @(negedge clk);

        end

        // During DRAIN, the engine must accept
        // excess data even when FIFO is not ready
        fifo_in_ready = expect_forward;

        #1;

        if (m_axi_rready !== 1'b1)
            $fatal(1, "Read engine not ready");

        if (fifo_in_valid !== expect_forward)
            $fatal(1, "Unexpected FIFO valid");

        do @(posedge clk);
        while (m_axi_rready !== 1'b1);

        @(negedge clk);

        m_axi_rvalid = 0;
        m_axi_rlast  = 0;

        fifo_in_ready = 1;

        if (received.size() !=
            before_count + (expect_forward ? 1 : 0))

            $fatal(1, "FIFO transfer count mismatch");

        if (expect_forward) begin

            if (received[$] !== data)
                $fatal(1, "FIFO data corruption");

        end

        checked_beats++;

    endtask

    // Verify transaction completion
    task automatic check_done(

        input logic expected_error,
        input logic [3:0] expected_code,
        input string tag

    );

        if (rd_done !== 1'b1 ||
            rd_error !== expected_error ||
            rd_error_code !== expected_code ||
            rd_busy !== 1'b0)

            $fatal(1,
                "%s: Completion mismatch done=%b error=%b code=%0d",
                tag, rd_done, rd_error, rd_error_code);

        passed_tests++;

        $display("PASS: %s", tag);

    endtask

    // Check rejection of invalid commands
    task automatic invalid_command(

        input logic [31:0] addr,
        input logic [4:0] beats,
        input string tag

    );

        send_cmd(addr, beats);

        if (m_axi_arvalid !== 1'b0)
            $fatal(1, "Invalid command issued AR");

        check_done(1, 4'd1, tag);

    endtask

    initial begin

        $dumpfile("sim/axi_read_engine.vcd");
        $dumpvars(0, tb_axi_read_engine);

        repeat (3) @(posedge clk);
        @(negedge clk);

        rst_n = 1;

        // TEST 1: Single beat read
        begin_burst('h1000, 1, 0);

        send_beat('h12345678, 0, 1, 0, 0, 1);

        check_done(0, 0, "Single beat read");

        // TEST 2: Full burst with backpressure
        begin_burst('h2000, 16, 5);

        for (int i = 0; i < 16; i++) begin

            send_beat(
                32'hABCD0000 + i,
                2'b00,
                (i == 15),
                4'd0,
                (i % 3),
                1
            );

            if (i != 15 && rd_done)
                $fatal(1, "Early completion");

        end

        check_done(0, 0, "16-beat read with stalls");

        // TEST 3: Read response error
        begin_burst('h3000, 3, 0);

        send_beat('h1111, 0, 0, 0, 0, 1);
        send_beat('h2222, 2, 0, 0, 2, 1);
        send_beat('h3333, 0, 1, 0, 0, 1);

        check_done(1, 2, "RRESP error");

        // TEST 4: Early RLAST
        begin_burst('h4000, 4, 0);

        send_beat('h4444, 0, 1, 0, 0, 1);

        check_done(1, 4, "Early RLAST");

        // TEST 5: Missing RLAST, then drain
        begin_burst('h5000, 2, 0);

        send_beat('h5555, 0, 0, 0, 0, 1);
        send_beat('h6666, 0, 0, 0, 0, 1);

        if (!rd_busy || rd_done)
            $fatal(1, "DRAIN state not entered");

        // Excess beat must not enter FIFO
        send_beat('hDEADBEEF, 0, 1, 0, 0, 0);

        check_done(1, 4, "Missing RLAST and drain");

        // TEST 6: Unexpected transaction ID
        begin_burst('h6000, 2, 0);

        send_beat('h7777, 0, 0, 3, 0, 1);
        send_beat('h8888, 0, 1, 0, 0, 1);

        check_done(1, 3, "Unexpected RID");

        // TEST 7: Misaligned address
        invalid_command('h1001, 4,
                        "Misaligned address");

        // TEST 8: 4 KB crossing
        invalid_command('h0FFC, 2,
                        "4KB boundary crossing");

        // TEST 9: Zero burst length
        invalid_command('h1000, 0,
                        "Zero burst length");

        // TEST 10: Burst exceeds maximum
        invalid_command('h1000, 17,
                        "Burst above maximum");

        // TEST 11: Recovery after errors
        begin_burst('h0FFC, 1, 2);

        send_beat('hCAFEBABE, 0, 1, 0, 3, 1);

        check_done(0, 0, "Recovery and legal boundary");

        $display("====================================");
        $display("TESTS PASSED: %0d", passed_tests);
        $display("READ BEATS CHECKED: %0d", checked_beats);
        $display("FIFO WORDS RECEIVED: %0d", received.size());
        $display(" AXI READ ENGINE VERIFICATION PASSED");
        $display("====================================");

        $finish;

    end

    // Simulation watchdog
    initial begin

        #100000;
        $fatal(1, "AXI READ ENGINE TIMEOUT");

    end

endmodule

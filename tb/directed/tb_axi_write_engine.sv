`timescale 1ns/1ps

module tb_axi_write_engine;

    logic clk = 0;
    logic rst_n = 0;

    logic cmd_valid = 0;
    logic cmd_ready;
    logic [31:0] cmd_addr = 0;
    logic [4:0] cmd_beats = 0;

    logic wr_busy;
    logic wr_done;
    logic wr_error;
    logic [3:0] wr_error_code;

    // AXI AW channel
    logic [3:0]  m_axi_awid;
    logic [31:0] m_axi_awaddr;
    logic [7:0]  m_axi_awlen;
    logic [2:0]  m_axi_awsize;
    logic [1:0]  m_axi_awburst;
    logic        m_axi_awlock;
    logic [3:0]  m_axi_awcache;
    logic [2:0]  m_axi_awprot;
    logic [3:0]  m_axi_awqos;
    logic [3:0]  m_axi_awregion;
    logic        m_axi_awvalid;
    logic        m_axi_awready = 0;

    // AXI W channel
    logic [31:0] m_axi_wdata;
    logic [3:0]  m_axi_wstrb;
    logic        m_axi_wlast;
    logic        m_axi_wvalid;
    logic        m_axi_wready = 0;

    // AXI B channel
    logic [3:0] m_axi_bid = 0;
    logic [1:0] m_axi_bresp = 0;
    logic m_axi_bvalid = 0;
    logic m_axi_bready;

    // FIFO producer model
    logic [31:0] fifo_out_data = 0;
    logic fifo_out_valid = 0;
    logic fifo_out_ready;

    // Verification counters
    int words_seen = 0;
    int fifo_pops = 0;
    int passed_tests = 0;

    axi_write_engine dut (.*);

    always #5 clk = ~clk;

    always @(posedge clk) begin

        if (rst_n) begin

            if (m_axi_wvalid && m_axi_wready)
                words_seen++;

            if (fifo_out_valid && fifo_out_ready)
                fifo_pops++;

        end

    end

    // Submit internal write command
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

    // Verify write address attributes
    task automatic check_aw(

        input logic [31:0] addr,
        input logic [4:0] beats

    );

        if (m_axi_awvalid !== 1'b1 ||
            m_axi_awaddr !== addr ||
            m_axi_awlen !== ({3'd0, beats} - 8'd1) ||
            m_axi_awsize !== 3'b010 ||
            m_axi_awburst !== 2'b01 ||
            m_axi_awid !== 4'd0 ||
            m_axi_awlock !== 1'b0 ||
            m_axi_awcache !== 4'd0 ||
            m_axi_awprot !== 3'd0 ||
            m_axi_awqos !== 4'd0 ||
            m_axi_awregion !== 4'd0)

            $fatal(1, "AW channel mismatch");

    endtask

    // Accept AW independently
    task automatic accept_aw(

        input logic [31:0] addr,
        input logic [4:0] beats,
        input int stall_cycles

    );

        while (m_axi_awvalid !== 1'b1)
            @(negedge clk);

        check_aw(addr, beats);

        repeat (stall_cycles) begin

            @(negedge clk);
            check_aw(addr, beats);

        end

        m_axi_awready = 1;

        @(posedge clk);
        @(negedge clk);

        m_axi_awready = 0;

        if (m_axi_awvalid !== 1'b0)
            $fatal(1, "AWVALID not cleared");

    endtask

    // Verify current write data beat
    task automatic check_w(

        input logic [31:0] data,
        input logic last

    );

        if (m_axi_wvalid !== 1'b1 ||
            m_axi_wdata !== data ||
            m_axi_wstrb !== 4'hF ||
            m_axi_wlast !== last)

            $fatal(1,
                "W mismatch data=%h expected=%h last=%b",
                m_axi_wdata, data, m_axi_wlast);

    endtask

    // Provide a FIFO word and accept AXI W data
    task automatic send_word(

        input logic [31:0] data,
        input logic last,
        input int fifo_gap,
        input int w_stall

    );

        int previous_words;
        int previous_pops;

        @(negedge clk);

        previous_words = words_seen;
        previous_pops  = fifo_pops;

        // Simulate FIFO starvation
        fifo_out_valid = 0;
        m_axi_wready = 1;

        repeat (fifo_gap) begin

            #1;

            if (m_axi_wvalid !== 1'b0)
                $fatal(1, "WVALID asserted with empty FIFO");

            @(negedge clk);

        end

        // Provide data
        fifo_out_data  = data;
        fifo_out_valid = 1;

        // Destination memory backpressure
        m_axi_wready = 0;

        repeat (w_stall) begin

            #1;

            check_w(data, last);

            if (fifo_out_ready !== 1'b0)
                $fatal(1, "FIFO popped during W stall");

            @(negedge clk);

        end

        m_axi_wready = 1;

        #1;

        check_w(data, last);

        if (fifo_out_ready !== 1'b1)
            $fatal(1, "FIFO ready mismatch");

        @(posedge clk);
        @(negedge clk);

        fifo_out_valid = 0;
        m_axi_wready   = 0;

        if (words_seen != previous_words + 1 ||
            fifo_pops != previous_pops + 1)

            $fatal(1, "Write/FIFO handshake count mismatch");

        if (wr_done)
            $fatal(1, "Completion before B response");

    endtask

    // Provide write response
    task automatic send_b(

        input logic [1:0] resp,
        input logic [3:0] id,
        input int delay_cycles

    );

        while (m_axi_bready !== 1'b1)
            @(negedge clk);

        repeat (delay_cycles) begin

            @(negedge clk);

            if (wr_done ||
                m_axi_awvalid ||
                m_axi_wvalid)
                $fatal(1, "Incorrect WAIT_B behavior");

        end

        m_axi_bresp  = resp;
        m_axi_bid    = id;
        m_axi_bvalid = 1;

        @(posedge clk);
        @(negedge clk);

        m_axi_bvalid = 0;

    endtask

    // Verify completion status
    task automatic check_done(

        input logic expected_error,
        input logic [3:0] expected_code,
        input string tag

    );

        if (wr_done !== 1'b1 ||
            wr_error !== expected_error ||
            wr_error_code !== expected_code ||
            wr_busy !== 1'b0)

            $fatal(1,
                "%s: Completion mismatch code=%0d",
                tag, wr_error_code);

        passed_tests++;

        $display("PASS: %s", tag);

    endtask

    // Verify invalid internal commands
    task automatic invalid_command(

        input logic [31:0] addr,
        input logic [4:0] beats,
        input string tag

    );

        send_cmd(addr, beats);

        if (m_axi_awvalid ||
            m_axi_wvalid ||
            m_axi_bready)

            $fatal(1, "Invalid command issued AXI access");

        check_done(1, 1, tag);

    endtask

    initial begin

        $dumpfile("sim/axi_write_engine.vcd");
        $dumpvars(0, tb_axi_write_engine);

        repeat (3) @(posedge clk);
        @(negedge clk);

        rst_n = 1;

        // TEST 1: Single-beat write
        send_cmd('h1000, 1);

        accept_aw('h1000, 1, 0);

        send_word('h12345678, 1, 0, 0);

        send_b(0, 0, 0);

        check_done(0, 0, "Single beat write");

        // TEST 2: Full burst, independent AW/W,
        // FIFO starvation and AXI backpressure
        send_cmd('h2000, 16);

        fork

            accept_aw('h2000, 16, 5);

            begin

                for (int i = 0; i < 16; i++) begin

                    send_word(
                        32'hABCD0000 + i,
                        (i == 15),
                        (i % 2),
                        (i % 3)
                    );

                end

            end

        join

        send_b(0, 0, 5);

        check_done(0, 0, "16-beat write with stalls");

        // TEST 3: W completes before AW handshake
        send_cmd('h3000, 2);

        send_word('h1111, 0, 0, 1);
        send_word('h2222, 1, 0, 2);

        if (m_axi_bready !== 1'b0)
            $fatal(1, "BREADY before AW completion");

        accept_aw('h3000, 2, 3);

        send_b(0, 0, 1);

        check_done(0, 0, "Write data before address");

        // TEST 4: Slave waits for WVALID
        // before accepting the write address
        send_cmd('h4000, 1);

        fork

            begin

                while (m_axi_wvalid !== 1'b1)
                    @(negedge clk);

                accept_aw('h4000, 1, 2);

            end

            send_word('h4444, 1, 1, 5);

        join

        send_b(0, 0, 0);

        check_done(0, 0, "AW/W dependency deadlock test");

        // TEST 5: BRESP error
        send_cmd('h5000, 1);

        accept_aw('h5000, 1, 0);

        send_word('h5555, 1, 0, 0);

        send_b(2, 0, 2);

        check_done(1, 2, "BRESP error");

        // TEST 6: Unexpected BID
        send_cmd('h6000, 1);

        accept_aw('h6000, 1, 0);

        send_word('h6666, 1, 0, 0);

        send_b(0, 3, 1);

        check_done(1, 3, "Incorrect BID");

        // TEST 7: Misaligned address
        invalid_command('h1001, 4,
                        "Misaligned address");

        // TEST 8: 4 KB crossing
        invalid_command('h0FFC, 2,
                        "4KB boundary crossing");

        // TEST 9: Invalid zero burst
        invalid_command('h1000, 0,
                        "Zero burst length");

        // TEST 10: Burst too large
        invalid_command('h1000, 17,
                        "Burst above maximum");

        // TEST 11: Recovery and boundary
        send_cmd('h0FFC, 1);

        accept_aw('h0FFC, 1, 2);

        send_word('hCAFEBABE, 1, 2, 3);

        send_b(0, 0, 0);

        check_done(0, 0, "Recovery and legal boundary");

        if (words_seen != fifo_pops)
            $fatal(1, "Final FIFO/W count mismatch");

        $display("====================================");
        $display("TESTS PASSED: %0d", passed_tests);
        $display("WRITE BEATS CHECKED: %0d", words_seen);
        $display("FIFO WORDS CONSUMED: %0d", fifo_pops);
        $display(" AXI WRITE ENGINE VERIFICATION PASSED");
        $display("====================================");

        $finish;

    end

    // Simulation watchdog
    initial begin

        #100000;
        $fatal(1, "AXI WRITE ENGINE TIMEOUT");

    end

endmodule

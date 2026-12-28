`timescale 1ns/1ps

module tb_axi_dma_top;

    logic clk = 0;
    logic rst_n = 0;

    // AXI4-Lite slave signals
    logic [31:0] s_axi_awaddr = 0;
    logic [2:0]  s_axi_awprot = 0;
    logic s_axi_awvalid = 0;
    logic s_axi_awready;

    logic [31:0] s_axi_wdata = 0;
    logic [3:0]  s_axi_wstrb = 0;
    logic s_axi_wvalid = 0;
    logic s_axi_wready;

    logic [1:0] s_axi_bresp;
    logic s_axi_bvalid;
    logic s_axi_bready = 0;

    logic [31:0] s_axi_araddr = 0;
    logic [2:0]  s_axi_arprot = 0;
    logic s_axi_arvalid = 0;
    logic s_axi_arready;

    logic [31:0] s_axi_rdata;
    logic [1:0]  s_axi_rresp;
    logic s_axi_rvalid;
    logic s_axi_rready = 0;

    // AXI4 master AR/R signals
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
    logic        m_axi_arready;

    logic [3:0]  m_axi_rid;
    logic [31:0] m_axi_rdata;
    logic [1:0]  m_axi_rresp;
    logic        m_axi_rlast;
    logic        m_axi_rvalid;
    logic        m_axi_rready;

    // AXI4 master AW/W/B signals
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
    logic        m_axi_awready;

    logic [31:0] m_axi_wdata;
    logic [3:0]  m_axi_wstrb;
    logic        m_axi_wlast;
    logic        m_axi_wvalid;
    logic        m_axi_wready;

    logic [3:0] m_axi_bid;
    logic [1:0] m_axi_bresp;
    logic m_axi_bvalid;
    logic m_axi_bready;

    logic irq;

    // Error injection
    logic rd_error_enable = 0;
    logic [31:0] rd_error_addr = 0;

    logic wr_error_enable = 0;
    logic [31:0] wr_error_addr = 0;

    localparam logic [31:0] SENTINEL = 32'hA5A5A5A5;

    int passed_tests = 0;
    int checked_words = 0;

    // Complete DMA RTL
    axi_dma_top dut (.*);

    // Behavioral AXI memory
    axi_memory_model u_mem (.*);

    always #5 clk = ~clk;

    //============================================
    // CPU AXI4-LITE WRITE TASK
    //============================================

    task automatic axil_write(

        input logic [31:0] addr,
        input logic [31:0] data,
        input logic [1:0] expected_resp = 2'b00

    );

        fork

            begin

                @(negedge clk);

                s_axi_awaddr  = addr;
                s_axi_awvalid = 1;

                do @(posedge clk);
                while (s_axi_awready !== 1'b1);

                @(negedge clk);
                s_axi_awvalid = 0;

            end

            begin

                @(negedge clk);

                s_axi_wdata  = data;
                s_axi_wstrb  = 4'hF;
                s_axi_wvalid = 1;

                do @(posedge clk);
                while (s_axi_wready !== 1'b1);

                @(negedge clk);
                s_axi_wvalid = 0;

            end

        join

        while (s_axi_bvalid !== 1'b1)
            @(negedge clk);

        if (s_axi_bresp !== expected_resp)

            $fatal(1,
                "AXIL WRITE ERROR addr=%h resp=%b",
                addr, s_axi_bresp);

        s_axi_bready = 1;

        @(posedge clk);
        @(negedge clk);

        s_axi_bready = 0;

    endtask

    //============================================
    // CPU AXI4-LITE READ TASK
    //============================================

    task automatic axil_read(

        input logic [31:0] addr,
        input logic [1:0] expected_resp,
        output logic [31:0] data

    );

        @(negedge clk);

        s_axi_araddr  = addr;
        s_axi_arvalid = 1;

        do @(posedge clk);
        while (s_axi_arready !== 1'b1);

        @(negedge clk);

        s_axi_arvalid = 0;

        while (s_axi_rvalid !== 1'b1)
            @(negedge clk);

        if (s_axi_rresp !== expected_resp)

            $fatal(1,
                "AXIL READ ERROR addr=%h",
                addr);

        data = s_axi_rdata;

        s_axi_rready = 1;

        @(posedge clk);
        @(negedge clk);

        s_axi_rready = 0;

    endtask

    task automatic read_expect(

        input logic [31:0] addr,
        input logic [31:0] expected

    );

        logic [31:0] actual;

        axil_read(addr, 2'b00, actual);

        if (actual !== expected)

            $fatal(1,
                "REGISTER MISMATCH addr=%h exp=%h act=%h",
                addr, expected, actual);

    endtask

    //============================================
    // INITIALIZE MEMORY
    //============================================

    task automatic prepare_memory(

        input logic [31:0] src,
        input logic [31:0] dst,
        input int words,
        input logic [31:0] pattern

    );

        for (int i = 0; i < words; i++) begin

            u_mem.mem[(src >> 2) + i] = pattern + i;

            u_mem.mem[(dst >> 2) + i] = SENTINEL;

        end

    endtask

    // Compare destination against expected data
    task automatic compare_memory(

        input logic [31:0] dst,
        input int words,
        input logic [31:0] pattern

    );

        for (int i = 0; i < words; i++) begin

            if (u_mem.mem[(dst >> 2) + i] !==
                (pattern + i))

                $fatal(1,
                    "MEMORY MISMATCH addr=%h exp=%h act=%h",
                    dst + i*4,
                    pattern + i,
                    u_mem.mem[(dst >> 2) + i]);

            checked_words++;

        end

    endtask

    //============================================
    // PROGRAM DMA
    //============================================

    task automatic program_dma(

        input logic [31:0] src,
        input logic [31:0] dst,
        input logic [31:0] length,
        input logic [4:0] max_burst

    );

        axil_write('h08, src);
        axil_write('h0C, dst);
        axil_write('h10, length);
        axil_write('h14, {27'd0, max_burst});
        axil_write('h18, 32'd3);

        // START
        axil_write('h00, 32'd1);

    endtask

    //============================================
    // WAIT FOR INTERRUPT AND VERIFY STATUS
    //============================================

    task automatic finish_check(

        input logic expected_error,
        input logic [3:0] expected_code,
        input logic [31:0] expected_bytes

    );

        while (irq !== 1'b1)
            @(negedge clk);

        // Verify status and committed byte count
        read_expect(
            'h04,
            expected_error ? 32'd4 : 32'd2
        );

        read_expect('h1C, expected_bytes);

        read_expect('h20, {28'd0, expected_code});

        // Acknowledge interrupt through W1C
        axil_write(
            'h04,
            expected_error ? 32'd4 : 32'd2
        );

        if (irq !== 1'b0)
            $fatal(1, "IRQ not cleared");

        if (dut.fifo_occupancy !== 5'd0)
            $fatal(1, "FIFO not empty after transfer");

    endtask

    //============================================
    // SUCCESSFUL DMA TEST
    //============================================

    task automatic run_copy(

        input logic [31:0] src,
        input logic [31:0] dst,
        input logic [31:0] length,
        input logic [4:0] max_burst,
        input int expected_bursts,
        input logic [31:0] pattern,
        input string tag

    );

        int before_rd;
        int before_wr;
        int before_rb;
        int before_wb;

        before_rd = u_mem.read_bursts;
        before_wr = u_mem.write_bursts;

        before_rb = u_mem.read_beats;
        before_wb = u_mem.write_beats;

        prepare_memory(src, dst, length/4, pattern);

        program_dma(src, dst, length, max_burst);

        finish_check(0, 0, length);

        compare_memory(dst, length/4, pattern);

        if ((u_mem.read_bursts - before_rd)
            != expected_bursts)

            $fatal(1, "%s: Read burst count mismatch", tag);

        if ((u_mem.write_bursts - before_wr)
            != expected_bursts)

            $fatal(1, "%s: Write burst count mismatch", tag);

        if ((u_mem.read_beats - before_rb)
            != length/4 ||
            (u_mem.write_beats - before_wb)
            != length/4)

            $fatal(1, "%s: Data beat count mismatch", tag);

        passed_tests++;

        $display(
            "PASS: %s bytes=%0d bursts=%0d",
            tag, length, expected_bursts
        );

    endtask

    //============================================
    // INVALID CONFIGURATION TEST
    //============================================

    task automatic run_rejected(

        input logic [31:0] src,
        input logic [31:0] dst,
        input logic [31:0] length,
        input logic [3:0] expected_code,
        input string tag

    );

        int before_rd;
        int before_wr;

        before_rd = u_mem.read_bursts;
        before_wr = u_mem.write_bursts;

        program_dma(src, dst, length, 16);

        finish_check(1, expected_code, 0);

        if (u_mem.read_bursts != before_rd ||
            u_mem.write_bursts != before_wr)

            $fatal(1, "Rejected DMA issued AXI access");

        passed_tests++;

        $display("PASS: %s", tag);

    endtask

    //============================================
    // MAIN TEST SEQUENCE
    //============================================

    initial begin

        logic [31:0] unused_data;

        int before_rd;
        int before_wr;

        $dumpfile("sim/axi_dma_top.vcd");
        $dumpvars(0, tb_axi_dma_top);

        repeat (5) @(posedge clk);
        @(negedge clk);

        rst_n = 1;

        // Verify reset register values
        read_expect('h04, 32'd0);
        read_expect('h14, 32'd16);

        // TEST 1: Standard 256-byte transfer
        run_copy(
            'h1000, 'h2000, 256, 16, 4,
            'h11110000,
            "256-byte DMA transfer"
        );

        // TEST 2: Short final burst
        run_copy(
            'h3000, 'h4000, 20, 4, 2,
            'h22220000,
            "Short final burst"
        );

        // TEST 3: Different 4KB boundaries
        run_copy(
            'h0FF0, 'h2FF8, 40, 16, 3,
            'h33330000,
            "Source/destination 4KB splits"
        );

        // TEST 4: Zero length
        run_rejected(
            'h1000, 'h2000, 0, 1,
            "Zero-length configuration"
        );

        // TEST 5: Overlapping regions
        run_rejected(
            'h1000, 'h1010, 64, 3,
            "Overlapping memory regions"
        );

        // TEST 6: Address overflow
        run_rejected(
            'hFFFFFFFC, 'h2000, 8, 2,
            "Address range overflow"
        );

        // TEST 7: Misaligned address
        run_rejected(
            'h1001, 'h2000, 16, 1,
            "Misaligned source"
        );

        // TEST 8: Invalid register access
        axil_write('h24, 32'd1, 2'b10);

        axil_read('h24, 2'b10, unused_data);

        axil_write('h1C, 32'd1, 2'b10);

        passed_tests++;

        $display("PASS: Invalid register access");

        // TEST 9: Read error on second burst
        prepare_memory(
            'h5000, 'h6000, 8, 'h44440000
        );

        before_rd = u_mem.read_bursts;
        before_wr = u_mem.write_bursts;

        rd_error_enable = 1;
        rd_error_addr   = 'h5010;

        program_dma('h5000, 'h6000, 32, 4);

        finish_check(1, 5, 16);

        rd_error_enable = 0;

        // First successful burst must be preserved
        compare_memory('h6000, 4, 'h44440000);

        // Failed read burst must not be written
        for (int i = 4; i < 8; i++) begin

            if (u_mem.mem[('h6000 >> 2) + i]
                !== SENTINEL)

                $fatal(1,
                    "Failed read data reached destination");

        end

        if ((u_mem.read_bursts-before_rd) != 2 ||
            (u_mem.write_bursts-before_wr) != 1)

            $fatal(1, "Read error burst count mismatch");

        passed_tests++;

        $display("PASS: Read error and FIFO cleanup");

        // TEST 10: Write error on second burst
        prepare_memory(
            'h7000, 'h8000, 8, 'h55550000
        );

        before_rd = u_mem.read_bursts;
        before_wr = u_mem.write_bursts;

        wr_error_enable = 1;
        wr_error_addr   = 'h8010;

        program_dma('h7000, 'h8000, 32, 4);

        finish_check(1, 9, 16);

        wr_error_enable = 0;

        compare_memory('h8000, 4, 'h55550000);

        if ((u_mem.read_bursts-before_rd) != 2 ||
            (u_mem.write_bursts-before_wr) != 2)

            $fatal(1, "Write error burst count mismatch");

        passed_tests++;

        $display("PASS: Write error and partial progress");

        // TEST 11: Recovery after errors
        run_copy(
            'h9000, 'hA000, 64, 16, 1,
            'h66660000,
            "DMA recovery after errors"
        );

        $display("====================================");
        $display("SYSTEM TESTS PASSED: %0d", passed_tests);
        $display("DESTINATION WORDS CHECKED: %0d",
                 checked_words);
        $display("TOTAL AXI READ BURSTS: %0d",
                 u_mem.read_bursts);
        $display("TOTAL AXI WRITE BURSTS: %0d",
                 u_mem.write_bursts);
        $display(" COMPLETE DMA VERIFICATION PASSED");
        $display("====================================");

        $finish;

    end

    // Global simulation watchdog
    initial begin

        #2000000;
        $fatal(1, "DMA SYSTEM TEST TIMEOUT");

    end

endmodule

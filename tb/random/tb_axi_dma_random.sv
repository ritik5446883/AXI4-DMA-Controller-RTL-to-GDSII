`timescale 1ns/1ps

module tb_axi_dma_random;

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
        $dumpvars(0, tb_axi_dma_random);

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
        run_random_suite();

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

        #10_000_000;
        $fatal(1, "DMA SYSTEM TEST TIMEOUT");

    end


class dma_random_cfg;

    rand int unsigned mode;
    rand int unsigned words;
    rand int unsigned burst_limit;

    rand int unsigned src_page;
    rand int unsigned dst_page;

    rand int unsigned src_offset;
    rand int unsigned dst_offset;

    rand bit [31:0] pattern;

    constraint valid_configuration {

        mode inside {[0:3]};

        words inside {[1:32]};

        burst_limit inside {[1:16]};

        if (burst_limit == 1)
            words <= 16;

        // Separate source and destination regions
        src_page inside {[1:3]};
        dst_page inside {[9:11]};

        // Source boundary crossing
        if (mode inside {1, 3}) {

            src_offset inside {[1016:1023]};

            words > (1024 - src_offset);

        } else {

            src_offset inside {[0:992]};

        }

        // Destination boundary crossing
        if (mode inside {2, 3}) {

            dst_offset inside {[1016:1023]};

            words > (1024 - dst_offset);

        } else {

            dst_offset inside {[0:992]};

        }

    }

endclass


// Independent reference model.
//
// Iterate through individual words and start a
// new burst whenever a configured or architectural
// boundary is reached.

function automatic int predict_bursts(

    input logic [31:0] src,
    input logic [31:0] dst,
    input int unsigned words,
    input int unsigned burst_limit

);

    int bursts;
    int beats_in_burst;

    logic [31:0] current_src;
    logic [31:0] current_dst;

    bursts = 0;
    beats_in_burst = 0;

    for (int i = 0; i < words; i++) begin

        current_src = src + (4 * i);
        current_dst = dst + (4 * i);

        if ((i == 0) ||
            (beats_in_burst == burst_limit) ||
            (current_src[11:0] == 12'd0) ||
            (current_dst[11:0] == 12'd0)) begin

            bursts++;
            beats_in_burst = 0;

        end

        beats_in_burst++;

    end

    return bursts;

endfunction


// Functional coverage model

covergroup dma_random_cg with function sample(

    int unsigned mode,
    int unsigned burst_limit,
    int unsigned words,
    int unsigned bursts

);

    option.per_instance = 1;

    cp_mode: coverpoint mode {

        bins no_crossing   = {0};
        bins src_crossing  = {1};
        bins dst_crossing  = {2};
        bins both_crossing = {3};

    }

    cp_max_burst: coverpoint burst_limit {

        bins burst_sizes[] = {[1:16]};

    }

    cp_length: coverpoint words {

        bins single_beat = {1};
        bins short_copy  = {[2:4]};
        bins medium_copy = {[5:16]};
        bins long_copy   = {[17:32]};

    }

    cp_burst_count: coverpoint bursts {

        bins single_burst = {1};
        bins few_bursts   = {[2:4]};
        bins many_bursts  = {[5:32]};

    }

    cross_mode_burst: cross cp_mode, cp_max_burst;

endgroup

dma_random_cg coverage_model = new();


task automatic run_random_suite();

    dma_random_cfg cfg;


    logic [31:0] src;
    logic [31:0] dst;
    logic [31:0] length;

    logic [4:0] max_burst;

    int unsigned target_mode;
    int unsigned target_limit;

    int expected_bursts;
    int random_passed;
    int combinations;
    int rounds;

    bit [15:0] seen [0:3];

    cfg = new();


    random_passed = 0;
    combinations = 0;
    rounds = 1;

    void'($value$plusargs(
        "DMA_RANDOM_ROUNDS=%d", rounds));

    if ((rounds < 1) || (rounds > 16))
        $fatal(1, "Invalid random rounds");

    foreach (seen[i])
        seen[i] = '0;

    $display("====================================");
    $display("STARTING CONSTRAINED RANDOM TESTS");
    $display("Random rounds: %0d", rounds);
    $display("====================================");

    for (int r = 0; r < rounds; r++) begin

        for (int i = 0; i < 64; i++) begin

            target_mode  = i / 16;
            target_limit = (i % 16) + 1;

            if (!cfg.randomize() with {

                mode == local::target_mode;

                burst_limit == local::target_limit;

            }) begin

                $fatal(1, "Randomization failed");

            end

            src = cfg.src_page * 4096 +
                  cfg.src_offset * 4;

            dst = cfg.dst_page * 4096 +
                  cfg.dst_offset * 4;

            length = cfg.words * 4;

            max_burst = cfg.burst_limit[4:0];

            expected_bursts = predict_bursts(

                src,
                dst,
                cfg.words,
                cfg.burst_limit

            );

            $display(

                "RANDOM CFG: mode=%0d src=%08h dst=%08h max=%0d",

                cfg.mode,
                src,
                dst,
                max_burst

            );

            run_copy(

                src,
                dst,
                length,
                max_burst,
                expected_bursts,
                cfg.pattern,

                $sformatf("Random transfer %0d",
                           random_passed + 1)

            );

            coverage_model.sample(

                cfg.mode,
                cfg.burst_limit,
                cfg.words,
                expected_bursts

            );

            seen[cfg.mode][cfg.burst_limit-1] = 1'b1;

            random_passed++;

        end

    end

    foreach (seen[i])
        combinations += $countones(seen[i]);

    if (combinations != 64)
        $fatal(1, "Missing scenario combinations");

    $display("====================================");
    $display("RANDOM TESTS PASSED: %0d",
             random_passed);

    $display("SCENARIO COVERAGE: %0d/64",
             combinations);

    $display("FUNCTIONAL COVERAGE: %0.2f%%",
             coverage_model.get_inst_coverage());

    $display("CONSTRAINED RANDOM VERIFICATION PASSED");
    $display("====================================");

endtask


endmodule

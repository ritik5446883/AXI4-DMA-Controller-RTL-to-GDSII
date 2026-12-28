
class dma_fault_cfg;

    rand bit fault_kind;
    rand bit later_burst;

    rand int unsigned words;
    rand int unsigned burst_limit;
    rand int unsigned fail_word;

    rand int unsigned src_offset;
    rand int unsigned dst_offset;

    rand bit [31:0] pattern;

    constraint valid_fault {

        words inside {[1:32]};

        burst_limit inside {[1:16]};

        if (burst_limit == 1)
            words <= 16;

        fail_word < words;

        if (later_burst) {

            words > burst_limit;

            fail_word >= burst_limit;

        } else {

            fail_word < burst_limit;

        }

        src_offset inside {[0:127]};
        dst_offset inside {[0:127]};

    }

endclass


covergroup dma_fault_cg with function sample(

    bit kind,
    bit later

);

    option.per_instance = 1;

    cp_kind: coverpoint kind {

        bins read_error  = {0};
        bins write_error = {1};

    }

    cp_position: coverpoint later {

        bins first_burst = {0};
        bins later_burst = {1};

    }

    cross_kind_position: cross cp_kind, cp_position;

endgroup


dma_fault_cg fault_coverage = new();


task automatic run_fault_case(

    input bit fault_kind,
    input logic [31:0] src,
    input logic [31:0] dst,

    input int unsigned words,
    input int unsigned burst_limit,
    input int unsigned fail_word,

    input logic [31:0] pattern,

    input string tag

);

    int failed_burst;
    int committed_words;
    int failed_end;

    int expected_rd_bursts;
    int expected_wr_bursts;

    int expected_rd_beats;
    int expected_wr_beats;

    int before_rd;
    int before_wr;
    int before_rb;
    int before_wb;

    logic [3:0] expected_code;

    failed_burst = fail_word / burst_limit;

    committed_words =
        failed_burst * burst_limit;

    failed_end =
        committed_words + burst_limit;

    if (failed_end > words)
        failed_end = words;

    before_rd = u_mem.read_bursts;
    before_wr = u_mem.write_bursts;

    before_rb = u_mem.read_beats;
    before_wb = u_mem.write_beats;

    prepare_memory(src, dst, words, pattern);

    rd_error_enable = 1'b0;
    wr_error_enable = 1'b0;

    expected_rd_bursts = failed_burst + 1;
    expected_rd_beats  = failed_end;

    if (fault_kind == 0) begin

        // Inject RRESP error at an individual beat.

        rd_error_addr = src + 4 * fail_word;
        rd_error_enable = 1'b1;

        expected_code = 4'h5;

        expected_wr_bursts = failed_burst;
        expected_wr_beats  = committed_words;

    end else begin

        // Inject BRESP error for the selected burst.

        wr_error_addr =
            dst + 4 * committed_words;

        wr_error_enable = 1'b1;

        expected_code = 4'h9;

        expected_wr_bursts = failed_burst + 1;
        expected_wr_beats  = failed_end;

    end

    program_dma(

        src,
        dst,
        words * 4,
        burst_limit[4:0]

    );

    finish_check(

        1,
        expected_code,
        committed_words * 4

    );

    rd_error_enable = 1'b0;
    wr_error_enable = 1'b0;

    // Check destination data that should have been written.

    if (expected_wr_beats > 0)
        compare_memory(

            dst,
            expected_wr_beats,
            pattern

        );

    // Check that subsequent destination words
    // remain unchanged.

    for (int i = expected_wr_beats; i < words; i++) begin

        if (u_mem.mem[(dst >> 2) + i] !== SENTINEL)
            $fatal(1,

                "%s: Unexpected destination write at word %0d",

                tag, i

            );

        checked_words++;

    end

    if ((u_mem.read_bursts - before_rd)
        != expected_rd_bursts)

        $fatal(1, "%s: Read burst mismatch", tag);

    if ((u_mem.write_bursts - before_wr)
        != expected_wr_bursts)

        $fatal(1, "%s: Write burst mismatch", tag);

    if ((u_mem.read_beats - before_rb)
        != expected_rd_beats)

        $fatal(1, "%s: Read beat mismatch", tag);

    if ((u_mem.write_beats - before_wb)
        != expected_wr_beats)

        $fatal(1, "%s: Write beat mismatch", tag);

    passed_tests++;

    $display(

        "FAULT PASS: %s code=%0h bytes_done=%0d failed_burst=%0d",

        tag,
        expected_code,
        committed_words * 4,
        failed_burst

    );

endtask


task automatic run_fault_suite();

    dma_fault_cfg cfg;

    bit target_kind;
    bit target_later;

    logic [31:0] src;
    logic [31:0] dst;

    int fault_passed;

    cfg = new();

    fault_passed = 0;

    // Targeted coverage closure.

    run_copy(

        32'h00001000,
        32'h00009000,
        32'd4,
        5'd1,
        1,
        32'h12345678,
        "Coverage closure: single beat"

    );

    coverage_model.sample(0, 1, 1, 1);

    $display(

        "POSITIVE FUNCTIONAL COVERAGE: %0.2f%%",

        coverage_model.get_inst_coverage()

    );

    $display("====================================");
    $display("STARTING RANDOM ERROR INJECTION");
    $display("====================================");

    for (int i = 0; i < 32; i++) begin

        target_kind  = i / 16;
        target_later = (i / 8) % 2;

        if (!cfg.randomize() with {

            fault_kind == local::target_kind;

            later_burst == local::target_later;

        }) begin

            $fatal(1, "Fault randomization failed");

        end

        src = 32'h00005000 + cfg.src_offset * 4;

        dst = 32'h0000D000 + cfg.dst_offset * 4;

        run_fault_case(

            cfg.fault_kind,
            src,
            dst,
            cfg.words,
            cfg.burst_limit,
            cfg.fail_word,
            cfg.pattern,

            $sformatf("Random fault %0d", i + 1)

        );

        fault_coverage.sample(

            cfg.fault_kind,

            (cfg.fail_word >= cfg.burst_limit)

        );

        fault_passed++;

    end

    // Confirm successful operation after errors.

    run_copy(

        32'h00006000,
        32'h0000E000,
        32'd64,
        5'd16,
        1,
        32'hCAFE0000,
        "Recovery after randomized errors"

    );

    $display("====================================");

    $display("RANDOM FAULT TESTS PASSED: %0d",
             fault_passed);

    $display("FAULT FUNCTIONAL COVERAGE: %0.2f%%",
             fault_coverage.get_inst_coverage());

    $display("RANDOM ERROR VERIFICATION PASSED");

    $display("====================================");

endtask


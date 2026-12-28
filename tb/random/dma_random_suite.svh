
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


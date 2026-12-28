`timescale 1ns/1ps

package dma_random_uvm_pkg;

    import uvm_pkg::*;
    import dma_uvm_pkg::*;
    import dma_system_uvm_pkg::*;

    `include "uvm_macros.svh"


    //================================================
    // Constrained-random transfer descriptor
    //================================================

    class dma_random_copy_cfg extends dma_copy_cfg;

        `uvm_object_utils(dma_random_copy_cfg)

        rand int unsigned mode;

        rand int unsigned random_words;
        rand int unsigned random_limit;

        rand int unsigned src_page;
        rand int unsigned dst_page;

        rand int unsigned src_offset;
        rand int unsigned dst_offset;

        rand bit [31:0] random_pattern;


        constraint valid_copy {

            mode inside {[0:3]};

            random_words inside {[1:32]};

            random_limit inside {[1:16]};

            if (random_limit == 1)
                random_words <= 16;

            src_page inside {[1:3]};

            dst_page inside {[9:11]};

            // Source boundary constraints

            if (mode inside {1, 3}) {

                src_offset inside {[1016:1023]};

                random_words > (1024 - src_offset);

            } else {

                src_offset inside {[0:992]};

            }

            // Destination boundary constraints

            if (mode inside {2, 3}) {

                dst_offset inside {[1016:1023]};

                random_words > (1024 - dst_offset);

            } else {

                dst_offset inside {[0:992]};

            }

        }


        function new(string name = "dma_random_copy_cfg");

            super.new(name);

        endfunction


        function void post_randomize();

            src = src_page * 4096 +
                  src_offset * 4;

            dst = dst_page * 4096 +
                  dst_offset * 4;

            words = random_words;

            limit = random_limit;

            pattern = random_pattern;

        endfunction

    endclass


    //================================================
    // UVM functional coverage subscriber
    //================================================

    class dma_copy_coverage extends
        uvm_subscriber #(dma_copy_cfg);

        `uvm_component_utils(dma_copy_coverage)

        int samples = 0;


        covergroup cg with function sample(

            int unsigned mode,
            int unsigned limit,
            int unsigned words

        );

            option.per_instance = 1;

            cp_mode: coverpoint mode {

                bins neither = {0};

                bins source_only = {1};

                bins destination_only = {2};

                bins both = {3};

            }

            cp_limit: coverpoint limit {

                bins all_limits[] = {[1:16]};

            }

            cp_length: coverpoint words {

                bins single = {1};

                bins short_copy = {[2:4]};

                bins medium_copy = {[5:16]};

                bins long_copy = {[17:32]};

            }

            mode_limit_cross: cross cp_mode, cp_limit;

        endgroup


        function new(string name, uvm_component parent);

            super.new(name, parent);

            cg = new();

        endfunction


        function void write(dma_copy_cfg t);

            int unsigned scenario;

            scenario = 0;

            if (({20'd0, t.src[11:0]} +
                t.words * 4) > 4096)

                scenario |= 1;

            if (({20'd0, t.dst[11:0]} +
                t.words * 4) > 4096)

                scenario |= 2;

            cg.sample(

                scenario,

                t.limit,

                t.words

            );

            samples++;

        endfunction


        function real get_coverage();

            return cg.get_inst_coverage();

        endfunction


        function void report_phase(uvm_phase phase);

            super.report_phase(phase);

            `uvm_info("COVERAGE", $sformatf(

                "UVM FUNCTIONAL COVERAGE: %0.2f%%",

                get_coverage()), UVM_NONE)

            `uvm_info("COVERAGE", $sformatf(

                "VERIFIED COVERAGE SAMPLES: %0d",

                samples), UVM_NONE)

        endfunction

    endclass


    //================================================
    // Randomized system test
    //================================================

    class dma_random_uvm_test extends dma_system_test;

        `uvm_component_utils(dma_random_uvm_test)

        dma_copy_coverage cov;

        uvm_analysis_port #(dma_copy_cfg) completed_ap;

        bit [15:0] seen [0:3];


        function new(string name, uvm_component parent);

            super.new(name, parent);

            completed_ap = new("completed_ap", this);

        endfunction


        function void build_phase(uvm_phase phase);

            super.build_phase(phase);

            cov = dma_copy_coverage::type_id::create(

                "cov", this

            );

        endfunction


        function void connect_phase(uvm_phase phase);

            super.connect_phase(phase);

            completed_ap.connect(cov.analysis_export);

        endfunction


        task run_verified_copy(dma_copy_cfg cfg);

            dma_copy_seq seq;

            int unsigned scenario;

            // Prepare the independent reference model

            env.sb.prepare(cfg);

            // Execute DMA transfer

            seq = dma_copy_seq::type_id::create("copy_seq");

            seq.cfg = cfg;

            seq.vif = env.sb.vif;

            seq.start(env.agent.seqr);

            // Verify actual memory contents

            env.sb.check_memory();

            // Publish only after successful checking

            completed_ap.write(cfg);

            scenario = 0;

            if (({20'd0, cfg.src[11:0]} +
                cfg.words*4) > 4096)

                scenario |= 1;

            if (({20'd0, cfg.dst[11:0]} +
                cfg.words*4) > 4096)

                scenario |= 2;

            seen[scenario][cfg.limit-1] = 1'b1;

        endtask


        task closure_copy(int unsigned words);

            dma_copy_cfg cfg;

            cfg = dma_copy_cfg::type_id::create("closure");

            cfg.src = 32'h00004000;

            cfg.dst = 32'h0000D000;

            cfg.words = words;

            cfg.limit = 16;

            cfg.pattern = 32'hABCD0000;

            run_verified_copy(cfg);

        endtask


        task run_phase(uvm_phase phase);

            dma_random_copy_cfg cfg;

            int unsigned target_mode;
            int unsigned target_limit;

            int total_combinations;

            int rounds;

            phase.raise_objection(this);

            wait (env.sb.vif.rst_n === 1'b1);

            rounds = 1;

            void'($value$plusargs(

                "UVM_DMA_ROUNDS=%d", rounds

            ));

            if ((rounds < 1) || (rounds > 16))

                `uvm_fatal("TEST", "Invalid random rounds")

            foreach (seen[i])
                seen[i] = '0;


            for (int r = 0; r < rounds; r++) begin

                for (int i = 0; i < 64; i++) begin

                    target_mode = i / 16;

                    target_limit = (i % 16) + 1;

                    cfg = dma_random_copy_cfg::type_id::create(

                        $sformatf("random_cfg_%0d_%0d", r, i)

                    );

                    if (!cfg.randomize() with {

                        mode == local::target_mode;

                        random_limit == local::target_limit;

                    })

                        `uvm_fatal("RANDOM", "Randomization failed")


                    run_verified_copy(cfg);

                end

            end


            // Explicitly exercise all length categories.

            closure_copy(1);

            closure_copy(4);

            closure_copy(8);

            closure_copy(32);


            total_combinations = 0;

            foreach (seen[i])

                total_combinations += $countones(seen[i]);


            if (total_combinations != 64)

                `uvm_fatal("TEST", "Missing scenario combinations")


            if (env.sb.copies_checked != 64*rounds + 4)

                `uvm_fatal("TEST", "Incorrect copy count")


            if (cov.samples != env.sb.copies_checked)

                `uvm_fatal("TEST", "Coverage sample count mismatch")


            `uvm_info("TEST", $sformatf(

                "UVM RANDOM COPIES PASSED: %0d",

                env.sb.copies_checked), UVM_NONE)


            `uvm_info("TEST", $sformatf(

                "UVM SCENARIO COVERAGE: %0d/64",

                total_combinations), UVM_NONE)


            `uvm_info("TEST", $sformatf(

                "UVM DESTINATION WORDS CHECKED: %0d",

                env.sb.words_checked), UVM_NONE)


            `uvm_info("TEST",

                "UVM CONSTRAINED RANDOM VERIFICATION PASSED",

                UVM_NONE)


            phase.drop_objection(this);

        endtask

    endclass

endpackage


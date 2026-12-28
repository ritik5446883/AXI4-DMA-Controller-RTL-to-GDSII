`timescale 1ns/1ps

package dma_fault_uvm_pkg;

    import uvm_pkg::*;
    import dma_uvm_pkg::*;
    import dma_system_uvm_pkg::*;

    `include "uvm_macros.svh"


    class dma_uvm_fault_cfg extends dma_copy_cfg;

        `uvm_object_utils(dma_uvm_fault_cfg)

        rand bit fault_kind;
        rand bit later_burst;

        rand int unsigned random_words;
        rand int unsigned random_limit;

        rand int unsigned fail_word;

        rand int unsigned src_offset;
        rand int unsigned dst_offset;

        rand bit [31:0] random_pattern;

        constraint valid_fault {

            random_words inside {[1:32]};

            random_limit inside {[1:16]};

            if (random_limit == 1)
                random_words <= 16;

            fail_word < random_words;

            if (later_burst) {

                random_words > random_limit;

                fail_word >= random_limit;

            } else {

                fail_word < random_limit;

            }

            src_offset inside {[0:127]};

            dst_offset inside {[0:127]};

        }


        function new(string name = "dma_uvm_fault_cfg");

            super.new(name);

        endfunction


        function void post_randomize();

            src = 32'h00005000 + src_offset*4;

            dst = 32'h0000D000 + dst_offset*4;

            words = random_words;

            limit = random_limit;

            pattern = random_pattern;

        endfunction

    endclass



    // Extend the verified system-level scoreboard.

    class dma_fault_scoreboard
        extends dma_system_scoreboard;

        `uvm_component_utils(dma_fault_scoreboard)

        virtual dma_fault_if fault_vif;

        dma_uvm_fault_cfg fault_cfg;

        bit fault_mode;

        int failed_burst;

        int committed_words;

        int expected_rb;
        int expected_wb;

        int expected_rd_bursts;
        int expected_wr_bursts;

        int fault_checked = 0;
        int fault_words_checked = 0;


        function new(string name, uvm_component parent);

            super.new(name, parent);

        endfunction


        function void build_phase(uvm_phase phase);

            super.build_phase(phase);

            if (!uvm_config_db#(virtual dma_fault_if)::get(

                this, "", "fault_vif", fault_vif))

                `uvm_fatal("NOVIF", "Fault interface missing")

        endfunction


        task prepare_fault(dma_uvm_fault_cfg description);

            fault_cfg = description;

            fault_mode = 1;

            fault_vif.rd_error_enable = 0;

            fault_vif.wr_error_enable = 0;

            super.prepare(description);

            failed_burst = fault_cfg.fail_word /
                           fault_cfg.limit;

            committed_words = failed_burst *
                              fault_cfg.limit;

            expected_rb = committed_words +
                          fault_cfg.limit;

            if (expected_rb > fault_cfg.words)

                expected_rb = fault_cfg.words;

            expected_rd_bursts = failed_burst + 1;


            if (fault_cfg.fault_kind == 0) begin

                expected_wr_bursts = failed_burst;

                expected_wb = committed_words;

                fault_vif.rd_error_addr =
                    fault_cfg.src + fault_cfg.fail_word*4;

                fault_vif.rd_error_enable = 1;

            end else begin

                expected_wr_bursts = failed_burst + 1;

                expected_wb = expected_rb;

                fault_vif.wr_error_addr =
                    fault_cfg.dst + committed_words*4;

                fault_vif.wr_error_enable = 1;

            end

        endtask


        function void write(dma_bus_item t);

            logic [1:0] expected_resp;

            dma_bus_item checked_response;

            if (!fault_mode) begin

                super.write(t);

                return;

            end


            case (t.kind)

                EV_AR: begin

                    if (ar_count >= expected_rd_bursts)

                        `uvm_fatal("FAULT_SB",
                            "Unexpected read burst after failure")

                    super.write(t);

                end


                EV_R: begin

                    if (r_words >= expected_rb)

                        `uvm_fatal("FAULT_SB",
                            "Unexpected read data after failure")

                    expected_resp = 2'b00;

                    if ((fault_cfg.fault_kind == 0) &&

                        (r_words == fault_cfg.fail_word))

                        expected_resp = 2'b10;

                    if (t.resp !== expected_resp)

                        `uvm_fatal("FAULT_SB",
                            "RRESP injection mismatch")

                    // The real response was checked above.
                    // Reuse the positive scoreboard for
                    // data, ID and RLAST verification.

                    checked_response = new("checked_r");

                    checked_response.kind = t.kind;

                    checked_response.data = t.data;

                    checked_response.id = t.id;

                    checked_response.last = t.last;

                    checked_response.resp = 0;

                    super.write(checked_response);

                end


                EV_AW: begin

                    if (aw_count >= expected_wr_bursts)

                        `uvm_fatal("FAULT_SB",
                            "Unexpected destination burst")

                    super.write(t);

                end


                EV_W: begin

                    if (w_words >= expected_wb)

                        `uvm_fatal("FAULT_SB",
                            "Unexpected write data")

                    super.write(t);

                end


                EV_B: begin

                    if (b_count >= expected_wr_bursts)

                        `uvm_fatal("FAULT_SB",
                            "Unexpected write response")

                    expected_resp = 2'b00;

                    if ((fault_cfg.fault_kind == 1) &&

                        (b_count == failed_burst))

                        expected_resp = 2'b10;

                    if (t.resp !== expected_resp)

                        `uvm_fatal("FAULT_SB",
                            "BRESP injection mismatch")

                    checked_response = new("checked_b");

                    checked_response.kind = t.kind;

                    checked_response.id = t.id;

                    checked_response.resp = 0;

                    super.write(checked_response);

                end

            endcase

        endfunction


        task check_fault_memory();

            logic [31:0] actual;

            logic [31:0] expected_data;

            fault_vif.rd_error_enable = 0;

            fault_vif.wr_error_enable = 0;


            if ((ar_count != expected_rd_bursts) ||

                (aw_count != expected_wr_bursts) ||

                (b_count != expected_wr_bursts) ||

                (r_words != expected_rb) ||

                (w_words != expected_wb))

                `uvm_fatal("FAULT_SB",
                    "Transfer count mismatch after error")


            for (int i = 0; i < fault_cfg.words; i++) begin

                vif.read_word(

                    fault_cfg.dst + i*4,

                    actual

                );

                expected_data = (i < expected_wb) ?

                    fault_cfg.pattern + i :

                    32'hA5A5A5A5;

                if (actual !== expected_data)

                    `uvm_fatal("FAULT_SB",
                        "Destination memory mismatch")

                vif.read_word(

                    fault_cfg.src + i*4,

                    actual

                );

                if (actual !== fault_cfg.pattern + i)

                    `uvm_fatal("FAULT_SB",
                        "Source memory corrupted")

                fault_words_checked++;

            end


            vif.read_word(fault_cfg.dst-4, actual);

            if (actual !== 32'hA5A5A5A5)

                `uvm_fatal("FAULT_SB",
                    "Lower guard word corrupted")

            vif.read_word(

                fault_cfg.dst + fault_cfg.words*4,

                actual

            );

            if (actual !== 32'hA5A5A5A5)

                `uvm_fatal("FAULT_SB",
                    "Upper guard word corrupted")

            active = 0;

            fault_checked++;

            `uvm_info("FAULT_SB", $sformatf(

                "FAULT PASS kind=%0d burst=%0d bytes_done=%0d",

                fault_cfg.fault_kind,

                failed_burst,

                committed_words*4), UVM_LOW)

        endtask


        task prepare_recovery(dma_copy_cfg description);

            fault_mode = 0;

            fault_vif.rd_error_enable = 0;

            fault_vif.wr_error_enable = 0;

            super.prepare(description);

        endtask

    endclass



    class dma_fault_seq extends axil_smoke_seq;

        `uvm_object_utils(dma_fault_seq)

        dma_uvm_fault_cfg cfg;

        virtual dma_system_if vif;

        function new(string name = "dma_fault_seq");

            super.new(name);

        endfunction


        task body();

            int committed_words;

            logic [31:0] expected_code;

            committed_words =

                (cfg.fail_word / cfg.limit) * cfg.limit;

            expected_code = cfg.fault_kind ? 9 : 5;


            check_write('h08, cfg.src);

            check_write('h0C, cfg.dst);

            check_write('h10, cfg.words*4);

            check_write('h14, cfg.limit);

            check_write('h18, 3);

            check_write('h00, 1);


            for (int i = 0;

                 i < 20000 && vif.irq !== 1'b1;

                 i++)

                @(posedge vif.clk);


            if (vif.irq !== 1'b1)

                `uvm_fatal("FAULT_SEQ",
                    "Error interrupt timeout")


            check_read('h04, 4);

            check_read('h1C, committed_words*4);

            check_read('h20, expected_code);

            // Clear sticky ERROR.

            check_write('h04, 4);

            check_read('h04, 0);

            check_read('h20, 0);

            if (vif.irq !== 1'b0)

                `uvm_fatal("FAULT_SEQ",
                    "Error IRQ did not clear")

        endtask

    endclass


    // Error functional coverage subscriber

    class dma_uvm_fault_cov
        extends uvm_subscriber #(dma_uvm_fault_cfg);

        `uvm_component_utils(dma_uvm_fault_cov)

        int samples = 0;


        covergroup cg with function sample(

            bit kind,

            bit later

        );

            option.per_instance = 1;

            cp_kind: coverpoint kind {

                bins read_error = {0};

                bins write_error = {1};

            }

            cp_position: coverpoint later {

                bins first_burst = {0};

                bins later_burst = {1};

            }

            fault_cross: cross cp_kind, cp_position;

        endgroup


        function new(string name, uvm_component parent);

            super.new(name, parent);

            cg = new();

        endfunction


        function void write(dma_uvm_fault_cfg t);

            cg.sample(

                t.fault_kind,

                (t.fail_word >= t.limit)

            );

            samples++;

        endfunction


        function void report_phase(uvm_phase phase);

            super.report_phase(phase);

            `uvm_info("FAULT_COV", $sformatf(

                "UVM FAULT FUNCTIONAL COVERAGE: %0.2f%%",

                cg.get_inst_coverage()), UVM_NONE)

            `uvm_info("FAULT_COV", $sformatf(

                "FAULT COVERAGE SAMPLES: %0d",

                samples), UVM_NONE)

        endfunction

    endclass



    class dma_fault_env extends uvm_env;

        `uvm_component_utils(dma_fault_env)

        axil_agent agent;

        dma_bus_monitor mon;

        dma_fault_scoreboard sb;


        function new(string name, uvm_component parent);

            super.new(name, parent);

        endfunction


        function void build_phase(uvm_phase phase);

            super.build_phase(phase);

            agent = axil_agent::type_id::create(

                "agent", this

            );

            mon = dma_bus_monitor::type_id::create(

                "mon", this

            );

            sb = dma_fault_scoreboard::type_id::create(

                "sb", this

            );

        endfunction


        function void connect_phase(uvm_phase phase);

            super.connect_phase(phase);

            mon.ap.connect(sb.analysis_export);

        endfunction

    endclass



    class dma_uvm_fault_test extends uvm_test;

        `uvm_component_utils(dma_uvm_fault_test)

        dma_fault_env env;

        dma_uvm_fault_cov cov;

        uvm_analysis_port #(dma_uvm_fault_cfg) completed_ap;


        function new(string name, uvm_component parent);

            super.new(name, parent);

            completed_ap = new("completed_ap", this);

        endfunction


        function void build_phase(uvm_phase phase);

            super.build_phase(phase);

            env = dma_fault_env::type_id::create(

                "env", this

            );

            cov = dma_uvm_fault_cov::type_id::create(

                "cov", this

            );

        endfunction


        function void connect_phase(uvm_phase phase);

            super.connect_phase(phase);

            completed_ap.connect(cov.analysis_export);

        endfunction


        task run_phase(uvm_phase phase);

            dma_uvm_fault_cfg cfg;

            dma_fault_seq seq;

            dma_copy_cfg recovery_cfg;

            dma_copy_seq recovery_seq;

            bit target_kind;

            bit target_later;

            phase.raise_objection(this);

            wait (env.sb.vif.rst_n === 1'b1);


            for (int i = 0; i < 32; i++) begin

                target_kind = i / 16;

                target_later = (i / 8) % 2;

                cfg = dma_uvm_fault_cfg::type_id::create(

                    $sformatf("fault_cfg_%0d", i)

                );

                if (!cfg.randomize() with {

                    fault_kind == local::target_kind;

                    later_burst == local::target_later;

                })

                    `uvm_fatal("RANDOM",
                        "Fault randomization failed")


                env.sb.prepare_fault(cfg);

                seq = dma_fault_seq::type_id::create("seq");

                seq.cfg = cfg;

                seq.vif = env.sb.vif;

                seq.start(env.agent.seqr);

                env.sb.check_fault_memory();

                completed_ap.write(cfg);

            end


            // Successful recovery after injected errors.

            recovery_cfg = dma_copy_cfg::type_id::create(

                "recovery_cfg"

            );

            recovery_cfg.src = 32'h00006000;

            recovery_cfg.dst = 32'h0000E000;

            recovery_cfg.words = 16;

            recovery_cfg.limit = 16;

            recovery_cfg.pattern = 32'h12340000;


            env.sb.prepare_recovery(recovery_cfg);

            recovery_seq = dma_copy_seq::type_id::create(

                "recovery_seq"

            );

            recovery_seq.cfg = recovery_cfg;

            recovery_seq.vif = env.sb.vif;

            recovery_seq.start(env.agent.seqr);

            env.sb.check_memory();


            if (env.sb.fault_checked != 32 ||

                env.sb.copies_checked != 1 ||

                cov.samples != 32)

                `uvm_fatal("TEST", "Fault test count mismatch")


            `uvm_info("TEST", $sformatf(

                "UVM FAULT TESTS PASSED: %0d",

                env.sb.fault_checked), UVM_NONE)


            `uvm_info("TEST", $sformatf(

                "FAULT DESTINATION WORDS CHECKED: %0d",

                env.sb.fault_words_checked), UVM_NONE)


            `uvm_info("TEST",

                "UVM POST-ERROR RECOVERY PASSED",

                UVM_NONE)


            `uvm_info("TEST",

                "UVM ERROR VERIFICATION PASSED",

                UVM_NONE)


            phase.drop_objection(this);

        endtask

    endclass

endpackage


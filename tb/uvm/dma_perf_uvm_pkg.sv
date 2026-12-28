`timescale 1ns/1ps

package dma_perf_uvm_pkg;

    import uvm_pkg::*;
    import dma_uvm_pkg::*;
    import dma_system_uvm_pkg::*;

    `include "uvm_macros.svh"


    // Extend the verified scoreboard.

    class dma_perf_scoreboard
        extends dma_system_scoreboard;

        `uvm_component_utils(dma_perf_scoreboard)

        realtime first_ar_ns;

        realtime last_b_ns;

        bit seen_ar;

        bit seen_b;


        function new(string name, uvm_component parent);

            super.new(name, parent);

        endfunction


        function void clear_timing();

            first_ar_ns = 0;

            last_b_ns = 0;

            seen_ar = 0;

            seen_b = 0;

        endfunction


        function void write(dma_bus_item t);

            super.write(t);

            if ((t.kind == EV_AR) && !seen_ar) begin

                first_ar_ns = $realtime;

                seen_ar = 1;

            end

            if (t.kind == EV_B) begin

                last_b_ns = $realtime;

                seen_b = 1;

            end

        endfunction

    endclass



    // DMA sequence with request-to-interrupt timing.

    class dma_perf_seq extends dma_copy_seq;

        `uvm_object_utils(dma_perf_seq)

        realtime start_request_ns;

        realtime interrupt_ns;


        function new(string name = "dma_perf_seq");

            super.new(name);

        endfunction


        task body();

            check_write('h08, cfg.src);

            check_write('h0C, cfg.dst);

            check_write('h10, cfg.words*4);

            check_write('h14, cfg.limit);

            check_write('h18, 3);


            start_request_ns = $realtime;

            check_write('h00, 1);


            for (int i = 0;

                 i < 2000000 && vif.irq !== 1'b1;

                 i++)

                @(posedge vif.clk);


            if (vif.irq !== 1'b1)

                `uvm_fatal("PERF", "DMA performance test timeout")


            interrupt_ns = $realtime;


            check_read('h04, 2);

            check_read('h1C, cfg.words*4);

            check_read('h20, 0);

            check_write('h04, 2);

            check_read('h04, 0);

            if (vif.irq !== 1'b0)

                `uvm_fatal("PERF", "Interrupt did not clear")

        endtask

    endclass



    // Performance benchmark test

    class dma_perf_test extends dma_system_test;

        `uvm_component_utils(dma_perf_test)

        dma_perf_scoreboard perf;

        int fd;

        localparam real CLK_NS = 10.0;


        function new(string name, uvm_component parent);

            super.new(name, parent);

        endfunction


        function void build_phase(uvm_phase phase);

            dma_system_scoreboard::type_id::set_type_override(

                dma_perf_scoreboard::get_type()

            );

            super.build_phase(phase);

        endfunction


        task run_benchmark(

            string scenario,

            logic [31:0] src,

            logic [31:0] dst,

            int bytes,

            int max_burst

        );

            dma_copy_cfg cfg;

            dma_perf_seq seq;

            int data_cycles;

            real latency_ns;

            real throughput_mb_s;

            real efficiency_pct;


            cfg = dma_copy_cfg::type_id::create("perf_cfg");

            cfg.src = src;

            cfg.dst = dst;

            cfg.words = bytes / 4;

            cfg.limit = max_burst;

            cfg.pattern = 32'h13570000;


            perf.clear_timing();

            env.sb.prepare(cfg);


            seq = dma_perf_seq::type_id::create("perf_seq");

            seq.cfg = cfg;

            seq.vif = perf.vif;

            seq.start(env.agent.seqr);


            env.sb.check_memory();


            if (!perf.seen_ar || !perf.seen_b)

                `uvm_fatal("PERF", "Missing timing observations")


            // Inclusive cycles from first AR handshake
            // through final B handshake.

            data_cycles = int'(

                (perf.last_b_ns - perf.first_ar_ns)
                / CLK_NS

            ) + 1;


            latency_ns = seq.interrupt_ns -

                         seq.start_request_ns;


            throughput_mb_s =

                real'(bytes) * 1000.0 /

                (data_cycles * CLK_NS);


            // Efficiency relative to the ideal sequential
            // read/write copy limit of 200 MB/s at 100 MHz.

            efficiency_pct =

                throughput_mb_s / 200.0 * 100.0;


            $fdisplay(fd,

                "%s,%0d,%0d,%0d,%0d,%0.1f,%0.3f,%0.2f",

                scenario,

                bytes,

                max_burst,

                perf.ar_count,

                data_cycles,

                latency_ns,

                throughput_mb_s,

                efficiency_pct

            );


            `uvm_info("PERF", $sformatf(

                "bytes=%0d burst=%0d cycles=%0d rate=%0.3f MB/s efficiency=%0.2f%%",

                bytes,

                max_burst,

                data_cycles,

                throughput_mb_s,

                efficiency_pct), UVM_NONE)

        endtask


        task run_phase(uvm_phase phase);

            int lengths[4] = '{64, 256, 1024, 4096};

            int limits[4] = '{1, 4, 8, 16};


            phase.raise_objection(this);


            if (!$cast(perf, env.sb))

                `uvm_fatal("PERF", "Scoreboard override failed")


            wait (perf.vif.rst_n === 1'b1);


            fd = $fopen("dma_performance.csv", "w");

            if (fd == 0)

                `uvm_fatal("PERF", "Cannot create CSV")


            $fdisplay(fd,

                "scenario,bytes,max_burst,bursts,data_cycles,request_to_irq_ns,throughput_MBps,efficiency_pct"

            );


            foreach (lengths[i]) begin

                foreach (limits[j]) begin

                    run_benchmark(

                        "aligned",

                        32'h00001000,

                        32'h00009000,

                        lengths[i],

                        limits[j]

                    );

                end

            end


            run_benchmark(

                "boundary_crossing",

                32'h00001FF0,

                32'h00009FF8,

                1024,

                16

            );


            $fclose(fd);


            if (perf.copies_checked != 17)

                `uvm_fatal("PERF", "Incorrect benchmark count")


            `uvm_info("PERF",

                "DMA PERFORMANCE BENCHMARKS PASSED: 17",

                UVM_NONE)


            phase.drop_objection(this);

        endtask

    endclass

endpackage

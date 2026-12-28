`timescale 1ns/1ps

package dma_system_uvm_pkg;

    import uvm_pkg::*;
    import dma_uvm_pkg::*;

    `include "uvm_macros.svh"


    // DMA transfer descriptor

    class dma_copy_cfg extends uvm_object;

        `uvm_object_utils(dma_copy_cfg)

        logic [31:0] src;
        logic [31:0] dst;
        logic [31:0] pattern;

        int unsigned words;
        int unsigned limit;

        function new(string name = "dma_copy_cfg");
            super.new(name);
        endfunction

    endclass


    typedef enum {

        EV_AR,
        EV_R,
        EV_AW,
        EV_W,
        EV_B

    } dma_event_kind;


    class dma_bus_item extends uvm_sequence_item;

        `uvm_object_utils(dma_bus_item)

        dma_event_kind kind;

        logic [31:0] addr;
        logic [31:0] data;

        logic [7:0] len;

        logic [3:0] id;
        logic [3:0] strb;

        logic [1:0] resp;

        logic last;

        function new(string name = "dma_bus_item");
            super.new(name);
        endfunction

    endclass


    // Passive AXI4 monitor

    class dma_bus_monitor extends uvm_monitor;

        `uvm_component_utils(dma_bus_monitor)

        virtual dma_system_if vif;

        uvm_analysis_port #(dma_bus_item) ap;

        function new(string name, uvm_component parent);

            super.new(name, parent);

            ap = new("ap", this);

        endfunction


        function void build_phase(uvm_phase phase);

            super.build_phase(phase);

            if (!uvm_config_db#(virtual dma_system_if)::get(

                this, "", "sys_vif", vif))

                `uvm_fatal("NOVIF", "DMA system interface missing")

        endfunction


        task run_phase(uvm_phase phase);

            dma_bus_item tr;

            forever begin

                @(posedge vif.clk);

                if (!vif.rst_n)
                    continue;

                if (vif.arvalid && vif.arready) begin

                    tr = dma_bus_item::type_id::create("ar");

                    tr.kind = EV_AR;
                    tr.addr = vif.araddr;
                    tr.len = vif.arlen;

                    ap.write(tr);

                end

                if (vif.rvalid && vif.rready) begin

                    tr = dma_bus_item::type_id::create("r");

                    tr.kind = EV_R;
                    tr.data = vif.rdata;
                    tr.id = vif.rid;
                    tr.resp = vif.rresp;
                    tr.last = vif.rlast;

                    ap.write(tr);

                end

                if (vif.awvalid && vif.awready) begin

                    tr = dma_bus_item::type_id::create("aw");

                    tr.kind = EV_AW;
                    tr.addr = vif.awaddr;
                    tr.len = vif.awlen;

                    ap.write(tr);

                end

                if (vif.wvalid && vif.wready) begin

                    tr = dma_bus_item::type_id::create("w");

                    tr.kind = EV_W;
                    tr.data = vif.wdata;
                    tr.strb = vif.wstrb;
                    tr.last = vif.wlast;

                    ap.write(tr);

                end

                if (vif.bvalid && vif.bready) begin

                    tr = dma_bus_item::type_id::create("b");

                    tr.kind = EV_B;
                    tr.id = vif.bid;
                    tr.resp = vif.bresp;

                    ap.write(tr);

                end

            end

        endtask

    endclass



    typedef struct packed {

        logic [31:0] src;
        logic [31:0] dst;
        int unsigned beats;

    } expected_burst_t;


    class dma_system_scoreboard
        extends uvm_subscriber #(dma_bus_item);

        `uvm_component_utils(dma_system_scoreboard)

        virtual dma_system_if vif;

        dma_copy_cfg cfg;

        expected_burst_t plan[$];

        bit active;

        int ar_count;
        int aw_count;
        int b_count;

        int r_words;
        int w_words;

        int r_burst;
        int w_burst;

        int r_pos;
        int w_pos;

        int copies_checked = 0;
        int words_checked = 0;

        localparam logic [31:0] SENTINEL = 32'hA5A5A5A5;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction


        function void build_phase(uvm_phase phase);

            super.build_phase(phase);

            if (!uvm_config_db#(virtual dma_system_if)::get(

                this, "", "sys_vif", vif))

                `uvm_fatal("NOVIF", "Scoreboard interface missing")

        endfunction


        task prepare(dma_copy_cfg description);

            expected_burst_t p;

            logic [31:0] sa;
            logic [31:0] da;

            cfg = description;

            active = 0;

            plan.delete();

            ar_count = 0;
            aw_count = 0;
            b_count = 0;

            r_words = 0;
            w_words = 0;

            r_burst = 0;
            w_burst = 0;

            r_pos = 0;
            w_pos = 0;

            p.beats = 0;

            // Independent per-word burst prediction

            for (int i = 0; i < cfg.words; i++) begin

                sa = cfg.src + i*4;
                da = cfg.dst + i*4;

                if ((i == 0) ||
                    (p.beats == cfg.limit) ||
                    (sa[11:0] == 0) ||
                    (da[11:0] == 0)) begin

                    if (i != 0)
                        plan.push_back(p);

                    p.src = sa;
                    p.dst = da;
                    p.beats = 0;

                end

                p.beats++;

                vif.write_word(sa, cfg.pattern + i);

                vif.write_word(da, SENTINEL);

            end

            plan.push_back(p);

            // Guard words surrounding destination.

            vif.write_word(cfg.dst - 4, SENTINEL);

            vif.write_word(
                cfg.dst + cfg.words*4, SENTINEL);

            active = 1;

        endtask


        function void write(dma_bus_item t);

            if (!active)

                `uvm_fatal("SB", "Unexpected AXI transaction")

            case (t.kind)

                EV_AR: begin

                    if (ar_count >= plan.size())

                        `uvm_fatal("SB", "Unexpected AR burst")

                    if ((t.addr !== plan[ar_count].src) ||

                        ({24'd0,t.len} !==
                         plan[ar_count].beats-1))

                        `uvm_fatal("SB", "Read burst mismatch")

                    ar_count++;

                end


                EV_R: begin

                    if (r_burst >= plan.size())

                        `uvm_fatal("SB", "Unexpected read beat")

                    if ((t.data !== cfg.pattern + r_words) ||

                        (t.id !== 4'd0) ||

                        (t.resp !== 2'b00) ||

                        (t.last !==
                            (r_pos == plan[r_burst].beats-1)))

                        `uvm_fatal("SB", "Read data mismatch")

                    r_words++;

                    r_pos++;

                    if (t.last) begin

                        r_burst++;
                        r_pos = 0;

                    end

                end


                EV_AW: begin

                    if (aw_count >= plan.size())

                        `uvm_fatal("SB", "Unexpected AW burst")

                    if ((t.addr !== plan[aw_count].dst) ||

                        ({24'd0,t.len} !==
                         plan[aw_count].beats-1))

                        `uvm_fatal("SB", "Write burst mismatch")

                    aw_count++;

                end


                EV_W: begin

                    if (w_burst >= plan.size())

                        `uvm_fatal("SB", "Unexpected write beat")

                    if ((t.data !== cfg.pattern + w_words) ||

                        (t.strb !== 4'hF) ||

                        (t.last !==
                            (w_pos == plan[w_burst].beats-1)))

                        `uvm_fatal("SB", "Write data mismatch")

                    w_words++;

                    w_pos++;

                    if (t.last) begin

                        w_burst++;
                        w_pos = 0;

                    end

                end


                EV_B: begin

                    if ((t.resp !== 2'b00) ||
                        (t.id !== 4'd0) ||
                        (b_count >= plan.size()))

                        `uvm_fatal("SB", "Write response mismatch")

                    b_count++;

                end

            endcase

        endfunction


        task check_memory();

            logic [31:0] actual;

            if ((ar_count != plan.size()) ||
                (aw_count != plan.size()) ||
                (b_count != plan.size()) ||
                (r_words != cfg.words) ||
                (w_words != cfg.words))

                `uvm_fatal("SB", "Final transfer count mismatch")

            for (int i = 0; i < cfg.words; i++) begin

                vif.read_word(
                    cfg.dst + i*4, actual);

                if (actual !== cfg.pattern + i)

                    `uvm_fatal("SB", $sformatf(
                        "Destination mismatch at word %0d", i))

                vif.read_word(
                    cfg.src + i*4, actual);

                if (actual !== cfg.pattern + i)

                    `uvm_fatal("SB", "Source memory modified")

                words_checked++;

            end

            vif.read_word(cfg.dst - 4, actual);

            if (actual !== SENTINEL)

                `uvm_fatal("SB", "Lower guard word modified")

            vif.read_word(
                cfg.dst + cfg.words*4, actual);

            if (actual !== SENTINEL)

                `uvm_fatal("SB", "Upper guard word modified")

            active = 0;

            copies_checked++;

            `uvm_info("DMA_SB", $sformatf(

                "COPY PASS src=%08h dst=%08h bytes=%0d bursts=%0d",

                cfg.src, cfg.dst, cfg.words*4, plan.size()),

                UVM_LOW)

        endtask

    endclass



    class dma_copy_seq extends axil_smoke_seq;

        `uvm_object_utils(dma_copy_seq)

        dma_copy_cfg cfg;

        virtual dma_system_if vif;

        function new(string name = "dma_copy_seq");
            super.new(name);
        endfunction


        task body();

            check_write('h08, cfg.src);

            check_write('h0C, cfg.dst);

            check_write('h10, cfg.words*4);

            check_write('h14, cfg.limit);

            check_write('h18, 3);

            // START DMA

            check_write('h00, 1);

            for (int i = 0;
                 i < 20000 && vif.irq !== 1'b1;
                 i++)

                @(posedge vif.clk);

            if (vif.irq !== 1'b1)

                `uvm_fatal("TIMEOUT", "DMA interrupt timeout")

            check_read('h04, 2);

            check_read('h1C, cfg.words*4);

            check_read('h20, 0);

            // Clear DONE interrupt

            check_write('h04, 2);

            check_read('h04, 0);

            if (vif.irq !== 1'b0)

                `uvm_fatal("IRQ", "Interrupt did not clear")

        endtask

    endclass


    class dma_system_env extends uvm_env;

        `uvm_component_utils(dma_system_env)

        axil_agent agent;

        dma_bus_monitor mon;

        dma_system_scoreboard sb;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction


        function void build_phase(uvm_phase phase);

            super.build_phase(phase);

            agent = axil_agent::type_id::create(
                "agent", this);

            mon = dma_bus_monitor::type_id::create(
                "mon", this);

            sb = dma_system_scoreboard::type_id::create(
                "sb", this);

        endfunction


        function void connect_phase(uvm_phase phase);

            super.connect_phase(phase);

            mon.ap.connect(sb.analysis_export);

        endfunction

    endclass


    class dma_system_test extends uvm_test;

        `uvm_component_utils(dma_system_test)

        dma_system_env env;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction


        function void build_phase(uvm_phase phase);

            super.build_phase(phase);

            env = dma_system_env::type_id::create(
                "env", this);

        endfunction


        task run_copy(

            logic [31:0] src,
            logic [31:0] dst,

            int words,
            int limit,

            logic [31:0] pattern

        );

            dma_copy_cfg cfg;

            dma_copy_seq seq;

            cfg = dma_copy_cfg::type_id::create("cfg");

            cfg.src = src;
            cfg.dst = dst;

            cfg.words = words;
            cfg.limit = limit;

            cfg.pattern = pattern;

            env.sb.prepare(cfg);

            seq = dma_copy_seq::type_id::create("seq");

            seq.cfg = cfg;
            seq.vif = env.sb.vif;

            seq.start(env.agent.seqr);

            env.sb.check_memory();

        endtask


        task run_phase(uvm_phase phase);

            phase.raise_objection(this);

            wait (env.sb.vif.rst_n === 1'b1);

            // Multi-burst
            run_copy('h1000, 'h2000,
                     64, 16, 'h11110000);

            // Short final burst
            run_copy('h3000, 'h4000,
                     5, 4, 'h22220000);

            // Both 4 KB boundaries
            run_copy('h0FF0, 'h2FF8,
                     10, 16, 'h33330000);

            // Source boundary only
            run_copy('h5FF8, 'h7000,
                     8, 8, 'h44440000);

            // Destination boundary only
            run_copy('h6000, 'h8FF8,
                     8, 8, 'h55550000);

            // Single beat
            run_copy('h9000, 'hA000,
                     1, 1, 'h66660000);


            if ((env.sb.copies_checked != 6) ||
                (env.sb.words_checked != 96))

                `uvm_fatal("TEST", "System test count mismatch")


            `uvm_info("TEST", $sformatf(

                "UVM DMA COPIES PASSED: %0d",

                env.sb.copies_checked), UVM_NONE)

            `uvm_info("TEST", $sformatf(

                "UVM DESTINATION WORDS CHECKED: %0d",

                env.sb.words_checked), UVM_NONE)

            `uvm_info("TEST",

                "UVM DMA SYSTEM VERIFICATION PASSED",

                UVM_NONE)

            phase.drop_objection(this);

        endtask

    endclass

endpackage

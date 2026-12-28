`timescale 1ns/1ps

package dma_uvm_pkg;

    import uvm_pkg::*;

    `include "uvm_macros.svh"


    //================================================
    // AXI-Lite transaction
    //================================================

    class axil_item extends uvm_sequence_item;

        rand bit is_write;

        rand logic [31:0] addr;
        rand logic [31:0] data;
        rand logic [3:0]  strb;

        rand int unsigned aw_delay;
        rand int unsigned w_delay;

        logic [31:0] rdata;
        logic [1:0]  resp;

        `uvm_object_utils(axil_item)

        function new(string name = "axil_item");
            super.new(name);
        endfunction

    endclass


    //================================================
    // AXI-Lite driver
    //================================================

    class axil_driver extends uvm_driver #(axil_item);

        `uvm_component_utils(axil_driver)

        virtual axi_lite_if vif;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);

            super.build_phase(phase);

            if (!uvm_config_db#(virtual axi_lite_if)::get(
                this, "", "vif", vif))

                `uvm_fatal("NOVIF", "AXI-Lite interface missing")

        endfunction


        task drive_write(axil_item tr);

            // AW and W channels operate independently.

            fork

                begin

                    repeat (tr.aw_delay)
                        @(negedge vif.clk);

                    @(negedge vif.clk);

                    vif.awaddr  = tr.addr;
                    vif.awvalid = 1;

                    do begin
                        @(posedge vif.clk);
                    end while (vif.awready !== 1'b1);

                    @(negedge vif.clk);

                    vif.awvalid = 0;

                end

                begin

                    repeat (tr.w_delay)
                        @(negedge vif.clk);

                    @(negedge vif.clk);

                    vif.wdata  = tr.data;
                    vif.wstrb  = tr.strb;
                    vif.wvalid = 1;

                    do begin
                        @(posedge vif.clk);
                    end while (vif.wready !== 1'b1);

                    @(negedge vif.clk);

                    vif.wvalid = 0;

                end

            join

            // Receive write response.

            @(negedge vif.clk);

            vif.bready = 1;

            do begin
                @(posedge vif.clk);
            end while (vif.bvalid !== 1'b1);

            tr.resp = vif.bresp;

            @(negedge vif.clk);

            vif.bready = 0;

        endtask


        task drive_read(axil_item tr);

            @(negedge vif.clk);

            vif.araddr  = tr.addr;
            vif.arvalid = 1;

            do begin
                @(posedge vif.clk);
            end while (vif.arready !== 1'b1);

            @(negedge vif.clk);

            vif.arvalid = 0;
            vif.rready  = 1;

            do begin
                @(posedge vif.clk);
            end while (vif.rvalid !== 1'b1);

            tr.rdata = vif.rdata;
            tr.resp  = vif.rresp;

            @(negedge vif.clk);

            vif.rready = 0;

        endtask


        task run_phase(uvm_phase phase);

            axil_item tr;

            vif.awaddr  = 0;
            vif.awprot  = 0;
            vif.awvalid = 0;

            vif.wdata   = 0;
            vif.wstrb   = 0;
            vif.wvalid  = 0;

            vif.bready  = 0;

            vif.araddr  = 0;
            vif.arprot  = 0;
            vif.arvalid = 0;

            vif.rready  = 0;

            wait (vif.rst_n === 1'b1);

            forever begin

                seq_item_port.get_next_item(tr);

                if (tr.is_write)
                    drive_write(tr);
                else
                    drive_read(tr);

                seq_item_port.item_done();

            end

        endtask

    endclass


    //================================================
    // Passive AXI-Lite monitor
    //================================================

    class axil_monitor extends uvm_monitor;

        `uvm_component_utils(axil_monitor)

        virtual axi_lite_if vif;

        uvm_analysis_port #(axil_item) ap;

        function new(string name, uvm_component parent);
            super.new(name, parent);
            ap = new("ap", this);
        endfunction

        function void build_phase(uvm_phase phase);

            super.build_phase(phase);

            if (!uvm_config_db#(virtual axi_lite_if)::get(
                this, "", "vif", vif))

                `uvm_fatal("NOVIF", "Monitor interface missing")

        endfunction


        task run_phase(uvm_phase phase);

            bit aw_seen;
            bit w_seen;
            bit ar_seen;

            logic [31:0] saved_awaddr;
            logic [31:0] saved_araddr;
            logic [31:0] saved_wdata;

            logic [3:0] saved_wstrb;

            axil_item tr;

            forever begin

                @(posedge vif.clk);

                if (!vif.rst_n) begin

                    aw_seen = 0;
                    w_seen  = 0;
                    ar_seen = 0;

                end else begin

                    if (vif.awvalid && vif.awready) begin

                        saved_awaddr = vif.awaddr;
                        aw_seen = 1;

                    end

                    if (vif.wvalid && vif.wready) begin

                        saved_wdata = vif.wdata;
                        saved_wstrb = vif.wstrb;
                        w_seen = 1;

                    end

                    if (vif.bvalid && vif.bready) begin

                        if (!aw_seen || !w_seen)
                            `uvm_fatal("MON", "Unexpected B response")

                        tr = axil_item::type_id::create("write_tr");

                        tr.is_write = 1;
                        tr.addr = saved_awaddr;
                        tr.data = saved_wdata;
                        tr.strb = saved_wstrb;
                        tr.resp = vif.bresp;

                        ap.write(tr);

                        aw_seen = 0;
                        w_seen = 0;

                    end


                    if (vif.arvalid && vif.arready) begin

                        saved_araddr = vif.araddr;
                        ar_seen = 1;

                    end

                    if (vif.rvalid && vif.rready) begin

                        if (!ar_seen)
                            `uvm_fatal("MON", "Unexpected R response")

                        tr = axil_item::type_id::create("read_tr");

                        tr.is_write = 0;
                        tr.addr = saved_araddr;
                        tr.rdata = vif.rdata;
                        tr.resp = vif.rresp;

                        ap.write(tr);

                        ar_seen = 0;

                    end

                end

            end

        endtask

    endclass


    //================================================
    // AXI-Lite agent
    //================================================

    class axil_agent extends uvm_agent;

        `uvm_component_utils(axil_agent)

        uvm_sequencer #(axil_item) seqr;

        axil_driver drv;
        axil_monitor mon;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);

            super.build_phase(phase);

            seqr = uvm_sequencer#(axil_item)::type_id::create(
                "seqr", this);

            drv = axil_driver::type_id::create("drv", this);

            mon = axil_monitor::type_id::create("mon", this);

        endfunction

        function void connect_phase(uvm_phase phase);

            super.connect_phase(phase);

            drv.seq_item_port.connect(seqr.seq_item_export);

        endfunction

    endclass


    //================================================
    // Independent register scoreboard
    //================================================

    class axil_scoreboard extends uvm_subscriber #(axil_item);

        `uvm_component_utils(axil_scoreboard)

        logic [31:0] src_reg = 0;
        logic [31:0] dst_reg = 0;
        logic [31:0] len_reg = 0;
        logic [31:0] max_reg = 16;
        logic [31:0] irq_reg = 0;

        int checked = 0;
        int mismatches = 0;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction


        function logic [31:0] merge_bytes(

            logic [31:0] old_data,
            logic [31:0] new_data,
            logic [3:0] strb

        );

            logic [31:0] result;

            result = old_data;

            for (int i = 0; i < 4; i++)

                if (strb[i])
                    result[i*8 +: 8] =
                        new_data[i*8 +: 8];

            return result;

        endfunction


        function void write(axil_item t);

            logic [31:0] expected_data;
            logic [31:0] merged;

            logic [1:0] expected_resp;

            expected_data = 0;
            expected_resp = 0;

            if (t.is_write) begin

                case (t.addr)

                    'h08:
                        src_reg = merge_bytes(
                            src_reg, t.data, t.strb);

                    'h0C:
                        dst_reg = merge_bytes(
                            dst_reg, t.data, t.strb);

                    'h10:
                        len_reg = merge_bytes(
                            len_reg, t.data, t.strb);

                    'h14: begin

                        merged = merge_bytes(
                            max_reg, t.data, t.strb);

                        if ((merged == 0) ||
                            (merged > 16))

                            expected_resp = 2'b10;

                        else
                            max_reg = merged;

                    end

                    'h18:

                        irq_reg = merge_bytes(
                            irq_reg, t.data, t.strb)
                            & 32'h00000003;

                    default:
                        expected_resp = 2'b10;

                endcase

            end else begin

                case (t.addr)

                    'h00, 'h04, 'h1C, 'h20:
                        expected_data = 0;

                    'h08: expected_data = src_reg;

                    'h0C: expected_data = dst_reg;

                    'h10: expected_data = len_reg;

                    'h14: expected_data = max_reg;

                    'h18: expected_data = irq_reg;

                    default: begin

                        expected_data = 0;

                        expected_resp = 2'b10;

                    end

                endcase

            end


            if ((t.resp !== expected_resp) ||

                (!t.is_write &&
                 t.rdata !== expected_data)) begin

                mismatches++;

                `uvm_error("SB", $sformatf(
                    "Mismatch addr=%08h resp=%0d exp_resp=%0d data=%08h exp_data=%08h",
                    t.addr, t.resp, expected_resp,
                    t.rdata, expected_data))

            end else begin

                `uvm_info("SB", $sformatf(
                    "PASS addr=%08h write=%0b",
                    t.addr, t.is_write), UVM_LOW)

            end

            checked++;

        endfunction

    endclass


    //================================================
    // UVM verification environment
    //================================================

    class dma_env extends uvm_env;

        `uvm_component_utils(dma_env)

        axil_agent agent;

        axil_scoreboard sb;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);

            super.build_phase(phase);

            agent = axil_agent::type_id::create(
                "agent", this);

            sb = axil_scoreboard::type_id::create(
                "sb", this);

        endfunction

        function void connect_phase(uvm_phase phase);

            super.connect_phase(phase);

            agent.mon.ap.connect(sb.analysis_export);

        endfunction

    endclass


    //================================================
    // Register verification sequence
    //================================================

    class axil_smoke_seq extends uvm_sequence #(axil_item);

        `uvm_object_utils(axil_smoke_seq)

        function new(string name = "axil_smoke_seq");
            super.new(name);
        endfunction


        task check_write(

            logic [31:0] addr,
            logic [31:0] data,

            logic [3:0] strb = 4'hF,

            int aw_delay = 0,
            int w_delay = 0,

            logic [1:0] expected_resp = 0

        );

            axil_item tr;

            tr = axil_item::type_id::create("wr");

            start_item(tr);

            tr.is_write = 1;
            tr.addr = addr;
            tr.data = data;
            tr.strb = strb;
            tr.aw_delay = aw_delay;
            tr.w_delay = w_delay;

            finish_item(tr);

            if (tr.resp !== expected_resp)

                `uvm_fatal("SEQ", "Write response mismatch")

        endtask


        task check_read(

            logic [31:0] addr,

            logic [31:0] expected_data,

            logic [1:0] expected_resp = 0

        );

            axil_item tr;

            tr = axil_item::type_id::create("rd");

            start_item(tr);

            tr.is_write = 0;
            tr.addr = addr;

            finish_item(tr);

            if ((tr.resp !== expected_resp) ||
                (tr.rdata !== expected_data))

                `uvm_fatal("SEQ", $sformatf(
                    "Read mismatch addr=%08h actual=%08h expected=%08h",
                    addr, tr.rdata, expected_data))

        endtask


        task body();

            // Reset values
            check_read('h00, 0);
            check_read('h04, 0);
            check_read('h14, 16);
            check_read('h08, 0);
            check_read('h0C, 0);
            check_read('h10, 0);
            check_read('h18, 0);
            check_read('h1C, 0);
            check_read('h20, 0);

            // Full word access
            check_write('h08, 'h12345678);

            check_read('h08, 'h12345678);

            // Partial byte write: AW first
            check_write('h08, 'hAABBCCDD,
                        4'b0101, 0, 2);

            check_read('h08, 'h12BB56DD);

            // W before AW
            check_write('h0C, 'h00002000,
                        4'hF, 2, 0);

            check_read('h0C, 'h00002000);

            check_write('h10, 64);

            check_read('h10, 64);

            check_write('h14, 8);

            check_read('h14, 8);

            // Invalid burst configuration
            check_write('h14, 0, 4'hF,
                        0, 0, 2'b10);

            check_read('h14, 8);

            // Invalid register addresses
            check_write('h24, 0, 4'hF,
                        0, 0, 2'b10);

            check_read('h24, 0, 2'b10);

            check_write('h18, 3);

            check_read('h18, 3);

            // Zero write strobe
            check_write('h08, 32'hFFFFFFFF,
                        4'h0);

            check_read('h08, 'h12BB56DD);

            // Misaligned register read
            check_read('h09, 0, 2'b10);

            // Read-only register write
            check_write('h1C, 0, 4'hF,
                        0, 0, 2'b10);

        endtask

    endclass


    //================================================
    // UVM test
    //================================================

    class dma_axil_smoke_test extends uvm_test;

        `uvm_component_utils(dma_axil_smoke_test)

        dma_env env;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);

            super.build_phase(phase);

            env = dma_env::type_id::create(
                "env", this);

        endfunction

        task run_phase(uvm_phase phase);

            axil_smoke_seq seq;

            phase.raise_objection(this);

            seq = axil_smoke_seq::type_id::create("seq");

            seq.start(env.agent.seqr);

            if ((env.sb.checked != 29) ||
                (env.sb.mismatches != 0))

                `uvm_fatal("TEST", "Scoreboard checks failed")

            `uvm_info("TEST", $sformatf(
                "REGISTER TRANSACTIONS CHECKED: %0d",
                env.sb.checked), UVM_NONE)

            `uvm_info("TEST",
                "UVM AXI-LITE SMOKE TEST PASSED",
                UVM_NONE)

            phase.drop_objection(this);

        endtask

    endclass

endpackage

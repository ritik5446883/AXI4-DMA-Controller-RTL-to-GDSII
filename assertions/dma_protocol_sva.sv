`timescale 1ns/1ps

module dma_protocol_sva (

    input logic clk,
    input logic rst_n,

    // AXI4 master AR channel
    input logic [3:0]  m_axi_arid,
    input logic [31:0] m_axi_araddr,
    input logic [7:0]  m_axi_arlen,
    input logic [2:0]  m_axi_arsize,
    input logic [1:0]  m_axi_arburst,
    input logic        m_axi_arlock,
    input logic [3:0]  m_axi_arcache,
    input logic [2:0]  m_axi_arprot,
    input logic [3:0]  m_axi_arqos,
    input logic [3:0]  m_axi_arregion,
    input logic        m_axi_arvalid,
    input logic        m_axi_arready,

    // AXI4 master R channel
    input logic [3:0]  m_axi_rid,
    input logic [31:0] m_axi_rdata,
    input logic [1:0]  m_axi_rresp,
    input logic        m_axi_rlast,
    input logic        m_axi_rvalid,
    input logic        m_axi_rready,

    // AXI4 master AW channel
    input logic [3:0]  m_axi_awid,
    input logic [31:0] m_axi_awaddr,
    input logic [7:0]  m_axi_awlen,
    input logic [2:0]  m_axi_awsize,
    input logic [1:0]  m_axi_awburst,
    input logic        m_axi_awlock,
    input logic [3:0]  m_axi_awcache,
    input logic [2:0]  m_axi_awprot,
    input logic [3:0]  m_axi_awqos,
    input logic [3:0]  m_axi_awregion,
    input logic        m_axi_awvalid,
    input logic        m_axi_awready,

    // AXI4 master W channel
    input logic [31:0] m_axi_wdata,
    input logic [3:0]  m_axi_wstrb,
    input logic        m_axi_wlast,
    input logic        m_axi_wvalid,
    input logic        m_axi_wready,

    // AXI4 master B channel
    input logic [3:0] m_axi_bid,
    input logic [1:0] m_axi_bresp,
    input logic       m_axi_bvalid,
    input logic       m_axi_bready,

    // AXI4-Lite slave response channels
    input logic [1:0]  s_axi_bresp,
    input logic        s_axi_bvalid,
    input logic        s_axi_bready,

    input logic [31:0] s_axi_rdata,
    input logic [1:0]  s_axi_rresp,
    input logic        s_axi_rvalid,
    input logic        s_axi_rready,

    // Internal FIFO interface
    input logic [4:0] fifo_occupancy,
    input logic fifo_full,
    input logic fifo_empty,

    input logic fifo_in_valid,
    input logic fifo_in_ready,

    input logic fifo_out_valid,
    input logic fifo_out_ready,

    input logic fifo_discard,
    input logic wr_fifo_valid,

    // Internal engine controls
    input logic rd_cmd_valid,
    input logic [4:0] rd_cmd_beats,

    input logic wr_cmd_valid,
    input logic wr_cmd_ready,
    input logic [4:0] wr_cmd_beats,

    input logic rd_busy,
    input logic wr_busy,

    input logic wr_done,
    input logic wr_error,

    // DMA status
    input logic dma_busy,
    input logic dma_done,
    input logic dma_error,

    input logic [31:0] dma_bytes_done,

    // Interrupt interface
    input logic done_sticky,
    input logic error_sticky,
    input logic [1:0] irq_enable,
    input logic irq

);

    // All assertions sample at positive clock edges.
    default clocking dma_cb @(posedge clk);
    endclocking

    default disable iff (!rst_n);

    //================================================
    // HANDSHAKE DETECTION
    //================================================

    wire ar_fire = m_axi_arvalid && m_axi_arready;
    wire r_fire  = m_axi_rvalid  && m_axi_rready;

    wire aw_fire = m_axi_awvalid && m_axi_awready;
    wire w_fire  = m_axi_wvalid  && m_axi_wready;
    wire b_fire  = m_axi_bvalid  && m_axi_bready;

    wire push = fifo_in_valid  && fifo_in_ready;
    wire pop  = fifo_out_valid && fifo_out_ready;

    wire wr_cmd_fire = wr_cmd_valid && wr_cmd_ready;

    //================================================
    // AXI PAYLOAD STABILITY ASSERTIONS
    //================================================

    a_ar_stability:

        assert property (

            m_axi_arvalid && !m_axi_arready
            |=>
            m_axi_arvalid &&
            $stable({
                m_axi_arid,
                m_axi_araddr,
                m_axi_arlen,
                m_axi_arsize,
                m_axi_arburst,
                m_axi_arlock,
                m_axi_arcache,
                m_axi_arprot,
                m_axi_arqos,
                m_axi_arregion
            })

        )
        else $fatal(1, "SVA: AR payload unstable");

    a_aw_stability:

        assert property (

            m_axi_awvalid && !m_axi_awready
            |=>
            m_axi_awvalid &&
            $stable({
                m_axi_awid,
                m_axi_awaddr,
                m_axi_awlen,
                m_axi_awsize,
                m_axi_awburst,
                m_axi_awlock,
                m_axi_awcache,
                m_axi_awprot,
                m_axi_awqos,
                m_axi_awregion
            })

        )
        else $fatal(1, "SVA: AW payload unstable");

    a_w_stability:

        assert property (

            m_axi_wvalid && !m_axi_wready
            |=>
            m_axi_wvalid &&
            $stable({
                m_axi_wdata,
                m_axi_wstrb,
                m_axi_wlast
            })

        )
        else $fatal(1, "SVA: W payload unstable");

    // Environment response stability
    a_r_stability:

        assert property (

            m_axi_rvalid && !m_axi_rready
            |=>
            m_axi_rvalid &&
            $stable({
                m_axi_rid,
                m_axi_rdata,
                m_axi_rresp,
                m_axi_rlast
            })

        )
        else $fatal(1, "SVA: Memory R payload unstable");

    a_b_stability:

        assert property (

            m_axi_bvalid && !m_axi_bready
            |=>
            m_axi_bvalid &&
            $stable({m_axi_bid, m_axi_bresp})

        )
        else $fatal(1, "SVA: Memory B payload unstable");

    // AXI4-Lite output response stability
    a_axil_b_stability:

        assert property (

            s_axi_bvalid && !s_axi_bready
            |=>
            s_axi_bvalid &&
            $stable(s_axi_bresp)

        )
        else $fatal(1, "SVA: AXIL B payload unstable");

    a_axil_r_stability:

        assert property (

            s_axi_rvalid && !s_axi_rready
            |=>
            s_axi_rvalid &&
            $stable({s_axi_rdata, s_axi_rresp})

        )
        else $fatal(1, "SVA: AXIL R payload unstable");

    //================================================
    // BURST LEGALITY
    //================================================

    function automatic logic legal_burst(

        input logic [31:0] addr,
        input logic [7:0] len,
        input logic [2:0] size,
        input logic [1:0] burst

    );

        logic [32:0] bytes;

        bytes = ({25'd0, len} + 33'd1) << 2;

        return

            (addr[1:0] == 2'b00) &&
            (len <= 8'd15) &&
            (size == 3'd2) &&
            (burst == 2'b01) &&
            (({21'd0, addr[11:0]} + bytes)
              <= 33'd4096);

    endfunction

    a_ar_legal:

        assert property (

            m_axi_arvalid |->
            legal_burst(
                m_axi_araddr,
                m_axi_arlen,
                m_axi_arsize,
                m_axi_arburst
            ) &&
            (m_axi_arid == 4'd0)

        )
        else $fatal(1, "SVA: Illegal AR burst");

    a_aw_legal:

        assert property (

            m_axi_awvalid |->
            legal_burst(
                m_axi_awaddr,
                m_axi_awlen,
                m_axi_awsize,
                m_axi_awburst
            ) &&
            (m_axi_awid == 4'd0)

        )
        else $fatal(1, "SVA: Illegal AW burst");

    a_wstrb_full:

        assert property (

            m_axi_wvalid |->
            m_axi_wstrb == 4'hF

        )
        else $fatal(1, "SVA: Incorrect WSTRB");

    //================================================
    // TRANSACTION TRACKING
    //================================================

    logic [8:0] read_left;
    logic [4:0] write_left;

    logic write_active;
    logic aw_seen;

    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            read_left    <= 0;
            write_left   <= 0;

            write_active <= 0;
            aw_seen      <= 0;

        end
        else begin

            if (ar_fire)

                read_left <= {1'b0, m_axi_arlen} + 9'd1;

            else if (r_fire)

                read_left <= read_left - 9'd1;

            // Track W beats from internal command,
            // not AW, to support W-before-AW behavior.
            if (wr_cmd_fire) begin

                write_active <= 1;
                write_left   <= wr_cmd_beats;
                aw_seen      <= 0;

            end

            if (aw_fire)
                aw_seen <= 1;

            if (w_fire)
                write_left <= write_left - 5'd1;

            if (b_fire) begin

                write_active <= 0;
                aw_seen      <= 0;

            end

        end

    end

    a_single_read_outstanding:

        assert property (
            ar_fire |-> read_left == 9'd0
        )
        else $fatal(1, "SVA: Multiple outstanding reads");

    a_read_beat:

        assert property (

            r_fire |->
            (read_left > 0) &&
            (m_axi_rid == 4'd0) &&
            (m_axi_rlast == (read_left == 9'd1))

        )
        else $fatal(1, "SVA: Invalid read beat or RLAST");

    a_single_write_outstanding:

        assert property (
            wr_cmd_fire |-> !write_active
        )
        else $fatal(1, "SVA: Multiple outstanding writes");

    a_aw_tracking:

        assert property (
            aw_fire |-> write_active && !aw_seen
        )
        else $fatal(1, "SVA: Unexpected AW handshake");

    a_write_beat:

        assert property (

            w_fire |->
            write_active &&
            (write_left > 0) &&
            (m_axi_wlast == (write_left == 5'd1))

        )
        else $fatal(1, "SVA: Invalid W beat or WLAST");

    a_write_response:

        assert property (

            b_fire |->
            write_active &&
            aw_seen &&
            (write_left == 5'd0) &&
            (m_axi_bid == 4'd0)

        )
        else $fatal(1, "SVA: Invalid write response");

    //================================================
    // FIFO INVARIANTS
    //================================================

    a_fifo_range:

        assert property (
            fifo_occupancy <= 5'd16
        )
        else $fatal(1, "SVA: FIFO occupancy overflow");

    a_fifo_flags:

        assert property (

            (fifo_full == (fifo_occupancy == 5'd16)) &&
            (fifo_empty == (fifo_occupancy == 5'd0))

        )
        else $fatal(1, "SVA: FIFO flag mismatch");

    a_no_overflow:

        assert property (
            fifo_full |-> !push
        )
        else $fatal(1, "SVA: FIFO overflow");

    a_no_underflow:

        assert property (
            fifo_empty |-> !pop
        )
        else $fatal(1, "SVA: FIFO underflow");

    a_fifo_push:

        assert property (

            push && !pop
            |=>
            fifo_occupancy ==
                ($past(fifo_occupancy) + 5'd1)

        )
        else $fatal(1, "SVA: Push count mismatch");

    a_fifo_pop:

        assert property (

            pop && !push
            |=>
            fifo_occupancy ==
                ($past(fifo_occupancy) - 5'd1)

        )
        else $fatal(1, "SVA: Pop count mismatch");

    a_fifo_unchanged:

        assert property (

            (push == pop)
            |=>
            $stable(fifo_occupancy)

        )
        else $fatal(1, "SVA: FIFO count unstable");

    a_fifo_discard:

        assert property (

            fifo_discard |->
            !wr_fifo_valid &&
            fifo_out_ready &&
            !rd_busy &&
            !wr_busy

        )
        else $fatal(1, "SVA: Illegal FIFO discard");

    //================================================
    // DMA CONTROL INVARIANTS
    //================================================

    a_read_command:

        assert property (

            rd_cmd_valid |->
            fifo_empty &&
            !wr_busy &&
            (rd_cmd_beats inside {[5'd1:5'd16]})

        )
        else $fatal(1, "SVA: Invalid read command");

    a_write_command:

        assert property (

            wr_cmd_valid |->
            !rd_busy &&
            (fifo_occupancy == wr_cmd_beats)

        )
        else $fatal(1, "SVA: Invalid write command");

    // Store-and-forward architecture
    a_no_engine_overlap:

        assert property (
            !(rd_busy && wr_busy)
        )
        else $fatal(1, "SVA: Unexpected engine overlap");

    a_result_exclusive:

        assert property (
            !(dma_done && dma_error)
        )
        else $fatal(1, "SVA: DONE and ERROR simultaneous");

    a_result_fifo_empty:

        assert property (

            (dma_done || dma_error) |->
            fifo_empty &&
            !rd_busy &&
            !wr_busy &&
            dma_busy

        )
        else $fatal(1, "SVA: Invalid DMA result state");

    a_result_pulse:

        assert property (

            (dma_done || dma_error)
            |=>
            !dma_done && !dma_error

        )
        else $fatal(1, "SVA: Result pulse too long");

    a_byte_progress:

        assert property (

            wr_done && !wr_error && fifo_empty
            |=>
            dma_bytes_done ==
                ($past(dma_bytes_done) +
                 {25'd0, $past(wr_cmd_beats), 2'b00})

        )
        else $fatal(1, "SVA: Byte progress mismatch");

    //================================================
    // INTERRUPT CORRECTNESS
    //================================================

    a_irq_correct:

        assert property (

            irq ==
            ((done_sticky && irq_enable[0]) ||
             (error_sticky && irq_enable[1]))

        )
        else $fatal(1, "SVA: Incorrect interrupt output");

    //================================================
    // COVER PROPERTIES
    //================================================

    c_ar_stall:

        cover property (
            m_axi_arvalid && !m_axi_arready
        );

    c_aw_stall:

        cover property (
            m_axi_awvalid && !m_axi_awready
        );

    c_w_stall:

        cover property (
            m_axi_wvalid && !m_axi_wready
        );

    c_fifo_full:

        cover property (
            fifo_full
        );

    c_dma_done:

        cover property (
            dma_done
        );

    c_dma_error:

        cover property (
            dma_error
        );

    c_fifo_discard:

        cover property (
            fifo_discard && pop
        );

    //================================================
    // VERIFICATION STATISTICS
    //================================================

    int unsigned monitored_cycles;

    int unsigned ar_count;
    int unsigned r_count;
    int unsigned aw_count;
    int unsigned w_count;
    int unsigned b_count;

    int unsigned ar_stall_cycles;
    int unsigned aw_stall_cycles;
    int unsigned w_stall_cycles;

    int unsigned discarded_words;

    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            monitored_cycles <= 0;

            ar_count <= 0;
            r_count  <= 0;
            aw_count <= 0;
            w_count  <= 0;
            b_count  <= 0;

            ar_stall_cycles <= 0;
            aw_stall_cycles <= 0;
            w_stall_cycles  <= 0;

            discarded_words <= 0;

        end
        else begin

            monitored_cycles <= monitored_cycles + 1;

            if (ar_fire) ar_count <= ar_count + 1;
            if (r_fire)  r_count  <= r_count  + 1;
            if (aw_fire) aw_count <= aw_count + 1;
            if (w_fire)  w_count  <= w_count  + 1;
            if (b_fire)  b_count  <= b_count  + 1;

            if (m_axi_arvalid && !m_axi_arready)
                ar_stall_cycles <= ar_stall_cycles + 1;

            if (m_axi_awvalid && !m_axi_awready)
                aw_stall_cycles <= aw_stall_cycles + 1;

            if (m_axi_wvalid && !m_axi_wready)
                w_stall_cycles <= w_stall_cycles + 1;

            if (fifo_discard && pop)
                discarded_words <= discarded_words + 1;

        end

    end

    final begin

        $display("====================================");
        $display(" DMA ASSERTION CHECKER STATISTICS");
        $display("====================================");

        $display("Monitored cycles : %0d",
                 monitored_cycles);

        $display("AR handshakes    : %0d", ar_count);
        $display("R handshakes     : %0d", r_count);
        $display("AW handshakes    : %0d", aw_count);
        $display("W handshakes     : %0d", w_count);
        $display("B handshakes     : %0d", b_count);

        $display("AR stall cycles  : %0d",
                 ar_stall_cycles);

        $display("AW stall cycles  : %0d",
                 aw_stall_cycles);

        $display("W stall cycles   : %0d",
                 w_stall_cycles);

        $display("Discarded words  : %0d",
                 discarded_words);

        $display("====================================");

    end

endmodule

// Attach checker without functional RTL changes.
bind axi_dma_top dma_protocol_sva u_dma_sva (.*);


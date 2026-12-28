`timescale 1ns/1ps

module axi_memory_model #(

    parameter int WORDS = 16384

)(

    input logic clk,
    input logic rst_n,

    // AR channel
    input  logic [3:0]  m_axi_arid,
    input  logic [31:0] m_axi_araddr,
    input  logic [7:0]  m_axi_arlen,
    input  logic [2:0]  m_axi_arsize,
    input  logic [1:0]  m_axi_arburst,
    input  logic        m_axi_arvalid,
    output logic        m_axi_arready,

    // R channel
    output logic [3:0]  m_axi_rid,
    output logic [31:0] m_axi_rdata,
    output logic [1:0]  m_axi_rresp,
    output logic        m_axi_rlast,
    output logic        m_axi_rvalid,
    input  logic        m_axi_rready,

    // AW channel
    input  logic [3:0]  m_axi_awid,
    input  logic [31:0] m_axi_awaddr,
    input  logic [7:0]  m_axi_awlen,
    input  logic [2:0]  m_axi_awsize,
    input  logic [1:0]  m_axi_awburst,
    input  logic        m_axi_awvalid,
    output logic        m_axi_awready,

    // W channel
    input  logic [31:0] m_axi_wdata,
    input  logic [3:0]  m_axi_wstrb,
    input  logic        m_axi_wlast,
    input  logic        m_axi_wvalid,
    output logic        m_axi_wready,

    // B channel
    output logic [3:0]  m_axi_bid,
    output logic [1:0]  m_axi_bresp,
    output logic        m_axi_bvalid,
    input  logic        m_axi_bready,

    // Error injection controls
    input logic        rd_error_enable,
    input logic [31:0] rd_error_addr,

    input logic        wr_error_enable,
    input logic [31:0] wr_error_addr

);

    localparam logic [32:0] MEM_BYTES = WORDS * 4;

    // Memory storage
    logic [31:0] mem [0:WORDS-1];

    int unsigned cycle_count;

    int unsigned read_bursts;
    int unsigned write_bursts;

    int unsigned read_beats;
    int unsigned write_beats;

    // Read transaction tracking
    logic rd_active;
    logic [31:0] rd_addr;
    logic [8:0]  rd_left;
    logic [3:0]  rd_id;

    // Write transaction tracking
    logic wr_active;
    logic [31:0] wr_addr;
    logic [8:0]  wr_left;
    logic [3:0]  wr_id;
    logic [1:0]  wr_resp_latched;

    logic b_pending;
    int b_delay;

    // Check memory range and burst boundaries
    function automatic logic valid_burst(

        input logic [31:0] addr,
        input logic [7:0] len

    );

        logic [32:0] byte_count;
        logic [32:0] end_addr;

        byte_count =
            ({25'd0, len} + 33'd1) << 2;

        end_addr =
            {1'b0, addr} + byte_count;

        return

            (addr[1:0] == 2'b00) &&
            (len <= 8'd15) &&
            (end_addr <= MEM_BYTES) &&
            (({21'd0, addr[11:0]} +
              byte_count) <= 33'd4096);

    endfunction

    // Deterministic address/data backpressure
    assign m_axi_arready =
        rst_n &&
        !rd_active &&
        !m_axi_rvalid &&
        ((cycle_count % 3) != 0);

    assign m_axi_awready =
        rst_n &&
        !wr_active &&
        !b_pending &&
        !m_axi_bvalid &&
        ((cycle_count % 3) != 1);

    assign m_axi_wready =
        rst_n &&
        wr_active &&
        ((cycle_count % 4) != 2);

    // Behavioral AXI slave
    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            cycle_count  <= 0;

            read_bursts  <= 0;
            write_bursts <= 0;
            read_beats   <= 0;
            write_beats  <= 0;

            rd_active <= 0;
            rd_addr   <= 0;
            rd_left   <= 0;
            rd_id     <= 0;

            wr_active <= 0;
            wr_addr   <= 0;
            wr_left   <= 0;
            wr_id     <= 0;

            wr_resp_latched <= 0;

            b_pending <= 0;
            b_delay   <= 0;

            m_axi_rid    <= 0;
            m_axi_rdata  <= 0;
            m_axi_rresp  <= 0;
            m_axi_rlast  <= 0;
            m_axi_rvalid <= 0;

            m_axi_bid    <= 0;
            m_axi_bresp  <= 0;
            m_axi_bvalid <= 0;

        end
        else begin

            cycle_count <= cycle_count + 1;

            //========================================
            // READ ADDRESS CHANNEL
            //========================================

            if (m_axi_arvalid && m_axi_arready) begin

                if (!valid_burst(
                        m_axi_araddr,
                        m_axi_arlen) ||
                    m_axi_arsize != 3'd2 ||
                    m_axi_arburst != 2'b01)

                    $fatal(1, "Invalid AXI AR transaction");

                rd_active <= 1;

                rd_addr <= m_axi_araddr;
                rd_left <= {1'b0, m_axi_arlen} + 9'd1;
                rd_id   <= m_axi_arid;

                read_bursts <= read_bursts + 1;

            end

            //========================================
            // READ DATA CHANNEL
            //========================================

            if (m_axi_rvalid && m_axi_rready) begin

                read_beats <= read_beats + 1;

                m_axi_rvalid <= 0;

                if (rd_left == 9'd1) begin

                    rd_active <= 0;
                    rd_left   <= 0;

                end
                else begin

                    rd_left <= rd_left - 9'd1;
                    rd_addr <= rd_addr + 32'd4;

                end

            end
            else if (rd_active &&
                     !m_axi_rvalid &&
                     ((cycle_count % 4) != 1)) begin

                m_axi_rvalid <= 1;

                m_axi_rdata <= mem[rd_addr[31:2]];
                m_axi_rid   <= rd_id;
                m_axi_rlast <= (rd_left == 9'd1);

                m_axi_rresp <=
                    (rd_error_enable &&
                     rd_addr == rd_error_addr)
                    ? 2'b10 : 2'b00;

            end

            //========================================
            // WRITE ADDRESS CHANNEL
            //========================================

            if (m_axi_awvalid && m_axi_awready) begin

                if (!valid_burst(
                        m_axi_awaddr,
                        m_axi_awlen) ||
                    m_axi_awsize != 3'd2 ||
                    m_axi_awburst != 2'b01)

                    $fatal(1, "Invalid AXI AW transaction");

                wr_active <= 1;

                wr_addr <= m_axi_awaddr;
                wr_left <= {1'b0, m_axi_awlen} + 9'd1;
                wr_id   <= m_axi_awid;

                wr_resp_latched <=
                    (wr_error_enable &&
                     m_axi_awaddr == wr_error_addr)
                    ? 2'b10 : 2'b00;

                write_bursts <= write_bursts + 1;

            end

            //========================================
            // WRITE DATA CHANNEL
            //========================================

            if (m_axi_wvalid && m_axi_wready) begin

                if (m_axi_wlast !==
                    (wr_left == 9'd1))

                    $fatal(1, "Incorrect WLAST");

                if (m_axi_wstrb !== 4'hF)
                    $fatal(1, "Unexpected DMA WSTRB");

                // Store accepted data
                for (int b = 0; b < 4; b++) begin

                    if (m_axi_wstrb[b])

                        mem[wr_addr[31:2]][8*b +: 8]
                            <= m_axi_wdata[8*b +: 8];

                end

                write_beats <= write_beats + 1;

                if (wr_left == 9'd1) begin

                    wr_active <= 0;
                    wr_left   <= 0;

                    // Delay write response
                    b_pending <= 1;
                    b_delay   <= 3;

                end
                else begin

                    wr_left <= wr_left - 9'd1;
                    wr_addr <= wr_addr + 32'd4;

                end

            end

            //========================================
            // WRITE RESPONSE CHANNEL
            //========================================

            if (b_pending) begin

                if (b_delay == 0) begin

                    b_pending <= 0;

                    m_axi_bvalid <= 1;
                    m_axi_bid    <= wr_id;
                    m_axi_bresp  <= wr_resp_latched;

                end
                else begin

                    b_delay <= b_delay - 1;

                end

            end

            if (m_axi_bvalid && m_axi_bready)
                m_axi_bvalid <= 0;

        end

    end

endmodule

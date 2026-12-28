`timescale 1ns/1ps

module tb_axi_lite_slave;

    logic clk = 0;
    logic rst_n = 0;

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

    logic reg_wr_en;
    logic [31:0] reg_wr_addr;
    logic [31:0] reg_wr_data;
    logic [3:0]  reg_wr_strb;
    logic [1:0]  reg_wr_resp;

    logic reg_rd_en;
    logic [31:0] reg_rd_addr;
    logic [31:0] reg_rd_data;
    logic [1:0]  reg_rd_resp;

    logic [31:0] registers [0:3];

    int writes_seen;

    axi_lite_slave dut (.*);

    always #5 clk = ~clk;

    // Temporary register address decoder
    function automatic logic valid_addr(
        input logic [31:0] addr
    );

        return (addr[31:4] == 0) &&
               (addr[1:0] == 0);

    endfunction

    // Register response generation
    always_comb begin

        reg_wr_resp = valid_addr(reg_wr_addr)
                      ? 2'b00 : 2'b10;

        reg_rd_data = 32'd0;
        reg_rd_resp = 2'b10;

        if (valid_addr(reg_rd_addr)) begin

            reg_rd_data = registers[reg_rd_addr[3:2]];
            reg_rd_resp = 2'b00;

        end

    end

    // Temporary register bank
    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            for (int i = 0; i < 4; i++)
                registers[i] <= 32'd0;

            writes_seen <= 0;

        end
        else if (reg_wr_en) begin

            writes_seen <= writes_seen + 1;

            if (valid_addr(reg_wr_addr)) begin

                for (int i = 0; i < 4; i++) begin

                    if (reg_wr_strb[i])
                        registers[reg_wr_addr[3:2]]
                                 [8*i +: 8]
                            <= reg_wr_data[8*i +: 8];

                end

            end

        end

    end

    // Drive AW independently
    task automatic send_aw(
        input logic [31:0] addr,
        input int delay_cycles
    );

        @(negedge clk);

        repeat (delay_cycles)
            @(negedge clk);

        s_axi_awaddr  = addr;
        s_axi_awvalid = 1;

        do @(posedge clk);
        while (!s_axi_awready);

        @(negedge clk);
        s_axi_awvalid = 0;

    endtask

    // Drive W independently
    task automatic send_w(
        input logic [31:0] data,
        input logic [3:0] strb,
        input int delay_cycles
    );

        @(negedge clk);

        repeat (delay_cycles)
            @(negedge clk);

        s_axi_wdata  = data;
        s_axi_wstrb  = strb;
        s_axi_wvalid = 1;

        do @(posedge clk);
        while (!s_axi_wready);

        @(negedge clk);
        s_axi_wvalid = 0;

    endtask

    // Complete a write transaction
    task automatic axi_write(

        input logic [31:0] addr,
        input logic [31:0] data,
        input logic [3:0] strb,

        input int aw_delay,
        input int w_delay,
        input int b_stall,

        input logic [1:0] expected_resp,
        input string tag

    );

        int previous_writes;

        previous_writes = writes_seen;

        fork

            send_aw(addr, aw_delay);
            send_w(data, strb, w_delay);

        join

        @(negedge clk);

        while (!s_axi_bvalid)
            @(negedge clk);

        if (s_axi_bresp !== expected_resp)
            $fatal(1, "%s: BRESP mismatch", tag);

        // Check write response stability
        repeat (b_stall) begin

            @(negedge clk);

            if (!s_axi_bvalid ||
                s_axi_bresp !== expected_resp)
                $fatal(1, "%s: B channel unstable", tag);

            if (s_axi_awready || s_axi_wready)
                $fatal(1, "%s: Unexpected new write", tag);

        end

        s_axi_bready = 1;

        @(posedge clk);
        @(negedge clk);

        s_axi_bready = 0;

        if (s_axi_bvalid)
            $fatal(1, "%s: BVALID not cleared", tag);

        if (writes_seen != previous_writes + 1)
            $fatal(1, "%s: Write count mismatch", tag);

        $display("PASS WRITE: %s", tag);

    endtask

    // Complete a read transaction
    task automatic axi_read(

        input logic [31:0] addr,
        input logic [31:0] expected_data,
        input logic [1:0] expected_resp,
        input int r_stall,
        input string tag

    );

        @(negedge clk);

        s_axi_araddr  = addr;
        s_axi_arvalid = 1;

        do @(posedge clk);
        while (!s_axi_arready);

        @(negedge clk);
        s_axi_arvalid = 0;

        while (!s_axi_rvalid)
            @(negedge clk);

        if (s_axi_rdata !== expected_data ||
            s_axi_rresp !== expected_resp)
            $fatal(1,
                "%s: Read mismatch exp=%h act=%h",
                tag, expected_data, s_axi_rdata);

        // Check read response stability
        repeat (r_stall) begin

            @(negedge clk);

            if (!s_axi_rvalid ||
                s_axi_rdata !== expected_data ||
                s_axi_rresp !== expected_resp)
                $fatal(1, "%s: R channel unstable", tag);

            if (s_axi_arready)
                $fatal(1, "%s: Unexpected new read", tag);

        end

        s_axi_rready = 1;

        @(posedge clk);
        @(negedge clk);

        s_axi_rready = 0;

        if (s_axi_rvalid)
            $fatal(1, "%s: RVALID not cleared", tag);

        $display("PASS READ: %s", tag);

    endtask

    initial begin

        $dumpfile("sim/axi_lite_slave.vcd");
        $dumpvars(0, tb_axi_lite_slave);

        repeat (3) @(posedge clk);
        @(negedge clk);

        rst_n = 1;

        // Reset values
        axi_read('h0, 32'd0, 2'b00, 0,
                 "Reset value");

        // AW and W arrive simultaneously
        axi_write('h0, 'h11223344, 4'hF,
                  0, 0, 0, 2'b00,
                  "Simultaneous AW and W");

        axi_read('h0, 'h11223344, 2'b00, 0,
                 "Full word readback");

        // Address arrives first
        axi_write('h4, 'hDEADBEEF, 4'hF,
                  0, 5, 3, 2'b00,
                  "AW before W");

        axi_read('h4, 'hDEADBEEF, 2'b00, 5,
                 "Read backpressure");

        // Data arrives first
        axi_write('h8, 'h01234567, 4'hF,
                  5, 0, 4, 2'b00,
                  "W before AW");

        axi_read('h8, 'h01234567, 2'b00, 0,
                 "Data-first write readback");

        // Byte-level writes
        axi_write('h0, 'hAABBCCDD, 4'b0101,
                  0, 0, 0, 2'b00,
                  "Partial byte write");

        axi_read('h0, 'h11BB33DD, 2'b00, 0,
                 "Partial write readback");

        // Zero strobe must not modify storage
        axi_write('h0, 'hFFFFFFFF, 4'b0000,
                  0, 0, 0, 2'b00,
                  "Zero write strobe");

        axi_read('h0, 'h11BB33DD, 2'b00, 0,
                 "Zero strobe readback");

        // Invalid address error responses
        axi_write('h20, 'h12345678, 4'hF,
                  0, 0, 2, 2'b10,
                  "Invalid write address");

        axi_read('h20, 32'd0, 2'b10, 2,
                 "Invalid read address");

        axi_read('h2, 32'd0, 2'b10, 0,
                 "Misaligned read");

        // Read and write concurrently
        fork

            axi_write('hC, 'hCAFEBABE, 4'hF,
                      0, 0, 4, 2'b00,
                      "Concurrent write");

            axi_read('h4, 'hDEADBEEF, 2'b00, 4,
                     "Concurrent read");

        join

        axi_read('hC, 'hCAFEBABE, 2'b00, 0,
                 "Concurrent write readback");

        // Reset with an incomplete transaction
        send_aw('h0, 0);

        @(negedge clk);
        rst_n = 0;

        repeat (2) @(negedge clk);
        rst_n = 1;

        axi_read('h0, 32'd0, 2'b00, 0,
                 "Reset during pending write");

        if (writes_seen != 0)
            $fatal(1, "Unexpected write after reset");

        $display("===================================");
        $display(" AXI4-LITE SLAVE VERIFICATION PASS");
        $display("===================================");

        $finish;

    end

    // Simulation watchdog
    initial begin

        #100000;
        $fatal(1, "AXI4-LITE TESTBENCH TIMEOUT");

    end

endmodule

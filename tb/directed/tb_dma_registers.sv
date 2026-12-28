`timescale 1ns/1ps

module tb_dma_registers;

    logic clk = 0;
    logic rst_n = 0;

    logic reg_wr_en = 0;
    logic [31:0] reg_wr_addr = 0;
    logic [31:0] reg_wr_data = 0;
    logic [3:0] reg_wr_strb = 0;
    logic [1:0] reg_wr_resp;

    logic reg_rd_en = 0;
    logic [31:0] reg_rd_addr = 0;
    logic [31:0] reg_rd_data;
    logic [1:0] reg_rd_resp;

    logic [31:0] cfg_src_addr;
    logic [31:0] cfg_dst_addr;
    logic [31:0] cfg_length;
    logic [4:0] cfg_max_burst_beats;

    logic start_pulse;

    logic dma_busy = 0;
    logic dma_done = 0;
    logic dma_error = 0;
    logic [3:0] dma_error_code = 0;
    logic [31:0] dma_bytes_done = 0;

    logic [1:0] irq_enable;
    logic done_sticky;
    logic error_sticky;

    int passed = 0;

    dma_registers dut (.*);

    always #5 clk = ~clk;

    // Software write transaction
    task automatic wr(

        input logic [31:0] addr,
        input logic [31:0] data,
        input logic [3:0] strb,
        input logic [1:0] expected_resp,
        input string tag

    );

        @(negedge clk);

        reg_wr_addr = addr;
        reg_wr_data = data;
        reg_wr_strb = strb;
        reg_wr_en   = 1;

        #1;

        if (reg_wr_resp !== expected_resp)
            $fatal(1, "%s: Write response mismatch", tag);

        @(posedge clk);
        #1;

        reg_wr_en = 0;

        passed++;

        $display("PASS WRITE: %s", tag);

    endtask

    // Software read transaction
    task automatic rd(

        input logic [31:0] addr,
        input logic [31:0] expected_data,
        input logic [1:0] expected_resp,
        input string tag

    );

        @(negedge clk);

        reg_rd_addr = addr;
        reg_rd_en   = 1;

        #1;

        if (reg_rd_data !== expected_data ||
            reg_rd_resp !== expected_resp)

            $fatal(1,
                "%s: Read mismatch exp=%h act=%h",
                tag, expected_data, reg_rd_data);

        reg_rd_en = 0;

        passed++;

        $display("PASS READ: %s Data=%h",
                  tag, reg_rd_data);

    endtask

    initial begin

        $dumpfile("sim/dma_registers.vcd");
        $dumpvars(0, tb_dma_registers);

        repeat (3) @(posedge clk);
        @(negedge clk);

        rst_n = 1;

        // Reset verification
        rd('h00, 'h0,  0, "CONTROL reset");
        rd('h04, 'h0,  0, "STATUS reset");
        rd('h08, 'h0,  0, "SRC reset");
        rd('h0C, 'h0,  0, "DST reset");
        rd('h10, 'h0,  0, "LENGTH reset");
        rd('h14, 'h10, 0, "MAX_BURST reset");
        rd('h18, 'h0,  0, "IRQ_ENABLE reset");
        rd('h1C, 'h0,  0, "BYTES_DONE reset");
        rd('h20, 'h0,  0, "ERROR_CODE reset");

        // Byte strobe behavior
        wr('h08, 'h11223344, 4'hF, 0,
           "Full source write");

        wr('h08, 'hAABBCCDD, 4'b0101, 0,
           "Partial source write");

        rd('h08, 'h11BB33DD, 0,
           "Partial source readback");

        // DMA configuration
        wr('h08, 'h1000, 4'hF, 0,
           "Set source address");

        wr('h0C, 'h2000, 4'hF, 0,
           "Set destination address");

        wr('h10, 32'd256, 4'hF, 0,
           "Set transfer length");

        wr('h14, 32'd8, 4'hF, 0,
           "Set maximum burst");

        wr('h18, 32'd3, 4'hF, 0,
           "Enable interrupts");

        rd('h08, 'h1000, 0, "Source readback");
        rd('h0C, 'h2000, 0, "Destination readback");
        rd('h10, 32'd256, 0, "Length readback");
        rd('h14, 32'd8, 0, "Maximum burst readback");
        rd('h18, 32'd3, 0, "Interrupt readback");

        // Invalid maximum burst lengths
        wr('h14, 32'd0, 4'hF, 2,
           "Reject zero burst length");

        wr('h14, 32'd17, 4'hF, 2,
           "Reject burst length above 16");

        rd('h14, 32'd8, 0,
           "Maximum burst unchanged");

        // START masked by WSTRB
        wr('h00, 32'd1, 4'b0010, 0,
           "Masked START request");

        if (start_pulse !== 1'b0)
            $fatal(1, "Masked START generated pulse");

        // Valid START request
        wr('h00, 32'd1, 4'hF, 0,
           "START command");

        if (start_pulse !== 1'b1)
            $fatal(1, "START pulse not generated");

        // Pending START must already protect config
        wr('h08, 'h3000, 4'hF, 2,
           "Reject write while START pending");

        if (start_pulse !== 1'b0)
            $fatal(1, "START pulse longer than one cycle");

        // Emulate active DMA transfer
        dma_busy = 1;

        rd('h04, 32'd1, 0, "BUSY status");

        wr('h08, 'h3000, 4'hF, 2,
           "Reject source write while busy");

        wr('h00, 32'd1, 4'hF, 2,
           "Reject second START");

        rd('h08, 'h1000, 0,
           "Source preserved while busy");

        // Emulate DMA transfer progress
        dma_bytes_done = 32'd128;

        rd('h1C, 32'd128, 0,
           "Transfer progress");

        // Emulate completion event
        @(negedge clk);

        dma_busy = 0;
        dma_done = 1;
        dma_bytes_done = 32'd256;

        @(posedge clk);
        #1;

        dma_done = 0;

        rd('h04, 32'd2, 0,
           "Completion sticky flag");

        rd('h1C, 32'd256, 0,
           "Completed byte count");

        // W1C completion flag
        wr('h04, 32'd2, 4'b0010, 0,
           "Masked DONE clear");

        rd('h04, 32'd2, 0,
           "DONE preserved");

        wr('h04, 32'd2, 4'hF, 0,
           "Clear DONE");

        rd('h04, 32'd0, 0,
           "DONE cleared");

        // Emulate hardware error
        @(negedge clk);

        dma_error = 1;
        dma_error_code = 4'd5;

        @(posedge clk);
        #1;

        dma_error = 0;

        rd('h04, 32'd4, 0,
           "ERROR sticky flag");

        rd('h20, 32'd5, 0,
           "Latched error code");

        wr('h04, 32'd4, 4'hF, 0,
           "Clear ERROR");

        rd('h04, 32'd0, 0,
           "ERROR cleared");

        rd('h20, 32'd0, 0,
           "Error code cleared");

        // Hardware event and software clear collision
        fork

            wr('h04, 32'd2, 4'hF, 0,
               "DONE clear/event collision");

            begin
                @(negedge clk);
                dma_done = 1;

                @(posedge clk);
                #2;

                dma_done = 0;
            end

        join

        rd('h04, 32'd2, 0,
           "Hardware event priority");

        // New accepted START clears old completion
        wr('h00, 32'd1, 4'hF, 0,
           "Restart transfer");

        if (done_sticky !== 1'b0)
            $fatal(1, "Restart did not clear DONE");

        // Error handling
        wr('h1C, 32'd99, 4'hF, 2,
           "Reject read-only write");

        wr('h24, 32'd1, 4'hF, 2,
           "Reject invalid write address");

        rd('h24, 32'd0, 2,
           "Reject invalid read address");

        rd('h09, 32'd0, 2,
           "Reject misaligned address");

        $display("====================================");
        $display("REGISTER CHECKS PASSED: %0d", passed);
        $display(" DMA REGISTER VERIFICATION PASSED");
        $display("====================================");

        $finish;

    end

    initial begin

        #100000;
        $fatal(1, "REGISTER TESTBENCH TIMEOUT");

    end

endmodule

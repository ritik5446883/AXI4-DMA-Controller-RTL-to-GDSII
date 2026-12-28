`timescale 1ns/1ps

module tb_dma_interrupt;

    // Standalone exhaustive test signals
    logic gate_rst_n;
    logic gate_done;
    logic gate_error;

    logic [1:0] gate_enable;
    logic [1:0] gate_pending;

    logic gate_irq;

    int gate_checks = 0;
    int integration_checks = 0;

    dma_interrupt u_gate (

        .rst_n        (gate_rst_n),
        .done_sticky  (gate_done),
        .error_sticky (gate_error),
        .irq_enable   (gate_enable),
        .irq_pending  (gate_pending),
        .irq          (gate_irq)

    );

    // Actual register bank integration
    logic clk = 0;
    logic rst_n = 0;

    logic reg_wr_en = 0;
    logic [31:0] reg_wr_addr = 0;
    logic [31:0] reg_wr_data = 0;
    logic [3:0] reg_wr_strb = 0;
    logic [1:0] reg_wr_resp;

    logic start_pulse;

    logic dma_done = 0;
    logic dma_error = 0;
    logic done_sticky;
    logic error_sticky;

    logic [1:0] irq_enable;
    logic [1:0] irq_pending;

    logic irq;

    always #5 clk = ~clk;

    dma_registers u_registers (

        .clk                   (clk),
        .rst_n                 (rst_n),

        .reg_wr_en             (reg_wr_en),
        .reg_wr_addr           (reg_wr_addr),
        .reg_wr_data           (reg_wr_data),
        .reg_wr_strb           (reg_wr_strb),
        .reg_wr_resp           (reg_wr_resp),

        .reg_rd_en             (1'b0),
        .reg_rd_addr           (32'd0),
        .reg_rd_data           (),
        .reg_rd_resp           (),

        .cfg_src_addr          (),
        .cfg_dst_addr          (),
        .cfg_length            (),
        .cfg_max_burst_beats   (),

        .start_pulse           (start_pulse),

        .dma_busy              (1'b0),
        .dma_done              (dma_done),
        .dma_error             (dma_error),
        .dma_error_code        (4'd5),
        .dma_bytes_done        (32'd0),

        .irq_enable            (irq_enable),
        .done_sticky           (done_sticky),
        .error_sticky          (error_sticky)

    );

    dma_interrupt u_integrated (

        .rst_n        (rst_n),
        .done_sticky  (done_sticky),
        .error_sticky (error_sticky),
        .irq_enable   (irq_enable),
        .irq_pending  (irq_pending),
        .irq          (irq)

    );

    // Software register write
    task automatic reg_write(

        input logic [31:0] addr,
        input logic [31:0] data

    );

        @(negedge clk);

        reg_wr_en   = 1;
        reg_wr_addr = addr;
        reg_wr_data = data;
        reg_wr_strb = 4'hF;

        #1;

        if (reg_wr_resp !== 2'b00)
            $fatal(1, "Register write failed");

        @(posedge clk);
        #1;

        reg_wr_en = 0;

    endtask

    // Simulate hardware status event
    task automatic hardware_event(

        input logic done_event,
        input logic error_event

    );

        @(negedge clk);

        dma_done  = done_event;
        dma_error = error_event;

        @(posedge clk);
        #1;

        dma_done  = 0;
        dma_error = 0;

    endtask

    // Check integrated interrupt result
    task automatic check_irq(

        input logic [1:0] expected_pending,
        input string tag

    );

        #1;

        if (irq_pending !== expected_pending ||
            irq !== (|expected_pending))

            $fatal(1,
                "%s: IRQ mismatch pending=%b expected=%b",
                tag, irq_pending, expected_pending);

        integration_checks++;

        $display("PASS: %s Pending=%b IRQ=%b",
                 tag, irq_pending, irq);

    endtask

    initial begin

        logic [1:0] expected;

        $dumpfile("sim/dma_interrupt.vcd");
        $dumpvars(0, tb_dma_interrupt);

        // Exhaustive standalone verification
        for (int r = 0; r < 2; r++) begin

            for (int en = 0; en < 4; en++) begin

                for (int flags = 0;
                     flags < 4; flags++) begin

                    gate_rst_n  = r[0];
                    gate_enable = en[1:0];

                    gate_done  = flags[0];
                    gate_error = flags[1];

                    expected[0] =
                        gate_rst_n &&
                        gate_done &&
                        gate_enable[0];

                    expected[1] =
                        gate_rst_n &&
                        gate_error &&
                        gate_enable[1];

                    #10;

                    if (gate_pending !== expected ||
                        gate_irq !== (|expected))

                        $fatal(1,
                            "Exhaustive IRQ test failed");

                    gate_checks++;

                end

            end

        end

        $display(
            "PASS: All %0d exhaustive input combinations",
            gate_checks
        );

        // Register bank and IRQ integration
        @(negedge clk);
        rst_n = 1;

        check_irq(0, "Reset default");

        // DONE event with interrupts masked
        hardware_event(1, 0);

        check_irq(0, "Masked completion interrupt");

        if (done_sticky !== 1'b1)
            $fatal(1, "Masked event lost");

        // Enable previously pending completion
        reg_write('h18, 1);

        check_irq(1, "Enable pending completion");

        // Error event while only DONE is enabled
        hardware_event(0, 1);

        check_irq(1, "Error interrupt masked");

        if (error_sticky !== 1'b1)
            $fatal(1, "Masked error event lost");

        // Enable both pending sources
        reg_write('h18, 3);

        check_irq(3, "Both interrupts enabled");

        // Clear DONE; ERROR remains active
        reg_write('h04, 2);

        check_irq(2, "Clear completion only");

        // Disable interrupt sources
        reg_write('h18, 0);

        check_irq(0, "Disable all interrupts");

        if (error_sticky !== 1'b1)
            $fatal(1, "Masking incorrectly cleared status");

        // Re-enable pending ERROR
        reg_write('h18, 2);

        check_irq(2, "Re-enable pending error");

        // Clear ERROR
        reg_write('h04, 4);

        check_irq(0, "Clear error interrupt");

        // New successful DMA event
        reg_write('h18, 3);

        hardware_event(1, 0);

        check_irq(1, "New completion interrupt");

        // Accepted START clears old flags
        reg_write('h00, 1);

        check_irq(0, "START clears old interrupt");

        $display("====================================");
        $display("EXHAUSTIVE CHECKS PASSED: %0d",
                 gate_checks);
        $display("INTEGRATION CHECKS PASSED: %0d",
                 integration_checks);
        $display(" DMA INTERRUPT VERIFICATION PASSED");
        $display("====================================");

        $finish;

    end

    initial begin

        #100000;
        $fatal(1, "INTERRUPT TESTBENCH TIMEOUT");

    end

endmodule

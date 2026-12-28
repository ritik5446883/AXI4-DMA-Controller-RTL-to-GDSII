`timescale 1ns/1ps

module sync_fifo #(

    parameter int DATA_WIDTH = 32,
    parameter int DEPTH      = 16

)(

    input  logic clk,
    input  logic rst_n,

    // Input interface
    input  logic [DATA_WIDTH-1:0] in_data,
    input  logic                  in_valid,
    output logic                  in_ready,

    // Output interface
    output logic [DATA_WIDTH-1:0] out_data,
    output logic                  out_valid,
    input  logic                  out_ready,

    // Status signals
    output logic full,
    output logic empty,

    output logic [$clog2(DEPTH+1)-1:0] occupancy

);

    localparam int PTR_W =
        (DEPTH > 1) ? $clog2(DEPTH) : 1;

    localparam int COUNT_W = $clog2(DEPTH+1);

    logic [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    logic [PTR_W-1:0] wr_ptr;
    logic [PTR_W-1:0] rd_ptr;

    logic push;
    logic pop;

    // FIFO status
    assign full  = (occupancy == COUNT_W'(DEPTH));
    assign empty = (occupancy == '0);

    // Ready-valid interface
    assign in_ready  = rst_n && !full;
    assign out_valid = rst_n && !empty;

    assign push = in_valid  && in_ready;
    assign pop  = out_valid && out_ready;

    // Combinational read data
    assign out_data = out_valid ? mem[rd_ptr] : '0;

    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            wr_ptr    <= '0;
            rd_ptr    <= '0;
            occupancy <= '0;

        end
        else begin

            // Write operation
            if (push) begin

                mem[wr_ptr] <= in_data;

                if (wr_ptr == PTR_W'(DEPTH-1))
                    wr_ptr <= '0;
                else
                    wr_ptr <= wr_ptr + 1'b1;

            end

            // Read operation
            if (pop) begin

                if (rd_ptr == PTR_W'(DEPTH-1))
                    rd_ptr <= '0;
                else
                    rd_ptr <= rd_ptr + 1'b1;

            end

            // Occupancy update
            case ({push, pop})

                2'b10:
                    occupancy <= occupancy + 1'b1;

                2'b01:
                    occupancy <= occupancy - 1'b1;

                default:
                    occupancy <= occupancy;

            endcase

        end

    end

endmodule

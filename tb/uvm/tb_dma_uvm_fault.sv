`timescale 1ns/1ps

module tb_dma_uvm_fault;

    logic clk = 0;
    logic rst_n = 0;

    // AXI4-Lite slave signals
    logic [31:0] s_axi_awaddr;
    logic [2:0]  s_axi_awprot;
    logic s_axi_awvalid;
    logic s_axi_awready;

    logic [31:0] s_axi_wdata;
    logic [3:0]  s_axi_wstrb;
    logic s_axi_wvalid;
    logic s_axi_wready;

    logic [1:0] s_axi_bresp;
    logic s_axi_bvalid;
    logic s_axi_bready;

    logic [31:0] s_axi_araddr;
    logic [2:0]  s_axi_arprot;
    logic s_axi_arvalid;
    logic s_axi_arready;

    logic [31:0] s_axi_rdata;
    logic [1:0]  s_axi_rresp;
    logic s_axi_rvalid;
    logic s_axi_rready;

    // AXI4 master AR/R signals
    logic [3:0]  m_axi_arid;
    logic [31:0] m_axi_araddr;
    logic [7:0]  m_axi_arlen;
    logic [2:0]  m_axi_arsize;
    logic [1:0]  m_axi_arburst;
    logic        m_axi_arlock;
    logic [3:0]  m_axi_arcache;
    logic [2:0]  m_axi_arprot;
    logic [3:0]  m_axi_arqos;
    logic [3:0]  m_axi_arregion;
    logic        m_axi_arvalid;
    logic        m_axi_arready;

    logic [3:0]  m_axi_rid;
    logic [31:0] m_axi_rdata;
    logic [1:0]  m_axi_rresp;
    logic        m_axi_rlast;
    logic        m_axi_rvalid;
    logic        m_axi_rready;

    // AXI4 master AW/W/B signals
    logic [3:0]  m_axi_awid;
    logic [31:0] m_axi_awaddr;
    logic [7:0]  m_axi_awlen;
    logic [2:0]  m_axi_awsize;
    logic [1:0]  m_axi_awburst;
    logic        m_axi_awlock;
    logic [3:0]  m_axi_awcache;
    logic [2:0]  m_axi_awprot;
    logic [3:0]  m_axi_awqos;
    logic [3:0]  m_axi_awregion;
    logic        m_axi_awvalid;
    logic        m_axi_awready;

    logic [31:0] m_axi_wdata;
    logic [3:0]  m_axi_wstrb;
    logic        m_axi_wlast;
    logic        m_axi_wvalid;
    logic        m_axi_wready;

    logic [3:0] m_axi_bid;
    logic [1:0] m_axi_bresp;
    logic m_axi_bvalid;
    logic m_axi_bready;

    logic irq;

    // Error injection
    logic rd_error_enable;
    logic [31:0] rd_error_addr;

    logic wr_error_enable;
    logic [31:0] wr_error_addr;

    localparam logic [31:0] SENTINEL = 32'hA5A5A5A5;

    int passed_tests = 0;
    int checked_words = 0;

    // Complete DMA RTL
    axi_dma_top dut (.*);

    // Behavioral AXI memory
    axi_memory_model u_mem (.*);

    import uvm_pkg::*;
    import dma_uvm_pkg::*;
    import dma_system_uvm_pkg::*;
    import dma_fault_uvm_pkg::*;

    axi_lite_if axil(clk, rst_n);

    dma_system_if sys_if(clk, rst_n);
    dma_fault_if fault_if();

    initial clk = 0;

    always #5 clk = ~clk;

    initial begin

        rst_n = 0;







        repeat (4) @(negedge clk);

        rst_n = 1;

    end

    assign s_axi_awaddr = axil.awaddr;
    assign s_axi_awprot = axil.awprot;
    assign s_axi_awvalid = axil.awvalid;
    assign s_axi_wdata = axil.wdata;
    assign s_axi_wstrb = axil.wstrb;
    assign s_axi_wvalid = axil.wvalid;
    assign s_axi_bready = axil.bready;
    assign s_axi_araddr = axil.araddr;
    assign s_axi_arprot = axil.arprot;
    assign s_axi_arvalid = axil.arvalid;
    assign s_axi_rready = axil.rready;
    assign axil.awready = s_axi_awready;
    assign axil.wready = s_axi_wready;
    assign axil.bresp = s_axi_bresp;
    assign axil.bvalid = s_axi_bvalid;
    assign axil.arready = s_axi_arready;
    assign axil.rdata = s_axi_rdata;
    assign axil.rresp = s_axi_rresp;
    assign axil.rvalid = s_axi_rvalid;
    assign sys_if.araddr = m_axi_araddr;
    assign sys_if.arlen = m_axi_arlen;
    assign sys_if.arvalid = m_axi_arvalid;
    assign sys_if.arready = m_axi_arready;
    assign sys_if.rdata = m_axi_rdata;
    assign sys_if.rid = m_axi_rid;
    assign sys_if.rresp = m_axi_rresp;
    assign sys_if.rvalid = m_axi_rvalid;
    assign sys_if.rready = m_axi_rready;
    assign sys_if.rlast = m_axi_rlast;
    assign sys_if.awaddr = m_axi_awaddr;
    assign sys_if.awlen = m_axi_awlen;
    assign sys_if.awvalid = m_axi_awvalid;
    assign sys_if.awready = m_axi_awready;
    assign sys_if.wdata = m_axi_wdata;
    assign sys_if.wstrb = m_axi_wstrb;
    assign sys_if.wvalid = m_axi_wvalid;
    assign sys_if.wready = m_axi_wready;
    assign sys_if.wlast = m_axi_wlast;
    assign sys_if.bid = m_axi_bid;
    assign sys_if.bresp = m_axi_bresp;
    assign sys_if.bvalid = m_axi_bvalid;
    assign sys_if.bready = m_axi_bready;


    assign sys_if.irq = irq;

    assign rd_error_enable = fault_if.rd_error_enable;
    assign wr_error_enable = fault_if.wr_error_enable;
    assign rd_error_addr = fault_if.rd_error_addr;
    assign wr_error_addr = fault_if.wr_error_addr;

    always @(posedge clk) begin

        if (sys_if.access_en) begin

            if (sys_if.access_write)

                u_mem.mem[sys_if.access_addr >> 2] =
                    sys_if.access_wdata;

            else

                sys_if.access_rdata =
                    u_mem.mem[sys_if.access_addr >> 2];

        end

    end

    initial begin

        uvm_config_db#(virtual axi_lite_if)::set(

            null,
            "uvm_test_top.*",
            "vif",
            axil

        );

        uvm_config_db#(virtual dma_system_if)::set(

            null,
            "uvm_test_top.*",
            "sys_vif",
            sys_if

        );


        uvm_config_db#(virtual dma_fault_if)::set(

            null,
            "uvm_test_top.*",
            "fault_vif",
            fault_if

        );

        run_test();


    end

    initial begin

        #100000000;

        $fatal(1, "UVM DMA system timeout");

    end

endmodule


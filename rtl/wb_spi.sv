`include "spi_types.sv"
`include "spi_controller_fsm.sv"
`include "spi_csr.sv"

`default_nettype none
module wb_spi
    import  spi_types::*;
(
    // Wishbone ports
    input  wire                 wb_clk_i,
    input  wire                 wb_rst_i, 
    input  wire                 wb_stb_i, //If the processor is requesting a valid transfer
    input  wire                 wb_cyc_i, //If the processor is initiating or maintaining a bus cycle
    input  wire                 wb_we_i,  // READ = 0,  WRITE = 1
    input  wire [3:0]           wb_sel_i, //which byte lane to accesss
    input  wire [31:0]          wb_dat_i,
    input  wire [31:0]          wb_adr_i,

    output logic                wb_ack_o,
    output logic [31:0]         wb_dat_o,

    // SPI master ports
    output wire                 sclk_o,
    output wire                 cs_o,
    input  wire                 miso_i,
    output wire                 mosi_o,

    // Interrupt flag
    output logic                irq_o
);

//==================
// INTERNAL SIGNALS
//==================

// csr-to-controller fsm interconnections
t_spi_csr_data csr_to_fsm_data;
t_spi_csr_data fsm_to_csr_data;

logic rx_fifo_pop;
logic tx_fifo_push;

//==============
// MAIN MODULES
//==============

// control status register
spi_csr csr(
    // wishbone interface
    .wb_clk_i(wb_clk_i),
    .wb_rst_i(wb_rst_i), 
    .wb_stb_i(wb_stb_i),
    .wb_cyc_i(wb_cyc_i),
    .wb_we_i(wb_we_i),
    .wb_sel_i(wb_sel_i),
    .wb_dat_i(wb_dat_i),
    .wb_adr_i(wb_adr_i),

    .wb_ack_o(wb_ack_o),
    .wb_dat_o(wb_dat_o),

    // csr internal signals
    .csr_data_i(fsm_to_csr_data),
    .csr_data_o(csr_to_fsm_data),

    .rx_fifo_pop_o(rx_fifo_pop),
    .tx_fifo_push_o(tx_fifo_push),

    //interupt out
    .irq_o(irq_o)
);

// spi controller fsm
spi_controller_fsm spi_controller(
    .clk_i(wb_clk_i),
    .rst_i(wb_rst_i),
    .csr_data_i(csr_to_fsm_data),
    .csr_data_o(fsm_to_csr_data),
    .rx_fifo_pop_i(rx_fifo_pop),
    .tx_fifo_push_i(tx_fifo_push),
    .sclk_o(sclk_o),
    .cs_o(cs_o),
    .mosi_o(mosi_o),
    .miso_i(miso_i)
);

endmodule
`default_nettype wire
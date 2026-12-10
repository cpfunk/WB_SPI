`include "spi_master_sm.sv"
`include "spi_wb_config_reg.sv"
 
module wb_spi
import spi_types::*;
(
     // Wishbone clock and reset
    input  logic        wb_clk_i,
    input  logic        wb_rst_i,

    // Wishbone slave interface to the processor
    input  logic        wbs_cyc_i,
    input  logic        wbs_stb_i,
    input  logic        wbs_we_i,
    input  logic [3:0]  wbs_sel_i,
    input  logic [31:0] wbs_adr_i,
    input  logic [31:0] wbs_dat_i,
    output logic        wbs_ack_o,
    output logic [31:0] wbs_dat_o,

    // SPI controller interface to the target
    output logic        sclk_o,
    output logic        cs_o,       // Active low
    output logic        mosi_o,
    input  logic        miso_i,
    input logic eot,
    // Interrupt to the processor
    output logic        irq_o
);

localparam DATA_W = 32;
logic master_busy;
t_spi_csr_regfile regfile_wtm; //regfile sent from wisbone to master 
t_spi_csr_regfile regfile_mtw; //regfile sent from master to wishbone
logic wi;
logic ri;

 /*////////////////////////////////////
   MASTER STATE MACHINE MODULE
    ////////////////////////////////////*/
    
spi_master_sm # (
    .DATA_WIDTH(DATA_W)
) master (
    .clk_i(wb_clk_i),
    .rst_i(wb_rst_i),
    .en_i(regfile_wtm.gclk.en),
    .write_i(wi),
    .read_i(ri),
    .csr_data_i(regfile_wtm),
    .csr_data_o(regfile_mtw),
    .sclk_o(sclk_o),
    .cs_o(cs_o),
    .mosi_o(mosi_o),
    .miso_i(miso_i)
);

assign master_busy = regfile_mtw.status.busy;

/*////////////////////////////////////
   WHISBONE BUS MODULE
    ////////////////////////////////////*/
spi_wb_config_reg wb_bus(
    // 1. Wishbone slave interface
    .wb_clk_i    (wb_clk_i),
    .wb_rst_i    (wb_rst_i),
    .wbs_stb_i   (wbs_stb_i),
    .wbs_cyc_i   (wbs_cyc_i),
    .wbs_we_i    (wbs_we_i),
    .wbs_sel_i   (wbs_sel_i),
    .wbs_dat_i   (wbs_dat_i),
    .wbs_adr_i   (wbs_adr_i),
    .wbs_ack_o   (wbs_ack_o),
    .wbs_dat_o   (wbs_dat_o),

    // 2. SPI register file
    .spi_regfile (regfile_wtm),

    // 3. Controller status
    .busy_i      (master_busy),

    // 4. TX FIFO interface
    .tx_full_i   (regfile_mtw.status.tx_full),
    .tx_empty_i  (regfile_mtw.status.tx_empty),
    .tx_push_o   (wi),

    // 5. RX FIFO interface
    .rx_full_i   (regfile_mtw.status.rx_full),
    .rx_empty_i  (regfile_mtw.status.rx_empty),
    .rx_data_i   (regfile_mtw.data.data),
    .rx_pop_o    (ri),

    // 6. Interrupt logic
    .eot_i       (eot),
    .irq_o       (irq_o)
);


endmodule
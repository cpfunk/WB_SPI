module spi_target_input (

    // System clock and reset
    input logic wb_clk_i,
    input logic wb_rst_i,

    // Signals from external SPI controller
    input logic spi_sclk_i,
    input logic spi_cs_i,
    input logic spi_mosi_i,

    // Configuration from target_regs
    input logic cpol_i,
    input logic cpha_i,

    // Outputs to target state machine
    output logic mosi_o,
    output logic selected_o,

    output logic cs_start_o,
    output logic cs_end_o,

    output logic sample_o,
    output logic shift_o
);

    logic sclk_prev;
    logic cs_prev;

    logic sclk_rise;
    logic sclk_fall;

    logic leading_edge;
    logic trailing_edge;

    // Synchronize external SPI signals
    always_ff @(posedge wb_clk_i) begin
        if (wb_rst_i) begin
            sclk_meta <= 1'b0;
            sclk_sync <= 1'b0;
            sclk_prev <= 1'b0;

            cs_meta   <= 1'b1;
            cs_sync   <= 1'b1;
            cs_prev   <= 1'b1;

            mosi_meta <= 1'b0;
            mosi_sync <= 1'b0;
        end
        else begin
            sclk_meta <= spi_sclk_i;
            sclk_sync <= sclk_meta;
            sclk_prev <= sclk_sync;

            cs_meta   <= spi_cs_i;
            cs_sync   <= cs_meta;
            cs_prev   <= cs_sync;

            mosi_meta <= spi_mosi_i;
            mosi_sync <= mosi_meta;
        end
    end

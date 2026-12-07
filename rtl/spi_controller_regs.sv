module spi_controller_regs (

    // Wishbone slave interface
    input logic wb_clk_i,
    input logic wb_rst_i,

    input logic wbs_stb_i,
    input logic wbs_cyc_i,
    input logic wbs_we_i,

    input logic [3:0]  wbs_sel_i,
    input logic [31:0] wbs_dat_i,
    input logic [31:0] wbs_adr_i,

    output logic        wbs_ack_o,
    output logic [31:0] wbs_dat_o,

    // Controller configuration
    output logic [31:0] ctrl_o,
    output logic [31:0] prescale_o,
    output logic        gclk_en_o,

    // Controller status
    input logic busy_i,

    // TX FIFO interface
    input  logic        tx_empty_i,
    input  logic        tx_full_i,
    output logic        tx_push_o,
    output logic [31:0] tx_data_o,

    // RX FIFO interface
    input  logic        rx_empty_i,
    input  logic        rx_full_i,
    input  logic [31:0] rx_data_i,
    output logic        rx_pop_o

);

    // Register mapping
    localparam logic [4:0] ADDR_CTRL     = 5'h00;
    localparam logic [4:0] ADDR_STATUS   = 5'h04;
    localparam logic [4:0] ADDR_DATA     = 5'h08;
    localparam logic [4:0] ADDR_PRESCALE = 5'h0C;
    localparam logic [4:0] ADDR_GCLK     = 5'h10;

    logic [4:0] offset;
    logic request;
    logic blocked;

    assign offset = wbs_adr_i[4:0];

    assign request = wbs_cyc_i &&
                     wbs_stb_i &&
                     !wb_rst_i;

    // Stall DATA access if FIFO cannot
    // perform the requested operation
    assign blocked = (offset == ADDR_DATA) &&
                     (|wbs_sel_i) &&
                     ((wbs_we_i && tx_full_i) ||
                      (!wbs_we_i && rx_empty_i));

    // Wishbone acknowledgement
    assign wbs_ack_o = request && !blocked;

    // TX FIFO push
    assign tx_push_o = wbs_ack_o &&
                       wbs_we_i &&
                       (offset == ADDR_DATA) &&
                       (|wbs_sel_i);

    // RX FIFO pop
    assign rx_pop_o = wbs_ack_o &&
                      !wbs_we_i &&
                      (offset == ADDR_DATA) &&
                      (|wbs_sel_i);

    // TX data with byte selection
    always_comb begin

        tx_data_o = 32'd0;

        for (int i = 0; i < 4; i++) begin

            if (wbs_sel_i[i])
                tx_data_o[i*8 +: 8] =
                    wbs_dat_i[i*8 +: 8];

        end
    end

    // Register write logic
    always_ff @(posedge wb_clk_i) begin

        if (wb_rst_i) begin

            ctrl_o     <= 32'h0000_0040;
            prescale_o <= 32'h0000_0002;
            gclk_en_o  <= 1'b1;

        end else if (wbs_ack_o && wbs_we_i) begin

            case (offset)

                ADDR_CTRL: begin

                    for (int i = 0; i < 4; i++) begin

                        if (wbs_sel_i[i])
                            ctrl_o[i*8 +: 8]
                                <= wbs_dat_i[i*8 +: 8];

                    end
                end

                ADDR_PRESCALE: begin

                    for (int i = 0; i < 4; i++) begin

                        if (wbs_sel_i[i])
                            prescale_o[i*8 +: 8] <= wbs_dat_i[i*8 +: 8];

                    end
                end

                ADDR_GCLK: begin

                    if (wbs_sel_i[0])
                        gclk_en_o <= wbs_dat_i[0];

                end

                default: begin end

            endcase
        end
    end

    // Register read logic
    always_comb begin

        wbs_dat_o = 32'd0;

        case (offset)

            ADDR_CTRL:
                wbs_dat_o = ctrl_o;

            ADDR_STATUS:
                wbs_dat_o = {
                    27'd0,
                    rx_full_i,
                    rx_empty_i,
                    tx_full_i,
                    tx_empty_i,
                    busy_i
                };

            ADDR_DATA:
                wbs_dat_o = rx_empty_i ?
                            32'd0 : rx_data_i;

            ADDR_PRESCALE:
                wbs_dat_o = prescale_o;

            ADDR_GCLK:
                wbs_dat_o = {31'd0, gclk_en_o};

            default:
                wbs_dat_o = 32'd0;

        endcase
    end

endmodule
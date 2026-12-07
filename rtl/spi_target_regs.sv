//This module is part of the SPI target that communicats with the processor overWishbone
module spi_target_regs (
    // Wishbone slave interface, matching the host wrapper
    input  logic        wb_clk_i,
    input  logic        wb_rst_i, //Active high reset
    input  logic        wbs_stb_i, //if the processor is requesting a transfer from this peripheral.
    input  logic        wbs_cyc_i, //If the processor has a Wishbone bus cycle in progress.
    input  logic        wbs_we_i, //1 for write ,0 is read
    input  logic [3:0]  wbs_sel_i, //select which byte of tx_data that are transmitted over wishbone
    input  logic [31:0] wbs_dat_i, //The value coming from the processor during a write
    input  logic [31:0] wbs_adr_i, //The address the processor want to access
    output logic        wbs_ack_o, //Tells the processor that this block can complete the transfer .
    output logic [31:0] wbs_dat_o, //	The value going back to the processor during a read.

    // Stored settings and transmit word for the SPI logic
    //CPOL = 0 , Cpha =0 ,SCLK idle = low --> target samples MOSI on Rising edge and target changes MSIO on Falling edge
    // CPOL =0 , CPHA= 1 ,SCLK idle = low --> target samples MOSI on Falling edge and target changes MSIO on RISING edge
    //CPOL =1 , CPHA= 0 ,SCLK idle = HIGH --> target samples MOSI on Falling edge and target changes MSIO on RISING edge
    //CPOL =1 , CPHA= 1 ,SCLK idle = HIGH --> target samples MOSI on rising edge and target changes MSIO on FALLING edge
    output logic        cpol_o,
    output logic        cpha_o,
    output logic [2:0]  frame_bytes_o,//Number of bytes per frame, you can use this to set the size of the transmitted data
    output logic [31:0] tx_data_o,//If the processor writes to the target, the data will be stored here

    // SPI status and FIFO read interface, all in the wb_clk_i domain
    input  logic        busy_i,
    input  logic        rx_ready_i,
    input  logic        rx_full_i,
    input  logic [31:0] rx_data_i,//oldest unread Frame stored in the target's received FIFO that will be sent to the processor for a read request
    output logic        rx_pop_o //When the processor complete a Wishbone read of rx_data or wbs_dat_o for this module I creates --> frame is ready --> pops the frame
);
//offset from base for the target withbone buss
    localparam logic [3:0] ADDR_CONFIG = 4'h0;
    localparam logic [3:0] ADDR_TX     = 4'h4;
    localparam logic [3:0] ADDR_RX     = 4'h8;
    localparam logic [3:0] ADDR_STATUS = 4'hC;

    logic [3:0] offset;
    logic [2:0] requested_bytes;

    assign offset          = wbs_adr_i[3:0];
    assign requested_bytes = wbs_dat_i[4:2]; //lenght of the data frame , bit 1 and 0 will be for CPOL and CPHA

    // Zero-wait-state Wishbone Classic interface.
    // A transfer completes on a rising clock edge with ACK asserted.
    assign wbs_ack_o = wbs_cyc_i && wbs_stb_i && !wb_rst_i; //it can only complete a transfer if there is a cycle in progress + the processor is requesting from it + reset is not set

    // The FIFO presents its oldest word on rx_data_i before the pop.
    assign rx_pop_o = wbs_ack_o && !wbs_we_i &&
                      (offset == ADDR_RX) && (|wbs_sel_i) && rx_ready_i;

    // Processor writes
    always_ff @(posedge wb_clk_i) begin
        if (wb_rst_i) begin
            cpol_o        <= 1'b0;
            cpha_o        <= 1'b0;
            frame_bytes_o <= 3'd1;
            tx_data_o     <= 32'd0;
        end else if (wbs_ack_o && wbs_we_i) begin
            case (offset)
                ADDR_CONFIG: begin
                    // CONFIG fields all fit in the low byte.
                    // Accept frame lengths of 1, 2, 3, or 4 bytes.
                    if (wbs_sel_i[0] && requested_bytes >= 3'd1 && requested_bytes <= 3'd4) 
                    begin
                        cpha_o        <= wbs_dat_i[0];
                        cpol_o        <= wbs_dat_i[1];
                        frame_bytes_o <= requested_bytes;
                    end
                end
                //The +: means the numbers of bits it will select after 8*lane
                ADDR_TX: begin
                    for (int lane = 0; lane < 4; lane++) begin
                        if (wbs_sel_i[lane])
                            tx_data_o[8*lane +: 8] <= wbs_dat_i[8*lane +: 8];
                    end
                end

                default: begin end
            endcase
        end
    end

    // Processor reads
    always_comb begin
        case (offset)
            ADDR_CONFIG: wbs_dat_o = {27'd0, frame_bytes_o, cpol_o, cpha_o}; //If the processor tries to read config, fill other 27 bits with 0 and the 5 most significant bits will be the config bits
            ADDR_RX:     wbs_dat_o = rx_ready_i ? rx_data_i : 32'd0;
            ADDR_STATUS: wbs_dat_o = {29'd0, rx_full_i, rx_ready_i, busy_i};
            default:     wbs_dat_o = 32'd0;
        endcase
    end

endmodule
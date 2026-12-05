module spi_wb_config_reg
    import spi_types::*;
    
(
    // 1. Wishbone slave interface
    input  logic        wb_clk_i,
    input  logic        wb_rst_i, 
    input  logic        wbs_stb_i, //If the processor is requesting a valid transfer
    input  logic        wbs_cyc_i, //If the processor is initiating or maintaining a bus cycle
    input  logic        wbs_we_i,
    input  logic [3:0]  wbs_sel_i, //which byte lane to accesss
    input  logic [31:0] wbs_dat_i,
    input  logic [31:0] wbs_adr_i,

    output logic        wbs_ack_o,
    output logic [31:0] wbs_dat_o,

    // 2. SPI register file
    output var t_spi_regfile spi_regfile,
    
    // 3. Controller status
    input logic busy_i,

    // 4. TX FIFO interface
    input  logic        tx_full_i,
    input  logic        tx_empty_i,
    output logic        tx_push_o,
    output logic [15:0] tx_data_o,

    // 5. RX FIFO interface
    input  logic        rx_full_i,
    input  logic        rx_empty_i,
    input  logic [15:0] rx_data_i,
    output logic        rx_pop_o,

    //interupt logic
    input logic eot_i,
    output logic irq_o
);

    // 6. Register address mapping
    localparam logic [4:0] ADDR_CTRL     = 5'h00;
    localparam logic [4:0] ADDR_STATUS   = 5'h04;
    localparam logic [4:0] ADDR_DATA     = 5'h08;
    localparam logic [4:0] ADDR_PRESCALE = 5'h0C;
    localparam logic [4:0] ADDR_GCLK     = 5'h10;
    localparam logic [4:0] ADDR_INTR = 5'h14;
    
    // 7. Internal configuration registers
    ctrl_r_t     ctrl_r;
    prescale_r_t prescale_r;
    gclk_r_t     gclk_r;
    data_r_t data_r;
    status_r_t   status;
    
    //Interupt signal
   
    ic_r_t ic_r;
    ris_r_t ris_r;
    im_r_t im_r;

    logic [3:0] im_r;
    logic [3:0] ris;
    logic [3:0] mis;
    logic [3:0] ic;

    logic eot_pending;
    // 8. Internal Wishbone control signals
    logic [4:0] offset;

    logic request;
    logic blocked;
    logic data_selected;

    // 9. Address decoding
    // TODO
    assign offset = wbs_adr_i[4:0];

    // 10. Wishbone request and acso knowledgment
    // TODO
    assign request = !wb_rst_i & wbs_cyc_i & wbs_stb_i; // consider if request can be completed

    assign data_selected = wbs_sel_i[0] || wbs_sel_i[1]; //Reg has 32 bits but FIFO is only 16 --> must select byte 0 or 1 
 
    //whether the processor can write or read depends on the FIFO status
    assign blocked = (offset == ADDR_DATA) &&
                 data_selected &&
                 ((wbs_we_i && tx_full_i) || //Write but the Tx fifo is full
                 (!wbs_we_i && rx_empty_i)); //Read but rx is empty 


    assign wbs_ack_o = request && !blocked;
    // 11. TX FIFO write interface
    // TODO
    assign tx_push_o = wbs_ack_o && wbs_we_i && (offset == ADDR_DATA) && data_selected ; // dont need to check full here because data selecte has already checked the wbs and txful case
    assign tx_data_o[7:0] = wbs_sel_i[0] ? wbs_dat_i[7:0] : 8'd0;

    assign tx_data_o[15:8] = wbs_sel_i[1] ? wbs_dat_i[15:8] : 8'd0;
    // 12. RX FIFO read interface
    assign rx_pop_o = wbs_ack_o && !wbs_we_i && (offset == ADDR_DATA) && data_selected  ;
    // 13. STATUS register generation
    always_comb begin
        status = 32'd0;
        status.rx_full = rx_full_i;
        status.rx_empty = rx_empty_i;
        status.tx_full = tx_full_i;
        status.tx_empty = tx_empty_i;
        status.busy = busy_i;
    end 
                
    // 14. Register reset and write operations
    // TODO: always_ff
    always_ff @(posedge wb_clk_i) begin
        if (wb_rst_i) begin 
            ctrl_r     <= 32'h00000040;
            prescale_r <= 32'h00000002;
            gclk_r     <= 32'h00000001;
            im_r       <= 4'b0000;
        end 
        if (wbs_we_i && !wb_rst_i && wbs_ack_o)begin
            case(offset)
                ADDR_CTRL:begin 
                    if (wbs_sel_i[0]) begin
                        ctrl_r.frame_size <= wbs_dat_i[5];
                        ctrl_r.order <= wbs_dat_i[4];
                        ctrl_r.cs_out <= wbs_dat_i[3];
                        ctrl_r.cs_manual <= wbs_dat_i[2];
                        ctrl_r.mode <= wbs_dat_i[1:0];
                    end 
                end
                ADDR_GCLK:begin
                    if (wbs_sel_i[0])begin
                    gclk_r.en <= wbs_dat[0];
                    end
                end
                ADDR_PRESCALE: begin 
                    if (wbs_sel_i[0]) begin
                        prescale_r.data <= wbs_dat_i[7:0];
                        if (wbs_sel_i[1])
                            prescale_r.data <= wbs_dat_i[15:8];
                    end
                end 
                ADDR_INTR : begin
                    if (wbs_sel_i[0])begin
                        im_r <= wbs_dat_i[3:0];
                    end
                end
            endcase
        end
    end
    //READ MODE
    always_comb begin
        if (wb_rst_i) wbs_dat_o = 32'd0;
        else begin
            case(offset)
                    ADDR_CTRL:begin 
                        wbs_dat_o = ctrl_r;
                    end
                    ADDR_GCLK:begin
                        wbs_dat_o = gclk_r;
                    end
                    ADDR_PRESCALE: begin 
                        wbs_dat_o = prescale_r;
                    end 
                    ADDR_INTR : begin
                        
                    end
                    ADDR_STATUS : begin
                        wbs_dat_o = status_r_t;
                    end
                    ADDR_DATA : begin 
                        data_r.data = rx_data_i;
                        wbs_dat_o = data_r;
                        if (wbs_ack_o && wbs_we_i && wbs_sel_i [1]){

                        }
                    end
            endcase
        end
    end
    //Interupt logic--> still working not complete yet
    assign ris.rxne = !rx_empty_i;
    assign ris.txe  = tx_empty_i;
    assign ris.txf  = tx_full_i;
    assign ris.eot  = eot_pending;
    // Masked interrupt status
    assign mis = ris & im_r;
    assign irq_o = |mis; //bit wise or here
    //Update Regfile
    always_comb begin
        spi_regfile.ctrl = ctrl_r;
        spi_regfile.status = status;
        spi_regfile.data = data_r;
        spi_regfile.prescale_r_t = prescale_r;

        spi_regfile.im = im_r;
        spi_regfile.ris = ris_r;

        spi_regfile.mis = mis_r;

        spi_regfile.ic = ic_r;

        spi_regfile.gclk = gclk_r;
    end
endmodule
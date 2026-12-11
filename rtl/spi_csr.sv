`include "spi_types.sv"

// Wishbone compatable Control Status Register (CSR)

`default_nettype none
module spi_csr
    import spi_types::*;
(
    // wishbone interface
    input  wire             wb_clk_i,
    input  wire             wb_rst_i,
    input  wire             wb_stb_i, //If the processor is requesting a valid transfer
    input  wire             wb_cyc_i, //If the processor is initiating or maintaining a bus cycle
    input  wire             wb_we_i,  // READ = 0,  WRITE = 1
    input  wire [3:0]       wb_sel_i, //which byte lane to accesss
    input  wire [31:0]      wb_dat_i,
    input  wire [31:0]      wb_adr_i,

    output logic            wb_ack_o,
    output logic [31:0]     wb_dat_o,

    // csr signals
    input  t_spi_csr_data   csr_data_i,
    output t_spi_csr_data   csr_data_o,

    // tx write and rx read pulses
    output logic            rx_fifo_pop_o,
    output logic            tx_fifo_push_o,

    //interupt logic
    output wire             irq_o
);

    //==================
    // REGISTER SIGNALS
    //==================

    // register address mapping
    localparam [5:0] SPI_CTRL_R   = 6'h00;  // Core configuration: SPI mode, frame size, bit order, CS control
    localparam [5:0] SPI_STATUS_R = 6'h04;  // Live bus busy flag and TX/RX FIFO status flags
    localparam [5:0] SPI_DATA_R   = 6'h08;  // Write pushes to TX FIFO; Read pops from RX FIFO
    localparam [5:0] SPI_PR_R     = 6'h0C;  // Prescale: clock divider setting SCLK frequency relative to GCLK
    localparam [5:0] SPI_IM_R     = 6'h10;  // Gated Clock Enable (note: overlaps 0x10 with IM)
    localparam [5:0] SPI_RIS_R    = 6'h14;  // Interrupt Mask (1 = enable, 0 = mask)
    localparam [5:0] SPI_MIS_R    = 6'h18;  // Raw Interrupt Status (unmasked hardware flags)
    localparam [5:0] SPI_IC_R     = 6'h1C;  // Masked Interrupt Status (RIS & IM)
    localparam [5:0] SPI_GCLK_R   = 6'h20;  // Interrupt Clear (write 1 to clear sticky error flags)
    // registers
    ctrl_r_t    spi_ctrl_r;
    // status_r_t  spi_status_r; // Use output from controller fsm instead
    // data_r_t    spi_data_r;   // Connected to TX FIFO
    pr_r_t      spi_pr_r;
    gclk_r_t    spi_gclk_r;
    im_r_t      spi_im_r;
    ris_r_t     spi_ris_r;
    mis_r_t     spi_mis_r;
    ic_r_t      spi_ic_r;

    //================
    // STATUS SINGALS
    //================

    // lower 6 bits used for wishbone addressing
    wire [5:0] offset = wb_adr_i[5:0];

    //================
    // STATUS SINGALS
    //================

    // Wishbone request and acso knowledgment
    wire request    = !wb_rst_i & wb_cyc_i & wb_stb_i; // consider if request can be completed
 
    // status signals
    wire tx_full    = csr_data_i.status.tx_full;
    wire rx_empty   = csr_data_i.status.rx_empty;
    wire busy       = csr_data_i.status.busy;

    // clock gating signal
    wire en         = spi_gclk_r.en;

    // rx fifo not empty signal
    wire rxne       = csr_data_i.ris.rxne;
    
    always @(*) begin
        // only ack if the register
        // exists in the peripheral
        wb_ack_o = '0;
        case(offset)
            SPI_CTRL_R,
            SPI_STATUS_R,
            SPI_DATA_R,
            SPI_PR_R,
            SPI_GCLK_R,
            SPI_IM_R,
            SPI_RIS_R,
            SPI_MIS_R,
            SPI_IC_R: begin
                wb_ack_o = request;
            end
        endcase
    end
    
    //=============
    // WRITE LOGIC
    //=============
   
    // main register reset and write operations
    always @(posedge wb_clk_i) begin
        if (wb_rst_i) begin
            spi_ctrl_r  <= 'h40; // enable bit on by default
            spi_pr_r    <= '0;
            spi_gclk_r  <= '0;
            spi_im_r    <= '0;
        end
        else begin
            if (wb_we_i)begin
                case(offset)
                    SPI_CTRL_R: begin
                        // control register
                        if (!busy) begin
                            spi_ctrl_r  <= wb_dat_i;
                        end
                    end
                    SPI_STATUS_R: begin
                        // status register
                        // READ ONLY
                    end
                    SPI_DATA_R: begin
                        // data register
                        // WRITTEN DIRECTLY TO TX FIFO
                    end
                    SPI_PR_R: begin
                        // prescale register
                        if (!busy) begin
                            spi_pr_r    <= wb_dat_i;
                        end
                    end
                    SPI_GCLK_R: begin
                        // clock gating register
                        spi_gclk_r <= wb_dat_i;
                    end
                    SPI_IM_R: begin
                        // interrupt mask register
                        spi_im_r    <= wb_dat_i;
                    end
                    SPI_RIS_R: begin
                        // raw interrupt status
                        // READ ONLY
                    end
                    SPI_MIS_R: begin
                        // masked interrupt status
                        // READ ONLY                        
                    end
                    SPI_IC_R: begin
                        // interrupt clear register
                        // COMBINATORICAL INPUT
                    end
                endcase
            end
        end
    end

    
    //====================================
    // OUTPUT ASSIGNMENT TO STATE MACHINE
    //====================================

    // combinatorical block for data and interrupt clear writes
    always @(*) begin
        csr_data_o.ctrl     = spi_ctrl_r;
        csr_data_o.data     = '0;
        csr_data_o.prescale = spi_pr_r;
        csr_data_o.gclk     = spi_gclk_r;
        csr_data_o.im       = '0;
        csr_data_o.ris      = '0;
        csr_data_o.mis      = '0;
        csr_data_o.ic       = '0;

        tx_fifo_push_o      = '0;
        spi_ic_r            = '0;

        if (wb_we_i && wb_ack_o)begin
            case(offset)
                SPI_DATA_R: begin
                    // data register
                    tx_fifo_push_o  = '1;
                    csr_data_o.data = wb_dat_i;
                end
                SPI_IC_R: begin
                    // interrupt clear signal
                    spi_ic_r = wb_dat_i;
                end
            endcase
        end
    end

    //============
    // READ LOGIC
    //============

    always @(*) begin
        wb_dat_o = '0;
        rx_fifo_pop_o = '0;

        if (!wb_we_i) begin
            case(offset)
                SPI_CTRL_R: begin
                    // control register
                    wb_dat_o   = spi_ctrl_r;
                end
                SPI_STATUS_R: begin
                    // status register
                    wb_dat_o   = csr_data_i.status;
                end
                SPI_DATA_R: begin
                    // data register
                    if (rxne) begin // only read when not empty
                        wb_dat_o = csr_data_i.data;
                        rx_fifo_pop_o   = '1;
                    end
                end
                SPI_PR_R: begin
                    // prescale register
                    wb_dat_o   = spi_pr_r;
                end
                SPI_GCLK_R: begin
                    // clock gating register
                    wb_dat_o   = spi_gclk_r;
                end
                SPI_IM_R: begin
                    // interrupt mask register
                    wb_dat_o   = spi_im_r;
                end
                SPI_RIS_R: begin
                    // raw interrupt status
                    wb_dat_o   = spi_ris_r;
                end
                SPI_MIS_R: begin
                    // masked interrupt status
                    wb_dat_o   = spi_mis_r;
                end
                SPI_IC_R: begin
                    // interrupt clear register
                    // WRITE ONLY
                end
            endcase
        end
    end

    //=================
    // INTERRUPT LOGIC
    //=================

    wire [31:0] ris = (spi_ris_r | csr_data_i.ris) & ~spi_ic_r;

    //clocked interrupt registers
    always @(posedge wb_clk_i) begin
        if (wb_rst_i) begin
            spi_ris_r   <= '0;
            spi_mis_r   <= '0;
        end
        else begin
            spi_ris_r   <= ris;
            spi_mis_r   <= ris & spi_im_r;
        end
    end

    assign irq_o = |(ris & spi_im_r);
    
endmodule
`default_nettype wire
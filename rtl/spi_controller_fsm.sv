// main spi controller state machine

/*//////////////////////////////////////////////////////////////////////////////////////////////
FIXME:  Because load_shift_reg = !tx_fifo_empty && shift_empty, confirm in waveforms that
        shift_empty deasserts on the very next clock edge after load_i is sampled.
        Otherwise, if shift_empty takes an extra cycle to drop, load_shift_reg
        will pulse for two cycles and pop two words out of tx_fifo instead of one.
/////////////////////////////////////////////////////////////////////////////////////////////*/


/*//////////////////////////////////////////////////////////////////////////////////////////////
Area optimizations:

* Share the tx fifo's read pointer with the rx fifo's write pointer. Similarly,
share the rx fifo's read pointer with the tx fifo's write pointer.

* Share the tx and rx shift register.

* Share add 1 where possible.

/////////////////////////////////////////////////////////////////////////////////////////////*/

// Note: Check how much delay is between cs going high again and going low again after a transmission

// Make sure all outputs are driven by a register!!!

`include "spi_types.sv"
`include "shift_rx_reg.sv"
`include "shift_tx_reg.sv"
`include "fifo.sv"

`default_nettype none
module spi_controller_fsm
    import spi_types::*;
#(
    parameter DATA_WIDTH = 32
) (
    input  wire                 clk_i,
    input  wire                 rst_i,
    input  t_spi_csr_data       csr_data_i,
    output t_spi_csr_data       csr_data_o,
    input  wire                 rx_fifo_pop_i,  // assert when transmitting
    input  wire                 tx_fifo_push_i, // assert when reading to advance FIFO
    output reg                  sclk_o,
    output wire                 cs_o,
    output reg                  mosi_o,
    input  wire                 miso_i
);
    //===================================
    // SIGNAL DECLARATIONS & ASSIGNMENTS
    //===================================

    /*///////
    constants
    ///////*/

    localparam MAX_FRAME_SIZE       = 16;

    localparam [1:0] STATE_IDLE     = 0;
    localparam [1:0] STATE_CPOL     = 1;
    localparam [1:0] STATE_CPOL_INV = 2;
    
    /*///////////////////////////////////////////
    shift register status loading control signals
    ///////////////////////////////////////////*/
    
    // shift register signals
    wire shift_reg_busy;
    wire shift_empty;
    wire shift_reg_tx_full;
 
    wire shift_reg_rx_full;
    reg  rx_buffer_r; // buffer for MISO pin
    
    // rx_fifo signals
    wire rx_fifo_full;
    wire rx_fifo_empty;
    wire [MAX_FRAME_SIZE-1:0] rx_fifo_data_in;
    wire [MAX_FRAME_SIZE-1:0] rx_fifo_data_out;
    
    // tx_fifo signals
    wire tx_fifo_full;
    wire tx_fifo_empty;
    wire [MAX_FRAME_SIZE-1:0] tx_fifo_data_in;
    wire [MAX_FRAME_SIZE-1:0] tx_fifo_data_out;

    logic eot;
    
    /*//////////////////////////////////////////////////////
    tx fifo unloading/shift register loading control signal
    //////////////////////////////////////////////////////*/
    
    // assert load_shift_reg when there are unsent frames
    // in the fifo and the shift reg tx is empty
    wire unsent_frames = !tx_fifo_empty;
    wire load_shift_reg_en  = csr_data_i.ctrl.enable;
    wire load_shift_reg = unsent_frames && shift_empty && load_shift_reg_en;

    /*//////////////////////////////////////////////////////
    rx fifo loading/shift register unloading control signal
    //////////////////////////////////////////////////////*/

    // assert read_shift_reg when the shift register's
    // recieve is full and the rx fifo is not full 
    wire read_shift_reg = shift_reg_rx_full && !rx_fifo_full;

    /*//////////////////////////////////
    signals for clock polarity and phase
    //////////////////////////////////*/  

    reg sclk_old;
    
    // signals for tracking sclk_o leading and trailing edges
    wire  sclk_posedge = !sclk_old && sclk_o; // positive edge
    wire  sclk_negedge = sclk_old && !sclk_o; // negative edge
    logic sample_data_edge;
    logic shift_data_edge;
    
    /*///////////////////////
    misc. signal declarations
    ///////////////////////*/

    // transmitting is asserted when data is written to the fifo.
    // the SPI controller continues transmitting unitil the fifo is empty
    wire transmitting = !cs_o;
    
    // clock gating signal
    wire clk_en = csr_data_i.gclk.en;

    wire busy  = (shift_reg_busy || !tx_fifo_empty) && load_shift_reg_en;

    /*///////////////////////////
    signals for spi state machine
    ///////////////////////////*/
    reg   [1:0] state_r;
    logic [1:0] next_state;

    wire cpol = csr_data_i.ctrl.mode[1];
    wire cpha = csr_data_i.ctrl.mode[0];

    /*/////////////////////
    signals for chip select
    /////////////////////*/
    wire cs_manual_sel  = csr_data_i.ctrl.cs_manual;
    wire cs_manual      = !csr_data_i.ctrl.cs_out;
    reg  cs_auto;

    reg  transmitting_old;
    wire transmit_start_pulse;
    wire shift_read_pulse;
    wire shift_write_pulse;

    //==============================
    // ASSIGNMENT FOR OUTPUT TO CSR
    //==============================

    always @(*) begin
        // tie off unused outputs
        csr_data_o.ctrl             = '0;
        csr_data_o.status           = '0;
        csr_data_o.data             = '0;
        csr_data_o.prescale         = '0;
        csr_data_o.im               = '0;
        csr_data_o.ris              = '0;
        csr_data_o.mis              = '0;
        csr_data_o.ic               = '0;
        csr_data_o.gclk             = '0;

        // status register outputs
        csr_data_o.status.rx_full   = rx_fifo_full;
        csr_data_o.status.rx_empty  = rx_fifo_empty;
        csr_data_o.status.tx_full   = tx_fifo_full;
        csr_data_o.status.tx_empty  = tx_fifo_empty;
        csr_data_o.status.busy      = busy;
        
        // data register output
        csr_data_o.data.data        = rx_fifo_data_out;
        
        // raw interrupt status register outputs
        csr_data_o.ris.rxne         = !rx_fifo_empty;
        csr_data_o.ris.txe          = tx_fifo_empty;
        csr_data_o.ris.txf          = tx_fifo_full;
        csr_data_o.ris.eot          = eot;
    end
    
    //==========================
    // FIFO AND SHIFT REGISTERS
    //==========================

    fifo #(
        .DATA_WIDTH(MAX_FRAME_SIZE)
    ) rx_fifo (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .en_i(clk_en),
        .pop_pulse_i(rx_fifo_pop_i),
        .push_pulse_i(read_shift_reg),
        .data_i(rx_fifo_data_in),
        .data_o(rx_fifo_data_out),
        .full_o(rx_fifo_full),
        .empty_o(rx_fifo_empty)
    );
 
    assign tx_fifo_data_in = csr_data_i.data.data;

    fifo #(
        .DATA_WIDTH(MAX_FRAME_SIZE)
    ) tx_fifo (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .en_i(clk_en),
        .pop_pulse_i(load_shift_reg),
        .push_pulse_i(tx_fifo_push_i),
        .data_i(tx_fifo_data_in),
        .data_o(tx_fifo_data_out),
        .full_o(tx_fifo_full),
        .empty_o(tx_fifo_empty)
    );

    
    wire shift_reg_rx_busy;
    wire shift_reg_tx_busy;
    wire shift_reg_rx_empty;
    wire shift_reg_tx_empty;

    assign shift_empty = shift_reg_tx_empty && shift_reg_rx_empty;
    assign shift_reg_busy = shift_reg_rx_busy || shift_reg_tx_busy;

    // recieve data register
    shift_rx_reg #(
        .DATA_WIDTH(16) // Note: this should not be changed from 16-bits
    ) rx_reg (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .en_i(clk_en),
        .frame_size_sel_i(csr_data_i.ctrl.frame_size),
        .order_i(csr_data_i.ctrl.order),
        .start_i(load_shift_reg),
        .read_i(read_shift_reg),
        .shift_in_i(shift_read_pulse),
        .data_o(rx_fifo_data_in),
        .busy_o(shift_reg_rx_busy),
        .full_o(shift_reg_rx_full),
        .empty_o(shift_reg_rx_empty),
        .rx_i(miso_i)
    );

    shift_tx_reg #(
        .DATA_WIDTH(16) // Note: this should not be changed from 16-bits
    ) tx_reg (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .en_i(clk_en),                          // enable for clock gating
        .frame_size_sel_i(csr_data_i.ctrl.frame_size),   // 1 --> 16-bit; 0 --> 8-bit (default to 8-bit)
        .order_i(csr_data_i.ctrl.order),        // assert to start transmitting least significat bit first
        .load_i(load_shift_reg),
        .increment_ptr_i(shift_read_pulse), 
        .shift_out_i(shift_write_pulse),         // when shift_i is asserted, one bit is shifted out
        .data_i(tx_fifo_data_out),              // 16-bit data input
        .done_i(eot),
        .busy_o(shift_reg_tx_busy),             // indicates that bits are currently being shifted in/out
        .full_o(shift_reg_tx_full),
        .empty_o(shift_reg_tx_empty),
        .tx_o(mosi_o)
    );

    // buffer for miso data input
    always @(posedge clk_i) begin
        if (rst_i) begin
            rx_buffer_r <= '0;
        end
        else if (clk_en) begin
            rx_buffer_r <= miso_i;
        end
    end

    //==============
    // SCLK COUNTER
    //==============

    reg  [15:0] sclk_counter;
    wire [15:0] prescale =  (csr_data_i.prescale.prescale + 1) << 1; // prescale always 2*(prescale + 1)

    wire spi_tick = transmitting && (sclk_counter == prescale);

    always @(posedge clk_i) begin
        if (rst_i) begin
            sclk_counter <= '0;
        end
        else if (clk_en) begin
            if (transmitting) begin
                    sclk_counter <= (spi_tick) ? 0 : sclk_counter + 1;
            end
            else begin
                sclk_counter <= '0;
            end
        end
    end

    //=================
    // SPI MODE SELECT
    //=================

    // logic for capturing the leading and
    // trailing edges of the clock
    always @(*) begin
        case (csr_data_i.ctrl.mode)
            2'd1, 2'd2: begin
                // For mode 1 or 2:
                //  * shift on rising
                //  * sample on falling
                shift_data_edge  = sclk_posedge;
                sample_data_edge = sclk_negedge;
            end
            default: begin // 2'd0, 2'd3:
                // For mode 0 or 3:
                //  * shift on falling
                //  * sample on rising
                shift_data_edge  = sclk_negedge;
                sample_data_edge = sclk_posedge;
            end
        endcase
    end
 
    //================
    // EDGE DETECTION
    //================

    always @(posedge clk_i) begin
        if (rst_i) begin
            sclk_old <= '0;
        end
        else if (clk_en) begin
            sclk_old <= sclk_o;
        end
    end

    always @(posedge clk_i) begin 
        if (rst_i) begin 
            transmitting_old <= '0;
        end
        else if (clk_en) begin
            transmitting_old <= transmitting;
        end
    end

    //===============================
    // STATE MACHINE FOR CS AND SCLK
    //===============================

    // task for assigning next state
    task set_next_state(input [1:0] next_state_i);
            case(next_state_i)
                STATE_CPOL: begin
                    state_r     <= STATE_CPOL;
                    sclk_o      <= cpol;
                    cs_auto     <= '0;
                end
                STATE_CPOL_INV: begin
                    state_r     <= STATE_CPOL_INV;
                    sclk_o      <= ~cpol;
                    cs_auto     <= '0;
                end
                default: begin // STATE_IDLE
                    state_r     <= STATE_IDLE;
                    sclk_o      <= cpol;
                    // when shift register unloading is disabled, then don't allow cs to go low
                    // otherwise cs should go low whenever the shift register is not empty
                    cs_auto     <= (load_shift_reg_en) ? tx_fifo_empty : '1;
                end
            endcase
    endtask

    // chip select assignment
    assign cs_o = (cs_manual_sel) ? cs_manual : cs_auto;

    // assigned output to dff to prevent glitching 
    always @(posedge clk_i) begin
        if (rst_i) begin
            state_r     <= STATE_IDLE;
            sclk_o      <= '0;
            cs_auto     <= '1;
            eot         <= '0;
        end
        else if (clk_en) begin
            case(state_r)
                STATE_IDLE: begin
                    
                    eot <= '0; // reset eot

                    if (load_shift_reg) begin
                        set_next_state(STATE_CPOL);
                    end
                    else begin
                        set_next_state(STATE_IDLE);
                    end
                end
                STATE_CPOL: begin
                    if (spi_tick) begin
                        if (!shift_reg_busy) begin
                            set_next_state(STATE_IDLE);
                            eot <= '1; // single pulse after transaction complete
                        end 
                        else begin
                            set_next_state(STATE_CPOL_INV);
                        end 
                    end
                end
                STATE_CPOL_INV: begin
                    if (spi_tick) begin
                        set_next_state(STATE_CPOL);
                    end
                end
                default: begin // STATE_IDLE
                    set_next_state(STATE_IDLE);
                end
            endcase
        end
    end

    assign transmit_start_pulse = transmitting && !transmitting_old;
    assign shift_read_pulse     = sample_data_edge;
    assign shift_write_pulse    = (!cpha && transmit_start_pulse) || shift_data_edge;

endmodule
`default_nettype wire
// main spi controller state machine

`include "spi_types.sv"

module spi_master_sm
    import spi_types::*;
(
    parameter DATA_WIDTH = 32
) (
    input  wire                         clk_i,
    input  wire                         rst_i,      // active high reset
    input  wire                         en_i,
    input  wire [DATA_WIDTH-1:0]        tx_data_i,
    input  wire                         write_i,    // assert when transmitting
    output wire [DATA_WIDTH-1:0]        rx_data_o,  // received data output
    input  wire                         read_i,     // assert when reading to advance FIFO
    input  spi_types::t_spi_csr_data    csr_data_i,
    output spi_types::t_spi_csr_data    csr_data_o,
    output reg                          sclk_o,
    output logic                          cs_o,
    output reg                          mosi_o,
    input  wire                         miso_i
);
    //====================
    // SIGNAL ASSIGNMENTS
    //====================
    localparam MAX_FRAME_SIZE = 16;
    localparam NUM_FIFOS = 4; // must be a power fo two to work correctly

 

    //====================
    // SIGNAL ASSIGNMENTS
    //====================
    
    /*////////////////////////////////////
    shift register loading control signals
    ////////////////////////////////////*/
    
    // shift register signals
    wire shift_reg_busy;
    wire shift_reg_tx_empty;
    wire shift_reg_tx_full;
    wire shift_reg_rx_empty;
    wire shift_reg_rx_full;
    reg rx_buffer_r; // buffer for MISO pin
    


    // rx_fifo signals
    wire rx_fifo_empty;
    wire rx_fifo_full;
    wire [MAX_FRAME_SIZE-1:0] rx_fifo_data_in;
    wire [MAX_FRAME_SIZE-1:0] rx_fifo_data_out;
    
    // tx_fifo signals
    wire tx_fifo_empty;
    wire tx_fifo_full;
    wire [MAX_FRAME_SIZE-1:0] tx_fifo_data_in;
    wire [MAX_FRAME_SIZE-1:0] tx_fifo_data_out;
    
    /*//////////////////////////////////////////////////////
    tx fifo unloading/shift register loading control signal
    //////////////////////////////////////////////////////*/
    
    // assert load_shift_reg when there are unsent frames
    // in the fifo and the shift reg tx is empty
    wire unsent_frames = !rx_fifo_empty;
    wire load_shift_reg = unsent_frames && !shift_reg_tx_empty;

    /*//////////////////////////////////////////////////////
    rx fifo loading/shift register unloading control signal
    //////////////////////////////////////////////////////*/

    // assert read_shift_reg when the shift register's
    // recieve is full and the rx fifo is not full 
    wire read_shift_reg = shift_reg_tx_full && !rx_fifo_full;

    /*//////////////////////////////////
    signals for clock polarity and phase
    //////////////////////////////////*/    
    reg sclk_old;
    
    // signals for tracking sclk_o leading and trailing edges
    wire sclk_posedge = !sclk_old && sclk_o; // positive edge
    wire sclk_negedge = sclk_old && !sclk_o; // negative edge
    wire sample_data_edge;
    wire shift_data_edge;
    
    /*////////////////////////////////
    spi signals and signal assignments
    ////////////////////////////////*/
    wire transmitting           = !cs_o;
    logic transmission_finished ;
    

      /*////////////////////////////////////
    STATE MACHINE FOR CS AND SCLK SIGNAL
    ////////////////////////////////////*/
    logic [1:0] current_state = 2'b00;
    logic [1:0] next_state = 2'b00;
    localparam [1:0] STATE_IDLE     = 0;
    localparam [1:0] STATE_START    = 1;
    localparam [1:0] STATE_TOGGLE = 2;
    wire cpol = csr_data_i.ctrl.mode[1];
    wire cpha = csr_data_i.ctrl.mode[0];
    wire transmitting_old = 1'b0;
    wire transmitting_pulse = 1'b0;
    wire shift_read_pulse = 1'b0;
    wire shift_write_pulse = 1'b0;
    
    //==========================
    // FIFO AND SHIFT REGISTERS
    //==========================

    fifo #(
        .DATA_WIDTH(MAX_FRAME_SIZE),
        .FIFO_DEPTH(NUM_FIFOS)
    ) rx_fifo (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .en_i(en_i),
        .read_i(read_i),
        .write_i(read_shift_reg),
        .data_i(rx_fifo_data_in),
        .data_o(rx_fifo_data_out),
        .full_o(rx_fifo_full),
        .empty_o(rx_fifo_empty)
    );

    assign rx_data_o[MAX_FRAME_SIZE-1:0] = rx_fifo_data_out;
    assign rx_data_o[DATA_WIDTH:MAX_FRAME_SIZE] = '0;

    assign tx_fifo_data_in = tx_data_i[MAX_FRAME_SIZE-1:0];

    fifo #(
        .DATA_WIDTH(MAX_FRAME_SIZE),
        .FIFO_DEPTH(NUM_FIFOS)
    ) tx_fifo (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .en_i(en_i),
        .read_i(load_shift_reg),
        .write_i(write_i),
        .data_i(tx_fifo_data_in),
        .data_o(tx_fifo_data_out),
        .full_o(tx_fifo_full),
        .empty_o(tx_fifo_empty)
    );

    // recieve data register
    shift_reg #(
        .DATA_WIDTH(MAX_FRAME_SIZE)
    ) shift_reg (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .en_i(en_i),
        .data_i(tx_fifo_data_out),
        .load_i(load_shift_reg),
        .read_i(read_shift_reg),
        .frame_size_sel_i(csr_data_i.ctrl.frame_size),
        .order_i(csr_data_i.ctrl.order),
        .shift_out_i(shift_read_pulse),
        .shift_in_i(shift_write_pulse),
        .busy_o(shift_reg_busy),
        .tx_full_o(shift_reg_tx_full),
        .tx_empty_o(shift_reg_tx_empty),
        .rx_full_o(shift_reg_rx_full),
        .rx_empty_o(shift_reg_rx_empty),
        .data_o(rx_fifo_data_in),
        .rx_i(rx_buffer_r),
        .tx_o(mosi_o)
    );

    // buffer for miso data
    always @(posedge clk_i) begin
        if (rst_i) begin
            rx_buffer_r <= '0;
        end
        else if (en_i) begin
            rx_buffer_r <= miso_i;
        end
    end

    //==============
    // sclk_o COUNTER
    //==============

    reg [15:0] sclk_counter;

    wire spi_tick = transmitting && (sclk_counter == csr_data_i.prescale.prescale);
    wire restart_sclk_counter = spi_tick;

    always @(posedge clk_i) begin
        if (rst_i) begin
            sclk_counter <= '0;
        end
        else if (en_i) begin
            if (transmitting) begin
                    sclk_counter <= (restart_sclk_counter) ? 0 : sclk_counter + 1;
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
        case (reg_data_i.ctrl.mode)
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

 


    // transmitting is asserted when a data byte is written to the fifo.
    // the SPI controller continues transmitting unitil the fifo is empty
 
     //====================
    // EDGE DETECTION
    //====================
    always @(posedge clk_i) begin
        if (rst_i) begin
            sclk_o      <= '0;
            sclk_old    <= '0;
        end
        else begin
            if (spi_tick) begin
                sclk_o      <= '0;
                sclk_old    <= sclk_o;
            end
        end
    end

    //====================
    // STATE MACHINE FOR CS AND SCLK
    //====================

    always @(*)
    begin  
        next_state = current_state;
        
        case(current_state)
            STATE_IDLE: 
                begin
                    if (!shift_reg_tx_empty) next_state = STATE_START;
                    sclk_o = cpol;
                    cs_o = 1'b1;
                    restart_sclk_counter = 1'b1;
                    transmission_finished = 1'b1;
                end
            STATE_START:
                begin
                    if (spi_tick) begin
                        if (shift_reg_rx_full) next_state = STATE_IDLE;
                        else next_state = STATE_TOGGLE;
                    end
                    sclk_o = cpol;
                    cs_o = 1'b0;
                    restart_sclk_counter = 1'b0;
                    transmission_finished = 1'b0;
                end
            STATE_TOGGLE :
                begin
                    if (spi_tick) next_state = STATE_START;
                    sclk_o = cpol;
                    cs_o = 1'b0;
                    restart_sclk_counter = 1'b0;
                    transmission_finished = 1'b0;
                end
        endcase
    end

    always_ff @(posedge clk_i) begin
    if (rst_i)
        current_state <= STATE_IDLE;
    else if (en_i)
        current_state <= next_state;
    end

    always@(posedge clk_i) begin 
        if (rst_i) begin 
            transmitting_old <= transmitting;
        end
        else if (en_i) begin
            transmitting_old <= transmitting;
        end
    end
    assign transmitting_pulse = transmitting && !transmitting_old;

    assign shift_read_pulse = sample_data_edge ;
    
    assign shift_write_pulse = !cpha && transmitting_pulse ;


endmodule
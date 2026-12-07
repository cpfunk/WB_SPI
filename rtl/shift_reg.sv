// Note: This module reads bits in to its input as it shifts them out of its output
// thus it acts as both a rx and tx shift register

// the problem here is that the read pointer and the write pointer were previously advancing on the same bit,
// so the read always writes to the bit that is currently being outputted, which will cause the output to change
// and may corrupt the input data.

// FIX THE SHIFT REGISTER!!!

// change state assign logic to a clocked rather than combinatorical block
// also: the wrong bit will be outputted -> need to think about adding a 1-clock-cycle delay to make sure the currect bit is outputted!

`default_nettype none
module shift_reg
#(
    parameter DATA_WIDTH = 16 // Note: this should not be changed from 16-bits
) (
    input  wire                     clk_i,
    input  wire                     rst_i,
    input  wire                     en_i,               // enable for clock gating
    input  wire                     frame_size_sel_i,   // 1 --> 16-bit; 0 --> 8-bit (default to 8-bit)
    input  wire                     order_i,            // assert to start transmitting least significat bit first
    input  wire                     load_i,        
    input  wire                     read_i,             // you need to assert the read signal when reading, otherwise the empty_o signal will not deassert
    input  wire                     shift_out_i,        // when shift_i is asserted, one bit is shifted out
    input  wire                     shift_in_i,         // when shift_i is asserted, one bit is shifted in
    input  wire [DATA_WIDTH-1:0]    data_i,             // 16-bit data input
    output wire [DATA_WIDTH-1:0]    data_o,             // 16-bit data output
    output logic                    busy_o,             // indicates that bits are currently being shifted in/out
    output logic                    tx_full_o,
    output logic                    rx_full_o,
    output logic                    empty_o,
    
    // rx and tx pins -> note: the rx pin is unbuffered -> should be buffered to provide reliable transmission
    input wire                      rx_i,
    output reg                      tx_o
);
    localparam MAX_FRAME_SIZE = 16;
    
    // shift register states
    localparam [3:0] STATE_IDLE    = 4'd0;
    localparam [3:0] STATE_TX_FULL  = 4'd1;
    localparam [3:0] STATE_SHIFTING = 4'd2;
    localparam [3:0] STATE_RX_FULL  = 4'd3;

    wire [$clog2(MAX_FRAME_SIZE)-1:0] frame_size;
    wire                        last_shift_pulse;
    
    // lsb and msb shift out ordering
    localparam SHIFT_MSB_FIRST = 1'b0;
    localparam SHIFT_LSB_FIRST = 1'b1;

    reg  [MAX_FRAME_SIZE-1:0]         shift_r; // 16-bit shift register
    // only one pointer is needed since when reading into the shift register
    // the read value always overwrites the previously written value.
    reg  [$clog2(MAX_FRAME_SIZE)-1:0] shift_ptr;

    // reg to store current state
    reg   [3:0] state;

    // this mux is used to select between 16-bit and 8-bit dataframes
    logic [$clog2(MAX_FRAME_SIZE)-1:0] shift_ptr_end;
    
    // start at 0 only when shifting least significant bits out first
    logic [$clog2(MAX_FRAME_SIZE)-1:0] shift_ptr_start_val;

    // Shift register loading
    always @(posedge clk_i) begin
        if (rst_i) begin
            shift_r     <= 0;
        end
        else if (en_i) begin
            if (load_i && empty_o) begin // only allow writes to shift reg after all data has been evacuated 
                // 
                shift_r <= (frame_size_sel_i) ? data_i[MAX_FRAME_SIZE-1:0] : {8'd0, data_i[(MAX_FRAME_SIZE/2)-1:0]};
            end
            else begin // input bits to RX shift reg
                case (state)
                    // only allow data to be written to shift reg during shifting
                    STATE_TX_FULL, STATE_SHIFTING: begin
                        if (shift_in_i) begin
                            shift_r[shift_ptr]    <= rx_i;
                        end
                    end
                endcase
            end
        end
    end

    // shift register unloading (16-bit output)
    assign data_o = (frame_size_sel_i) ? shift_r : {8'b0, shift_r[(MAX_FRAME_SIZE/2)-1:0]};

    assign last_shift_pulse = (shift_ptr == shift_ptr_end) && shift_in_i;

    //==================================
    // STATE MACHINE FOR SHIFT REGISTER
    //==================================

    // task for assigning next state
    task set_next_state(input [1:0] state_i);
            case(state_i)
                STATE_TX_FULL: begin
                    state       <= STATE_TX_FULL;
                    tx_full_o   <= 1;
                    empty_o     <= 0;
                    rx_full_o   <= 0;
                    busy_o      <= 0;
                end
                STATE_SHIFTING: begin
                    state       <= STATE_SHIFTING;
                    tx_full_o   <= 0;
                    empty_o     <= 0;
                    rx_full_o   <= 0;
                    busy_o      <= 1;
                end
                STATE_RX_FULL: begin
                    state       <= STATE_RX_FULL;
                    tx_full_o   <= 0;
                    empty_o     <= 0;
                    rx_full_o   <= 1;
                    busy_o      <= 0;
                end
                default: begin // STATE_IDLE
                    state       <= STATE_IDLE;
                    tx_full_o   <= 0;
                    empty_o     <= 1;
                    rx_full_o   <= 0;
                    busy_o      <= 0;
                end
            endcase
    endtask

    // next state combinatorical logic
    always @(posedge clk_i) begin
        if (rst_i) begin
            // set next state as STATE_IDLE on reset
            state       <= STATE_IDLE;
            tx_full_o   <= 0;
            empty_o     <= 1;
            rx_full_o   <= 0;
            busy_o      <= 0;
        end
        else if (en_i) begin
            case (state)
                STATE_TX_FULL: begin
                    if (shift_out_i) begin
                        set_next_state(STATE_SHIFTING);
                    end
                end
                STATE_SHIFTING: begin
                    if (last_shift_pulse) begin
                        set_next_state(STATE_RX_FULL);
                    end
                end
                STATE_RX_FULL: begin
                    if (read_i) begin
                        set_next_state(STATE_IDLE);
                    end
                end
                default: begin // STATE_IDLE
                    if (load_i) begin
                        set_next_state(STATE_TX_FULL);
                    end
                end
            endcase
        end
    end
    
    //=====================
    // SHIFT POINTER LOGIC
    //=====================

    assign frame_size = (frame_size_sel_i) ? 4'd15 : 4'd7;

    // mux for choosing between lsb and msb ordering
    always @(*) begin
        case(order_i)
            SHIFT_MSB_FIRST: begin
                shift_ptr_start_val = frame_size;
                shift_ptr_end       = 4'd0;
            end
            default: begin // SHIFT_LSB_FIRST
                shift_ptr_start_val = 0;
                shift_ptr_end       = frame_size;
            end
        endcase
    end

    always @(posedge clk_i) begin
        if (rst_i) begin
            shift_ptr <= 4'd7;
        end
        else if (en_i) begin
            case (state)
                STATE_TX_FULL, STATE_SHIFTING: begin
                    if (shift_out_i) begin
                        shift_ptr <= (order_i) ? shift_ptr + 1 : shift_ptr - 1;
                    end                    
                end
                default: begin
                    shift_ptr <= shift_ptr_start_val;
                end
            endcase
        end
    end

    // Assign output bits from TX shift reg
    always @(posedge clk_i) begin
        if (rst_i) begin
            tx_o <= 0;
        end
        else if (en_i) begin
            // clock the output to ensure that writing to the shift register
            // doesn't change the outputted value
            case (state)
                STATE_TX_FULL: begin
                    if (shift_out_i) begin
                        tx_o <= shift_r[shift_ptr];
                    end
                end
            endcase
        end
    end

endmodule
`default_nettype wire
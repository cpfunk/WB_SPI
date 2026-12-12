`default_nettype none
module shift_rx_reg
#(
    parameter DATA_WIDTH = 16 // Note: this should not be changed from 16-bits
) (
    input  wire                     clk_i,
    input  wire                     rst_i,
    input  wire                     en_i,               // enable for clock gating
    input  wire                     frame_size_sel_i,   // 1 --> 16-bit; 0 --> 8-bit (default to 8-bit)
    input  wire                     order_i,            // assert to start transmitting least significat bit first
    input  wire                     start_i,
    input  wire                     read_i,             // the read signal needs to be asserted, otherwise the empty_o signal will not deassert
    input  wire                     shift_in_i,         // when shift_i is asserted, one bit is shifted in
    output wire [DATA_WIDTH-1:0]    data_o,             // 16-bit data output
    output reg                      busy_o,             // indicates that bits are currently being shifted in/out
    output reg                      full_o,
    output reg                      empty_o,
    
    // rx and tx pins -> note: the rx pin is unbuffered -> should be buffered to provide reliable transmission
    input wire                      rx_i
);
    localparam MAX_FRAME_SIZE = 16;
    
    // shift register states
    localparam [1:0] STATE_IDLE     = 4'd0;
    localparam [1:0] STATE_SHIFTING = 4'd1;
    localparam [1:0] STATE_RX_FULL  = 4'd2;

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
    reg   [1:0] state;

    // this mux is used to select between 16-bit and 8-bit dataframes
    logic [$clog2(MAX_FRAME_SIZE)-1:0] shift_ptr_end;

    wire shift_end = (shift_ptr == shift_ptr_end);
    
    // start at 0 only when shifting least significant bits out first
    logic [$clog2(MAX_FRAME_SIZE)-1:0] shift_ptr_start_val;

    // Shift register loading
    always @(posedge clk_i) begin
        if (rst_i) begin
            shift_r     <= 0;
        end
        else if (en_i) begin
            // input bits to RX shift reg
            case (state)
                // only allow data to be written to shift reg during shifting
                STATE_SHIFTING: begin
                    if (shift_in_i) begin
                        shift_r[shift_ptr]    <= rx_i;
                    end
                end
            endcase
        end
    end

    // shift register unloading (16-bit output)
    assign data_o = (frame_size_sel_i) ? shift_r : {8'b0, shift_r[(MAX_FRAME_SIZE/2)-1:0]};

    assign last_shift_pulse = shift_end && shift_in_i;

    //==================================
    // STATE MACHINE FOR SHIFT REGISTER
    //==================================

    // task for assigning next state
    task set_next_state(input [1:0] state_i);
            case(state_i)
                STATE_SHIFTING: begin
                    state       <= STATE_SHIFTING;
                    empty_o     <= 0;
                    full_o      <= 0;
                    busy_o      <= 1;
                end
                STATE_RX_FULL: begin
                    state       <= STATE_RX_FULL;
                    empty_o     <= 0;
                    full_o      <= 1;
                    busy_o      <= 0;
                end
                default: begin // STATE_IDLE
                    state       <= STATE_IDLE;
                    empty_o     <= 1;
                    full_o      <= 0;
                    busy_o      <= 0;
                end
            endcase
    endtask

    // next state logic
    always @(posedge clk_i) begin
        if (rst_i) begin
            // set next state as STATE_IDLE on reset
            state       <= STATE_IDLE;
            empty_o     <= 1;
            full_o      <= 0;
            busy_o      <= 0;
        end
        else if (en_i) begin
            case (state)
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
                    if (start_i) begin
                        set_next_state(STATE_SHIFTING);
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
                STATE_SHIFTING: begin
                    if (shift_in_i && !shift_end) begin
                        shift_ptr <= (order_i) ? shift_ptr + 1 : shift_ptr - 1;
                    end                    
                end
                default: begin
                    shift_ptr <= shift_ptr_start_val;
                end
            endcase
        end
    end

endmodule
`default_nettype wire
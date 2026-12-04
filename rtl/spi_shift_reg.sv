// Note: This module reads bits in to its input as it shifts them out of its output
// thus it acts as both a rx and tx shift register

module spi_shift_reg
#(
    parameter DATA_WIDTH = 32
) (
    input  wire                     clk_i,
    input  wire                     rst_i,
    input  wire                     en_i,               // enable for clock gating
    input  wire [DATA_WIDTH-1:0]    data_i,             // 32-bit data input
    input  wire                     write_i,        
    input  wire                     read_i,             // you need to assert the read signal when reading, otherwise the rx_empty_o signal will not deassert
    input  wire                     shift_width_sel_i,  // 1 --> 16-bit; 0 --> 8-bit (default to 8-bit)
    input  wire                     lsb_i,              // assert to start transmitting least significat bit first
    input  wire                     shift_i,            // when shift_i is asserted, one bit is shifted out and one bit is shifted in
    output logic                    busy_o,             // indicates that bits are currently being shifted in/out
    output logic                    tx_full_o,
    output logic                    tx_empty_o,
    output logic                    rx_full_o,
    output logic                    rx_empty_o,
    output wire [DATA_WIDTH-1:0]    data_o,             // 32-bit data output
    
    // rx and tx pins -> note: the rx pin is unbuffered -> should be buffered to provide reliable transmission
    input wire                      rx_i,
    output wire                     tx_o
    );
    localparam SHIFT_REG_WIDTH = 16;
    
    // shift register states
    localparam [3:0] STATE_START    = 4'd0;
    localparam [3:0] STATE_TX_FULL  = 4'd1;
    localparam [3:0] STATE_SHIFTING = 4'd2;
    localparam [3:0] STATE_RX_FULL  = 4'd3;
    
    // lsb and msb shift out ordering
    localparam SHIFT_MSB_FIRST = 1'b0;
    localparam SHIFT_LSB_FIRST = 1'b1;

    reg   [SHIFT_REG_WIDTH-1:0]         shift_r; // 16-bit shift register
    reg   [$clog2(SHIFT_REG_WIDTH)-1:0] shift_ptr_r; // write pointer

    wire [$clog2(SHIFT_REG_WIDTH)-1:0] frame_width = (shift_width_sel_i) ? 4'd15 : 4'd7;


    // reg to store current state
    reg [3:0]   state_r;
    // next state signal
    logic [3:0] next_state;

    // this mux is used to select between 16-bit and 8-bit dataframes
    logic [$clog2(SHIFT_REG_WIDTH)-1:0] write_ptr_end;
    
    // start at 0 only when shifting least significant bits out first
    logic [$clog2(SHIFT_REG_WIDTH)-1:0] shift_ptr_start_val;

    // logic for choosing between lsb and msb ordering
    always @(*) begin
        case(lsb_i)
            SHIFT_MSB_FIRST: begin
                shift_ptr_start_val   = frame_width;
                write_ptr_end       = 4'd0;
            end
            default: begin // SHIFT_LSB_FIRST
                shift_ptr_start_val   = 0;
                write_ptr_end       = frame_width;
            end
        endcase
    end

    // Shift register loading
    always @(posedge clk_i) begin
        if (rst_i) begin
            shift_r     <= 0;
        end
        else if (en_i) begin
            if (write_i && tx_empty_o && rx_empty_o) begin // only allow writes to shift reg after all data has been evacuated 
                // 
                shift_r <= (shift_width_sel_i) ? data_i[SHIFT_REG_WIDTH-1:0] : {8'd0, data_i[(SHIFT_REG_WIDTH/2)-1:0]};
            end
            else begin // input bits to RX shift reg
                case (state_r)
                    // only allow data to be written to shift reg during shifting
                    STATE_TX_FULL, STATE_SHIFTING: begin
                        if (shift_i) begin
                            shift_r[shift_ptr_r]    <= rx_i;
                        end
                    end
                endcase
            end
        end
    end

    // shift register unloading (32-bit output)
    assign data_o = (shift_width_sel_i) ? {16'b0, shift_r} : {24'b0, shift_r[(SHIFT_REG_WIDTH/2)-1:0]};

    wire last_shift_pulse = (shift_ptr_r == write_ptr_end) && shift_i;

    // next state combinatorical logic
    always @(*) begin
        next_state = state_r; // set default next state

        case (state_r)
            STATE_TX_FULL: begin
                tx_full_o   = 1;
                tx_empty_o  = 0;
                rx_full_o   = 0;
                rx_empty_o  = 0;
                busy_o      = 0;

                if (shift_i) begin
                    next_state = STATE_SHIFTING;
                end
            end
            STATE_SHIFTING: begin
                tx_full_o   = 0;
                tx_empty_o  = 0;
                rx_full_o   = 0;
                rx_empty_o  = 0;
                busy_o      = 1;

                if (last_shift_pulse) begin
                    next_state = STATE_RX_FULL;
                end
            end
            STATE_RX_FULL: begin
                tx_full_o   = 0;
                tx_empty_o  = 0;
                rx_full_o   = 1;
                rx_empty_o  = 0;
                busy_o      = 0;

                if (read_i) begin
                    next_state = STATE_START;
                end
            end
            default: begin // STATE_START
                tx_full_o   = 0;
                tx_empty_o  = 1;
                rx_full_o   = 0;
                rx_empty_o  = 1;
                busy_o      = 0;

                if (write_i) begin
                    next_state = STATE_TX_FULL;
                end
            end
        endcase
    end

    // state register assignment
    always @(posedge clk_i) begin
        if (rst_i) begin
            state_r <= STATE_START;
        end
        else if (en_i) begin
            state_r <= next_state;
        end
    end

    // shift pointer logic
    always @(posedge clk_i) begin
        if (rst_i) begin
            shift_ptr_r <= 4'd8;
        end
        else if (en_i) begin
            case (state_r)
                STATE_TX_FULL, STATE_SHIFTING: begin
                    if (shift_i) begin
                        shift_ptr_r <= (lsb_i) ? shift_ptr_r + 1 : shift_ptr_r - 1;
                    end                    
                end
                default: begin
                    shift_ptr_r <= shift_ptr_start_val;
                end 
            endcase        
        end
    end

    // Assign output bits from TX shift reg
    assign tx_o = shift_r[shift_ptr_r];

endmodule
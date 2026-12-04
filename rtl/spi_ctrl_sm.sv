`include "spi_types.sv"

module spi_master_sm
    import spi_types::*;
(
    input  clk,
    input  rst, // active high reset
    input  en,
    input  spi_types::t_spi_signals signals,
    output spi_types::t_spi_regfile reg_data
);

localparam [1:0] STATE_IDLE     = 0;
localparam [1:0] STATE_START    = 1;
localparam [1:0] STATE_TRANSMIT = 2;

reg  [1:0] state;
wire [1:0] next_state;

// Next state cotroller
always @(*) begin
    case (state)
        STATE_START: begin
            next_state = STATE_TRANSMIT; // FIXME
        end
        STATE_TRANSMIT: begin
            next_state = STATE_IDLE; // FIXME
        end
        default: begin // STATE_IDLE
            next_state = STATE_TRANSMIT; // FIXME
        end
    endcase
end

always @(posedge clk) begin
    if (rst) begin
        state <= STATE_IDLE;
    end
    else if (en) begin
        state <= next_state;
    end
end

// SPI clock 

endmodule
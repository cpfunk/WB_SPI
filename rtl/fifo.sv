module fifo #(
    parameter DATA_WIDTH = 16
) (
    input  wire                  clk_i,
    input  wire                  rst_i,
    input  wire                  en_i,
    input  wire [DATA_WIDTH-1:0] data_i,
    input  wire                  pop_pulse_i,
    output wire [DATA_WIDTH-1:0] data_o,
    input  wire                  push_pulse_i,
    output wire                  full_o,
    output wire                  empty_o
);
    localparam int DEPTH = 4;
    logic [DATA_WIDTH-1:0] fifo_r [DEPTH-1:0];
    
    logic [$clog2(DEPTH)-1:0] read_ptr_r, write_ptr_r;
    
    logic [$clog2(DEPTH+1)-1:0] count_r;

    assign empty_o = (count_r == 0);
    assign full_o  = (count_r == DEPTH);
    assign data_o  = fifo_r[read_ptr_r];  // because write_ptr will advance after a new data is stored --> if we want to read that data we should use the read pointer

    wire push = push_pulse_i && !full_o;
    wire pop  = pop_pulse_i && !empty_o;

    always @(posedge clk_i) begin
        if (rst_i) begin
            read_ptr_r  <= '0;
            write_ptr_r <= '0;
            count_r     <= '0;
            for (int i = 0; i < DEPTH; i++) begin 
                fifo_r[i] <= '0;
            end 
        end else if (en_i) begin
            //new update
            if (push) begin //push is push_pulse_i  && !full_o
                fifo_r[write_ptr_r] <= data_i;
                write_ptr_r <= write_ptr_r + 1'b1;
                if (!pop) begin 
                    count_r <= count_r + 1'b1;
                end
            end
            if (pop) begin 
                read_ptr_r <= read_ptr_r + 1'b1;
                if (!push) begin 
                    count_r <= count_r - 1'b1;
                end 
            end
        end
    end
endmodule

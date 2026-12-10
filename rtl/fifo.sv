`define FIFO_DEPTH 4

module fifo
#(
    parameter DATA_WIDTH = 16
) (
    input  wire                     clk_i,
    input  wire                     rst_i,
    input  wire                     en_i, // enable for clock gating
    input  wire [DATA_WIDTH-1:0]    data_i,
    input  wire                     pop_pulse_i,
    output wire [DATA_WIDTH-1:0]    data_o,
    input  wire                     push_pulse_i,
    output wire                     full_o,
    output wire                     empty_o
);
    reg [DATA_WIDTH-1:0]             fifo_r [`FIFO_DEPTH-1:0];
    reg [$clog2(`FIFO_DEPTH)-1:0]    read_ptr_r; // register to hold value that should be outputted next
    reg [$clog2(`FIFO_DEPTH)-1:0]    write_ptr_r; // register to hold value that should be written next

    // realize: this will only work for powers of 2 since this assumes the
    // signal will wrap around to 0 if write_ptr_r is pointing to the last
    // entry in the circular fifo
    reg [$clog2(`FIFO_DEPTH)-1:0] write_ptr_r_d1;
    reg [$clog2(`FIFO_DEPTH)-1:0] read_ptr_r_d1;
    wire next_write_pointer = write_ptr_r_d1 + 1; // area optimization
    assign full_o  = (read_ptr_r_d1 == next_write_pointer);
    assign empty_o = (read_ptr_r_d1 == write_ptr_r_d1);

    // read pointer control
    always @(posedge clk_i) begin
        if (rst_i) begin
            read_ptr_r    <= '0;
            read_ptr_r_d1 <= '0;
        end
        else if (en_i) begin
            if (pop_pulse_i && !empty_o) begin
                read_ptr_r_d1   <= read_ptr_r_d1 + 1; 
                read_ptr_r      <= read_ptr_r_d1; 
            end
        end
    end

    // write pointer control
    always @(posedge clk_i) begin
        if (rst_i) begin
            write_ptr_r     <= '0;
            write_ptr_r_d1  <= '0;
        end
        else if (en_i && push_pulse_i && !full_o) begin
            write_ptr_r_d1  <= next_write_pointer;
            write_ptr_r     <= write_ptr_r_d1;
        end
    end

    // FIFO write
    integer i;
    always @(posedge clk_i) begin
        if (rst_i) begin
            for (i = 0; i < `FIFO_DEPTH; i = i + 1) begin
                fifo_r[i] <= 0;
            end
        end
        else if (en_i) begin
            if (push_pulse_i && !full_o) begin
                fifo_r[write_ptr_r] <= data_i;
            end
        end
    end

    // FIFO read
    assign data_o = fifo_r[write_ptr_r];

endmodule
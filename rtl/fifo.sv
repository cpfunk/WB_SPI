module spi_fifo
#(
    parameter DATA_WIDTH = 16,
    parameter FIFO_WIDTH = 4
) (
    input clk_i,
    input rst_i,
    input en_i, // enable for clock gating
    input data_i,
    input frame_width_i, // 1 = 16-bit; 0 = 8-bit
    input we_i, // write fifo enable
    input rd_i, // read fifo enable
    input shift_i, // when shift_i is asserted, one bit is shifted out and one bit is shifted in
    output rx_full_o,
    output tx_full_o,
    output tx_empty_o,
    output rx_empty_o
);
    reg [DATA_WIDTH-1:0]            rx_fifo_r [FIFO_WIDTH-1:0];
    reg [DATA_WIDTH-1:0]            tx_fifo_r  [FIFO_WIDTH-1:0];
    reg [$clog2(FIFO_WIDTH)-1:0]    tx_fifo_ptr_r;
    
    reg [DATA_WIDTH-1:0]            shift_r;
    reg [$clog2(DATA_WIDTH)-1:0]    shift_ptr_r;

    wire tx_fifo_write_not_empty = en_i && we_i && !rx_full_o;
    
    // FIFO write logic
    integer i;
    always @(posedge clk_i) begin
        if (rst_i) begin
            tx_fifo_r <= 0;
        end
        else if (tx_fifo_write_not_empty) begin
            tx_fifo_r[0] <= data_i;
            for (i = 1; i < $clog2(DATA_WIDTH); i = i + 1) begin // unrollable loop
                tx_fifo_r[i]   <= tx_fifo_r[i-1]; // send data to next fifo
            end
        end
    end

    // logic to keep track of whether FIFO is full

    // FIFO read logic
    always @(posedge clk_i) begin
        // keep shifting bits out as long as rd_en is high
        if (w_en_i && !empty_o) begin
            read_ptr_r <= read_ptr_r + 1;
        end
    end

endmodule
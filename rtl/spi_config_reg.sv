`include "spi_types.sv"

module spi_master_sm
    import spi_types::*;
(
    input clk_i,
    input rst_i,
    input en_i,
    input spi_types::t_spi_regfile i_reg_data,
    output spi_types::t_spi_regfile o_reg_data
);

reg [31:0] ctrl_r;
reg [31:0] status_r;
reg [31:0] data_r;
reg [31:0] prescale_r;
reg [31:0] im_r;
reg [31:0] ris_r;
reg [31:0] mis_r;
reg [31:0] ic_r;
reg [31:0] gclk_r;


always @(posedge clk_i) begin
    if (rst_i) begin
        ctrl_r      <= 0;
        status_r    <= 0;
        data_r      <= 0;
        prescale_r  <= 0;
        im_r        <= 0;
        ris_r       <= 0;
        mis_r       <= 0;
        ic_r        <= 0;
        gclk_r      <= 0;
    end
    else if (en_i) begin
        
    end
end

always @(posedge clk_i) begin
    
end


// SPI clock 

endmodule
`timescale 1ns/1ps

module tb_spi_master_sm;
    import spi_types::*;

    logic clk_i = 0;
    logic rst_i, en_i, write_i, read_i, miso_i;
 
    wire sclk_o, cs_o, mosi_o;
    t_spi_csr_regfile csr_data_i, csr_data_o;

    spi_master_sm dut (.*);
    always #5 clk_i = ~clk_i;

    initial begin
        rst_i = 1;
        en_i = 0;
        write_i = 0;
        read_i = 0;
        miso_i = 0;
        csr_data_i = '{default:'0};
        
	#10
	en_i = 1;
	rst_i = 0;
	write_i = 1;
	csr_data_i.data.data = 16'h002F;
    csr_data_i.prescale.prescale =  16'h002F;
	#10
	write_i = 0;
	read_i = 1;
	
    end
endmodule

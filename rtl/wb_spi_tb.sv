`timescale 1ns/1ps

module wb_spi_tb;
    localparam logic [31:0] CTRL = 'h00, DATA = 'h08,
                            PRESCALE = 'h0C, GCLK = 'h10, IM = 'h14,
                            IC = 'h20;

    logic wb_clk_i = 0, wb_rst_i = 1;
    logic wbs_cyc_i = 0, wbs_stb_i = 0, wbs_we_i = 0;
    logic [3:0] wbs_sel_i = 0;
    logic [31:0] wbs_adr_i = 0, wbs_dat_i = 0;
    wire [31:0] wbs_dat_o;
    wire wbs_ack_o, irq_o, sclk_o, cs_o, mosi_o;
    wire miso_i = mosi_o; // Loopback: each transmitted bit returns on MISO.
    logic eot = 0;

    wb_spi dut (.*);
    always #12.5 wb_clk_i = ~wb_clk_i;

    // Drive one write before a rising edge, then release it at the next falling edge.
    // Expect ACK on the rising edge. These examples use writable registers and
    // issue only one DATA write per reset, with space available in the TX FIFO.
    task automatic wb_write(input logic [31:0] addr, value, input logic [3:0] lanes);
        @(negedge wb_clk_i);
        wbs_cyc_i = 1;
        wbs_stb_i = 1;
        wbs_we_i  = 1;
        wbs_adr_i = addr;
        wbs_dat_i = value;
        wbs_sel_i = lanes;
        @(negedge wb_clk_i);
        wbs_cyc_i = 0;
        wbs_stb_i = 0;
        wbs_we_i  = 0;
        wbs_sel_i = 0;
    endtask

    // Assert synchronous reset for four clocks.
    // Expect CS high, SCLK low, IRQ low, and both FIFOs empty.
    task automatic reset_spi();
        @(negedge wb_clk_i);
        wb_rst_i = 1;
        repeat (4) @(negedge wb_clk_i);
        wb_rst_i = 0;
    endtask

    // Write both prescaler bytes, then update only the upper byte.
    // Expect dut.regfile_wtm.prescale.prescale to go from 1234 to AB34 (hex).
    task automatic test_prescale_byte_write();
        wb_write(PRESCALE, 'h1234, 4'b0011);
        wb_write(PRESCALE, 'hAB00, 4'b0010);
    endtask

    // Enable EOT, pulse the wrapper's eot input, then write one to clear it.
    // Expect irq_o to rise after the pulse is sampled, stay high after eot
    // returns low, and fall when the IC write is sampled.
    task automatic test_eot_interrupt();
        wb_write(IM, 'h8, 4'b0001);
        eot = 1;
        @(negedge wb_clk_i);
        eot = 0;
        repeat (3) @(negedge wb_clk_i);
        wb_write(IC, 'h8, 4'b0001);
    endtask

    // CTRL[5] sets frame size; CTRL[1:0] sets {CPOL, CPHA}.
    // Automatic CS and MSB-first order are selected for all four modes.
    task automatic configure_spi(input logic [1:0] mode, input bit frame_16);
        wb_write(CTRL, {26'b0, frame_16, 3'b000, mode}, 4'b0001);
        wb_write(PRESCALE, 4, 4'b0011);
        wb_write(GCLK, 1, 4'b0001);
    endtask

    // Allow time to observe idle SCLK before the write, then one complete frame.
    // Expect one TX push and eight sample edges under one low CS pulse.
    // At those edges MOSI should show A5, MSB first: 1 0 1 0 0 1 0 1.
    task automatic transmit_a5(input logic [1:0] mode);
        configure_spi(mode, 1'b0);
        repeat (4) @(negedge wb_clk_i);
        wb_write(DATA, 'hA5, 4'b0001);
        repeat (120) @(negedge wb_clk_i);
    endtask

    // Idle low. First bit ready before the first rising edge.
    // Sample on rising edges; shift the next bit on falling edges.
    task automatic test_mode0();
        transmit_a5(2'b00);
    endtask

    // Idle low. Launch the first bit on the first rising edge.
    // Sample on falling edges; shift on rising edges.
    task automatic test_mode1();
        transmit_a5(2'b01);
    endtask

    // Idle high. First bit ready before the first falling edge.
    // Sample on falling edges; shift the next bit on rising edges.
    task automatic test_mode2();
        transmit_a5(2'b10);
    endtask

    // Idle high. Launch the first bit on the first falling edge.
    // Sample on rising edges; shift on falling edges.
    task automatic test_mode3();
        transmit_a5(2'b11);
    endtask

    // Write B642 on both low byte lanes. Expect one TX push, then 16 rising
    // SCLK edges under one CS assertion, with B6 first and 42 second.
    task automatic test_16bit_transmit();
        configure_spi(2'b00, 1'b1);
        wb_write(DATA, 'hB642, 4'b0011);
        repeat (200) @(negedge wb_clk_i);
    endtask

    initial begin
        reset_spi();
        test_prescale_byte_write();
        test_eot_interrupt();
        test_mode0();

        // Start the next example independently, even if CS stayed low.
        reset_spi();
        test_mode1();
        reset_spi();
        test_mode2();
        reset_spi();
        test_mode3();
        reset_spi();
        test_16bit_transmit();
        $finish;
    end
endmodule

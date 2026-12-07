`timescale 1ns/1ps

module tb_spi_target_regs;

    logic clk = 0;
    always #5 clk = ~clk;

    logic        rst = 1;
    logic        cyc = 0, stb = 0, we = 0;
    logic [3:0]  sel = 0;
    logic [31:0] addr = 0, write_data = 0;
    logic [31:0] read_data;
    logic        ack;

    logic        cpol, cpha;
    logic [2:0]  frame_bytes;
    logic [31:0] tx_data;

    logic        busy = 0, rx_ready = 0, rx_full = 0;
    logic [31:0] rx_data = 0;
    logic        rx_pop;
    int          pop_count = 0;

    spi_target_regs dut (
        .wb_clk_i(clk),
        .wb_rst_i(rst),
        .wbs_stb_i(stb),
        .wbs_cyc_i(cyc),
        .wbs_we_i(we),
        .wbs_sel_i(sel),
        .wbs_dat_i(write_data),
        .wbs_adr_i(addr),
        .wbs_ack_o(ack),
        .wbs_dat_o(read_data),
        .cpol_o(cpol),
        .cpha_o(cpha),
        .frame_bytes_o(frame_bytes),
        .tx_data_o(tx_data),
        .busy_i(busy),
        .rx_ready_i(rx_ready),
        .rx_full_i(rx_full),
        .rx_data_i(rx_data),
        .rx_pop_o(rx_pop)
    );

    always @(posedge clk)
        if (rx_pop)
            pop_count <= pop_count + 1;

    task automatic bus_idle();
        cyc = 0;
        stb = 0;
        we = 0;
        addr = 0;
        sel = 0;
        write_data = 0;
    endtask

    task automatic wb_write(
        input logic [31:0] address,
        input logic [31:0] value,
        input logic [3:0]  byte_select
    );
        @(negedge clk);
        cyc = 1;
        stb = 1;
        we = 1;
        addr = address;
        sel = byte_select;
        write_data = value;

        @(posedge clk);
        if (ack !== 1'b1)
            $fatal(1, "Write to %h was not acknowledged", address);

        @(negedge clk);
        bus_idle();
    endtask

    task automatic wb_expect_read(
        input logic [31:0] address,
        input logic [31:0] expected
    );
        @(negedge clk);
        cyc = 1;
        stb = 1;
        we = 0;
        addr = address;
        sel = 4'b1111;

        @(posedge clk);
        if (ack !== 1'b1 || read_data !== expected)
            $fatal(1, "Read %h: expected %h, got %h, ACK=%b",
                   address, expected, read_data, ack);

        @(negedge clk);
        bus_idle();
    endtask

    initial begin
        repeat (2) @(posedge clk);
        @(negedge clk);
        rst = 0;

        // ADDR offset is 0 so we should expect config at the read output (because default bit frame is 1 --> we should expect 00100)
        wb_expect_read(32'h0, 32'h04);

        // Mode 3, two bytes. CONFIG = (2 << 2) | 3.
        wb_write(32'h0, 32'h0B, 4'b0001);
        wb_expect_read(32'h0, 32'h0B);
        if ({frame_bytes, cpol, cpha} !== 5'b010_11)
            $fatal(1, "Incorrect SPI configuration outputs");

        // wb_write clears the bus after the write.
        wb_write(32'h4, 32'h0000ABCD, 4'b1111);
        if (tx_data !== 32'h0000ABCD)
            $fatal(1, "TX_DATA did not retain ABCD");

        // Replace only the low byte. The next byte should still be AB.
        wb_write(32'h4, 32'h00000012, 4'b0001);
        if (tx_data !== 32'h0000AB12)
            $fatal(1, "Incorrect byte-select behavior");

        // Model one completed SPI word waiting in the FIFO.
        rx_data = 32'h00001234;
        rx_ready = 1;
        wb_expect_read(32'hC, 32'h2);  // STATUS: RX_READY
        if (pop_count != 0)
            $fatal(1, "Reading STATUS popped the FIFO");

        wb_expect_read(32'h8, 32'h00001234);
        rx_ready = 0;                  // FIFO is now empty
        wb_expect_read(32'h8, 32'h0);
        if (pop_count != 1)
            $fatal(1, "Expected one FIFO pop, got %0d", pop_count);

        $display("PASS: SPI target Wishbone register tests");
        $stop;
    end

endmodule
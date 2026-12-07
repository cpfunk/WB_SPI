`timescale 1ns/1ps

module wb_tb;
    import spi_types::*;

    localparam logic [31:0] CTRL = 'h00, STATUS = 'h04, DATA = 'h08,
                            PRESCALE = 'h0C, GCLK = 'h10, INTR = 'h14;

    logic wb_clk_i = 0;
    logic wb_rst_i, wbs_stb_i, wbs_cyc_i, wbs_we_i, wbs_ack_o;
    logic [3:0] wbs_sel_i;
    logic [31:0] wbs_dat_i, wbs_adr_i, wbs_dat_o;
    t_spi_csr_regfile spi_regfile;
    logic busy_i, tx_full_i, tx_empty_i, tx_push_o;
    logic rx_full_i, rx_empty_i, rx_pop_o;
    logic [15:0] tx_data_o, rx_data_i;
    logic eot_i, irq_o;

    spi_wb_config_reg dut (.*);
    always #5 wb_clk_i = ~wb_clk_i;

    // Count what a synchronous FIFO would actually accept at its clock edge.
    int pushes = 0, pops = 0;
    logic [15:0] last_tx;
    always @(posedge wb_clk_i) begin
        if (!wb_rst_i) begin
            if ($isunknown({tx_push_o, rx_pop_o}))
                $fatal(1, "Unknown FIFO strobe");
            if (tx_push_o) begin
                if (tx_full_i) $fatal(1, "Push into full TX FIFO");
                pushes++;
                last_tx = tx_data_o;
            end
            if (rx_pop_o) begin
                if (rx_empty_i) $fatal(1, "Pop from empty RX FIFO");
                pops++;
            end
        end
    end

    // Drive on falling edges. Sample ACK and read data together on a rising edge.
    task automatic transfer(input bit wr, input logic [31:0] addr, value,
                            input logic [3:0] sel, output logic [31:0] result);
        bit acknowledged;
        acknowledged = 0;
        @(negedge wb_clk_i);
        wbs_cyc_i = 1;
        wbs_stb_i = 1;
        wbs_we_i  = wr;
        wbs_adr_i = addr;
        wbs_dat_i = value;
        wbs_sel_i = sel;
        repeat (16) begin
            @(posedge wb_clk_i);
            if (wbs_ack_o === 1'b1) begin
                result = wbs_dat_o;
                acknowledged = 1;
                break;
            end
        end
        if (!acknowledged)
            $fatal(1, "ACK timeout at address %h, write=%b", addr, wr);

        @(negedge wb_clk_i);
        wbs_cyc_i = 0;
        wbs_stb_i = 0;
        wbs_we_i  = 0;
        wbs_sel_i = 0;
        // Allow registered FIFO strobes to reach their sampling edge.
        @(negedge wb_clk_i);
    endtask

    task automatic wb_write(input logic [31:0] addr, value,
                            input logic [3:0] sel = 4'hF);
        logic [31:0] unused;
        transfer(1, addr, value, sel, unused);
    endtask

    task automatic check_read(input logic [31:0] addr, expected, mask);
        logic [31:0] actual;
        transfer(0, addr, 0, 4'hF, actual);
        if ((actual & mask) !== (expected & mask))
            $fatal(1, "Read %h: expected %h, got %h (mask %h)",
                   addr, expected, actual, mask);
    endtask

    initial begin
        wb_rst_i = 1;
        wbs_cyc_i = 0;
        wbs_stb_i = 0;
        wbs_we_i = 0;
        wbs_sel_i = 0;
        wbs_dat_i = 0;
        wbs_adr_i = 0;
        busy_i = 0;
        tx_empty_i = 1;
        tx_full_i = 0;
        rx_empty_i = 1;
        rx_full_i = 0;
        rx_data_i = 0;
        eot_i = 0;
        repeat (3) @(negedge wb_clk_i);
        wb_rst_i = 0;
        @(negedge wb_clk_i);
        if ({wbs_ack_o, irq_o} !== 2'b00) $fatal(1, "Expected idle ACK and IRQ");

        // Mode 3, manual CS asserted, MSB first, 16-bit frames.
        wb_write(CTRL, 'h2F, 4'b0001);
        check_read(CTRL, 'h2F, 'h3F);
        if (spi_regfile.ctrl !== 32'h0000_002F)
    $fatal(1, "CTRL output=%h, active=%b (expected 101111), reserved=%h",
           spi_regfile.ctrl, spi_regfile.ctrl[5:0], spi_regfile.ctrl.reserved);

        wb_write(PRESCALE, 'h1234);
        check_read(PRESCALE, 'h1234, 'hFFFF);
        wb_write(GCLK, 1);
        if (spi_regfile.gclk.en !== 1'b1) $fatal(1, "GCLK enable mismatch");

        // STATUS[4:0] = {rx_full, rx_empty, tx_full, tx_empty, busy}.
        check_read(STATUS, 'b01010, 'h1F);
        busy_i = 1;
        tx_empty_i = 0;
        tx_full_i = 1;
        rx_empty_i = 0;
        rx_full_i = 1;
        check_read(STATUS, 'b10101, 'h1F);
        busy_i = 0;
        tx_full_i = 0;
        rx_full_i = 0;

        wb_write(DATA, 'hCAFE, 4'b0011);
        if (pushes != 1 || last_tx !== 16'hCAFE || pops != 0)
            $fatal(1, "DATA write: pushes=%0d pops=%0d tx=%h", pushes, pops, last_tx);

        rx_data_i = 16'hBEEF;
        check_read(DATA, 'hBEEF, 'hFFFF);
        if (pops != 1 || pushes != 1)
            $fatal(1, "DATA read: pushes=%0d pops=%0d", pushes, pops);
        rx_empty_i = 1;

        // EOT is source 3. Mask it, pulse it, enable it, then clear it.
        wb_write(INTR, 0);
        @(negedge wb_clk_i);
        eot_i = 1;
        @(negedge wb_clk_i);
        eot_i = 0;
        check_read(INTR, 'h0080, 'h8088); // RIS set; MIS and IM clear
        if (irq_o !== 0) $fatal(1, "Masked EOT asserted IRQ");

        wb_write(INTR, 'h0008, 4'b0001);
        check_read(INTR, 'h8088, 'h8088);
        if (irq_o !== 1) $fatal(1, "Enabled pending EOT did not assert IRQ");

        wb_write(INTR, 'h0800, 4'b0010); // W1C in byte 1, preserve IM in byte 0
        check_read(INTR, 'h0008, 'h8088);
        if (irq_o !== 0) $fatal(1, "IRQ stayed high after clearing EOT");
        if (pushes != 1 || pops != 1) $fatal(1, "Unexpected extra FIFO access");

        $display("PASS: Wishbone SPI config register tests");
	$stop;
    end
endmodule

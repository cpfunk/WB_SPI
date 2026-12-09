`timescale 1ns/1ps

module wb_spi_tb;
    localparam logic [31:0] CTRL = 'h00, STATUS = 'h04, DATA = 'h08,
                            PRESCALE = 'h0C, GCLK = 'h10, IM = 'h14,
                            RIS = 'h18, MIS = 'h1C, IC = 'h20;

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

    // Drive halfway before the sampling edge. Hold the request through ACK.
    task automatic transfer(input bit wr, input logic [31:0] addr, value,
                            input logic [3:0] sel, output logic [31:0] result);
        @(negedge wb_clk_i);
        wbs_cyc_i = 1;
        wbs_stb_i = 1;
        wbs_we_i = wr;
        wbs_sel_i = sel;
        wbs_adr_i = addr;
        wbs_dat_i = value;
        repeat (64) begin
            @(posedge wb_clk_i);
            if (wbs_ack_o === 1'b1) begin
                result = wbs_dat_o;
                @(negedge wb_clk_i);
                wbs_cyc_i = 0;
                wbs_stb_i = 0;
                wbs_we_i = 0;
                wbs_sel_i = 0;
                return;
            end
        end
        $fatal(1, "Wishbone ACK timeout: addr=%h write=%b", addr, wr);
    endtask

    task automatic wb_write(input logic [31:0] addr, value,
                            input logic [3:0] sel = 4'hF);
        logic [31:0] unused;
        transfer(1, addr, value, sel, unused);
    endtask

    task automatic wb_read(input logic [31:0] addr, output logic [31:0] value);
        transfer(0, addr, 0, 4'hF, value);
    endtask

    task automatic check_read(input logic [31:0] addr, expected, mask);
        logic [31:0] actual;
        wb_read(addr, actual);
        if ((actual & mask) !== (expected & mask))
            $fatal(1, "addr=%h expected=%h actual=%h mask=%h", addr, expected, actual, mask);
    endtask

    // Mode 0, MSB first. Observe what a target actually samples on MOSI.
    logic [15:0] serial_word;
    int sample_count, frame_count = 0;
    always @(negedge cs_o) begin
        serial_word = 0;
        sample_count = 0;
        if (!wb_rst_i) frame_count++;
    end
    always @(posedge sclk_o) begin
        if (!wb_rst_i && cs_o === 1'b0) begin
            serial_word = {serial_word[14:0], mosi_o};
            sample_count++;
        end
    end

    task automatic wait_for_frame_end(input logic [15:0] word, input int bits);
        logic [31:0] status_word;
        repeat (256) begin
            wb_read(STATUS, status_word);
            // STATUS[3] clears when RX contains a word. CS rises when the frame ends.
            if (status_word[3] === 1'b0 && cs_o === 1'b1) return;
        end
        $fatal(1, "Frame timeout: TX=%h RX_EMPTY=%b CS=%b SCLK edges=%0d (expected %0d) STATUS=%h",
               word, status_word[3], cs_o, sample_count, bits, status_word);
    endtask

    task automatic check_spi_pins(input logic [15:0] expected, input int bits, expected_frames);
        if (frame_count != expected_frames)
            $fatal(1, "CS frame count: expected %0d, saw %0d", expected_frames, frame_count);
        if (sample_count != bits)
            $fatal(1, "SCLK rising edges: expected %0d, saw %0d", bits, sample_count);
        if (serial_word !== expected)
            $fatal(1, "MOSI: expected %h, captured %h", expected, serial_word);
    endtask

    task automatic send_and_check_frame(input logic [15:0] word, input int bits);
        int expected_frames;
        logic [3:0] byte_select;
        logic [31:0] rx_mask;
        expected_frames = frame_count + 1;
        byte_select = (bits == 8) ? 4'b0001 : 4'b0011;
        rx_mask = (bits == 8) ? 32'hFF : 32'hFFFF;

        $display("Loopback: sending %0d-bit word %h", bits, word);
        wb_write(DATA, {16'b0, word}, byte_select);
        wait_for_frame_end(word, bits);
        check_spi_pins(word, bits, expected_frames);
        check_read(DATA, {16'b0, word}, rx_mask); // Read and pop exactly once.
        check_read(STATUS, 'h08, 'h08);           // RX FIFO should now be empty.
    endtask

    task automatic test_reset_status();
        $display("Test: reset and empty FIFOs");
        repeat (4) @(negedge wb_clk_i);
        wb_rst_i = 0;
        check_read(STATUS, 'h0A, 'h1F);
    endtask

    task automatic test_prescale_byte_write();
        $display("Test: PRESCALE readback and byte enables");
        wb_write(PRESCALE, 'h1234);
        check_read(PRESCALE, 'h1234, 'hFFFF);
        wb_write(PRESCALE, 'hAB00, 4'b0010);
        check_read(PRESCALE, 'hAB34, 'hFFFF);
    endtask

    task automatic test_eot_interrupt();
        $display("Test: EOT interrupt enable and clear");
        // EOT is an input on this wrapper. Pulse it for one clock.
        wb_write(IM, 8, 4'b0001);
        eot = 1;
        @(negedge wb_clk_i);
        eot = 0;
        check_read(RIS, 8, 8);
        check_read(MIS, 8, 'hF);
        check_read(STATUS, 'h0A, 'h1F);
        if (irq_o !== 1) $fatal(1, "Expected IRQ for enabled EOT");
        wb_write(IC, 8, 4'b0001);
        check_read(MIS, 0, 'hF);
        if (irq_o !== 0) $fatal(1, "IRQ remained high after clearing EOT");

    endtask

    task automatic test_mode0_loopback();
        $display("Test: mode 0, MSB first, automatic chip select");
        wb_write(PRESCALE, 4);
        wb_write(CTRL, 0);
        wb_write(GCLK, 1, 4'b0001);
        send_and_check_frame(16'h00A5, 8);
        // send_and_check_frame(16'h003C, 8);

        // wb_write(CTRL, 'h20); // CTRL[5] selects 16-bit frames.
        // send_and_check_frame(16'hB642, 16);
    endtask

    initial begin
        test_reset_status();
        test_prescale_byte_write();
        test_eot_interrupt();
        test_mode0_loopback();
        $display("PASS: wb_spi registers, EOT interrupt, and SPI loopback");
        $finish;
    end
endmodule

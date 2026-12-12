`define SPI_CTRL_R      32'h00000000
`define SPI_STATUS_R    32'h00000004
`define SPI_DATA_R      32'h00000008
`define SPI_PR_R        32'h0000000C
`define SPI_GCLK_R      32'h00000020

`define MAX_CYCLES      16'hFFFF
`define RAND16          (16'($urandom()))

`include "../svunit/svunit_base/svunit_defines.svh"
`include "../../../rtl/spi_types.sv"
`include "../../../rtl/wb_spi.sv"

module wb_spi_simple_unit_test;
  import svunit_pkg::svunit_testcase;
  import spi_types::*;

  string name = "wb_spi_simple_ut";
  svunit_testcase svunit_ut;

  // Wishbone signals
  reg         wb_clk_i;
  reg         wb_rst_i;
  reg  [31:0] wb_adr_i;
  reg  [31:0] wb_dat_i;
  wire [31:0] wb_dat_o;
  reg  [ 3:0] wb_sel_i;
  reg         wb_stb_i;
  reg         wb_cyc_i;
  reg         wb_we_i;
  wire        wb_ack_o;
  wire        irq_o;

  // SPI pins
  wire        sclk_o;
  wire        cs_o;
  wire        mosi_o;
  reg         miso_i;

  // Testbench config mirror
  reg  [1:0]  mode;
  reg         frame_16bit;
  reg         lsb_first;
  wire [4:0]  frame_bits = frame_16bit ? 5'd16 : 5'd8;

  parameter CLK_PERIOD = 25;

  wb_spi dut (
    .wb_clk_i (wb_clk_i),
    .wb_rst_i (wb_rst_i),
    .wb_stb_i (wb_stb_i),
    .wb_cyc_i (wb_cyc_i),
    .wb_we_i  (wb_we_i),
    .wb_sel_i (wb_sel_i),
    .wb_dat_i (wb_dat_i),
    .wb_adr_i (wb_adr_i),
    .wb_ack_o (wb_ack_o),
    .wb_dat_o (wb_dat_o),
    .sclk_o   (sclk_o),
    .cs_o     (cs_o),
    .miso_i   (miso_i),
    .mosi_o   (mosi_o),
    .irq_o    (irq_o)
  );

  initial forever #(CLK_PERIOD * 0.5) wb_clk_i <= ~wb_clk_i;

  function void build();
    svunit_ut = new(name);
  endfunction

  task setup();
    svunit_ut.setup();
    wb_clk_i    = 0;
    wb_rst_i    = 0;
    wb_adr_i    = 0;
    wb_dat_i    = 0;
    wb_sel_i    = 0;
    wb_cyc_i    = 0;
    wb_stb_i    = 0;
    wb_we_i     = 0;
    miso_i      = 0;
    mode        = 0;
    frame_16bit = 0;
    lsb_first   = 0;

    // Reset DUT
    @(negedge wb_clk_i);
    wb_rst_i = 1;
    repeat (3) @(posedge wb_clk_i);
    @(negedge wb_clk_i);
    wb_rst_i = 0;
    repeat (2) @(posedge wb_clk_i);

    // Enable GCLK
    wb_write(`SPI_GCLK_R, 32'h0000_0001);
  endtask

  task teardown();
    svunit_ut.teardown();
  endtask

  //===================================
  // Wishbone Read / Write
  //===================================
  task automatic wb_read(input [31:0] adr, output [31:0] data);
    @(posedge wb_clk_i);
    wb_adr_i <= adr;
    wb_sel_i <= 4'hF;
    wb_cyc_i <= 1'b1;
    wb_stb_i <= 1'b1;
    wb_we_i  <= 1'b0;
    do @(posedge wb_clk_i); while (!wb_ack_o);
    data = wb_dat_o;
    wb_cyc_i <= 1'b0;
    wb_stb_i <= 1'b0;
  endtask

  task automatic wb_write(input [31:0] adr, input [31:0] data);
    @(posedge wb_clk_i);
    wb_adr_i <= adr;
    wb_dat_i <= data;
    wb_sel_i <= 4'hF;
    wb_cyc_i <= 1'b1;
    wb_stb_i <= 1'b1;
    wb_we_i  <= 1'b1;
    do @(posedge wb_clk_i); while (!wb_ack_o);
    wb_cyc_i <= 1'b0;
    wb_stb_i <= 1'b0;
    wb_we_i  <= 1'b0;
  endtask

  //===================================
  // SPI Helpers
  //===================================
  task automatic configure_spi(
      input [1:0]  spi_mode,
      input bit    is_16bit,
      input bit    is_lsb,
      input [15:0] prescale = 16'd0
  );
    ctrl_r_t   ctrl;
    pr_r_t     pr;
    status_r_t st;
    begin
      do wb_read(`SPI_STATUS_R, st); while (st.busy);

      pr          = '0;
      pr.prescale = prescale;
      wb_write(`SPI_PR_R, pr);

      ctrl            = '0;
      ctrl.enable     = 1'b1;
      ctrl.mode       = spi_mode;
      ctrl.frame_size = is_16bit;
      ctrl.order      = is_lsb;
      wb_write(`SPI_CTRL_R, ctrl);

      mode        = spi_mode;
      frame_16bit = is_16bit;
      lsb_first   = is_lsb;
    end
  endtask

  task automatic push_tx(input [15:0] word);
    status_r_t st;
    data_r_t   d;
    begin
      do wb_read(`SPI_STATUS_R, st); while (st.tx_full);
      d      = '0;
      d.data = word;
      wb_write(`SPI_DATA_R, d);
    end
  endtask

  task automatic pop_rx(output [15:0] word);
    status_r_t st;
    data_r_t   d;
    begin
      do wb_read(`SPI_STATUS_R, st); while (st.rx_empty);
      wb_read(`SPI_DATA_R, d);
      word = d.data;
    end
  endtask

  // Simple SPI Slave BFM
  task automatic run_slave_word(
      input  [15:0] miso_word,
      output [15:0] mosi_word,
      input  bit    wait_cs_rise = 1'b1
  );
    int        idx;
    int        cnt;
    reg [15:0] mask;
    begin
      mosi_word = 16'h0;
      cnt       = 0;
      idx       = lsb_first ? 0 : (frame_bits - 1);
      mask      = frame_16bit ? 16'hFFFF : 16'h00FF;

      if (cs_o !== 1'b0) @(negedge cs_o);

      if (mode[0] == 1'b0) miso_i = miso_word[idx];

      while (cnt < frame_bits) begin
        case (mode)
          2'd0: begin
            @(posedge sclk_o);
            mosi_word[idx] = mosi_o;
            @(negedge sclk_o);
            if (cnt + 1 < frame_bits)
              miso_i = miso_word[lsb_first ? (idx + 1) : (idx - 1)];
          end
          2'd1: begin
            @(posedge sclk_o);
            miso_i = miso_word[idx];
            @(negedge sclk_o);
            mosi_word[idx] = mosi_o;
          end
          2'd2: begin
            @(negedge sclk_o);
            mosi_word[idx] = mosi_o;
            @(posedge sclk_o);
            if (cnt + 1 < frame_bits)
              miso_i = miso_word[lsb_first ? (idx + 1) : (idx - 1)];
          end
          2'd3: begin
            @(negedge sclk_o);
            miso_i = miso_word[idx];
            @(posedge sclk_o);
            mosi_word[idx] = mosi_o;
          end
        endcase
        idx = lsb_first ? (idx + 1) : (idx - 1);
        cnt++;
      end

      if (wait_cs_rise && (cs_o !== 1'b1)) @(posedge cs_o);
      miso_i     = 1'b0;
      mosi_word &= mask;
    end
  endtask

  task automatic transfer_and_check(input [15:0] tx_val, input [15:0] rx_val);
    reg [15:0] mask;
    reg [15:0] got_mosi;
    reg [15:0] got_miso;
    begin
      mask = frame_16bit ? 16'hFFFF : 16'h00FF;
      fork
        run_slave_word(rx_val & mask, got_mosi, 1'b1);
        push_tx(tx_val & mask);
      join
      pop_rx(got_miso);

      `FAIL_IF_LOG(got_mosi !== (tx_val & mask),
        $sformatf("MOSI mismatch (Mode %0d, %0d-bit, LSB=%0b): expected 0x%04h, got 0x%04h",
          mode, frame_bits, lsb_first, tx_val & mask, got_mosi))

      `FAIL_IF_LOG(got_miso !== (rx_val & mask),
        $sformatf("MISO mismatch (Mode %0d, %0d-bit, LSB=%0b): expected 0x%04h, got 0x%04h",
          mode, frame_bits, lsb_first, rx_val & mask, got_miso))
    end
  endtask

  //===================================
  // Unit Tests
  //===================================
  `SVUNIT_TESTS_BEGIN

    // 1. Verify all 4 SPI modes (8-bit & 16-bit, MSB & LSB)
    `SVTEST(test_all_spi_modes)
      for (int m = 0; m < 4; m++) begin
        // 8-bit MSB
        configure_spi(m[1:0], 1'b0, 1'b0);
        repeat (8) transfer_and_check(`RAND16, `RAND16);

        // 8-bit LSB
        configure_spi(m[1:0], 1'b0, 1'b1);
        repeat (8) transfer_and_check(`RAND16, `RAND16);

        // 16-bit MSB
        configure_spi(m[1:0], 1'b1, 1'b0);
        repeat (8) transfer_and_check(`RAND16, `RAND16);

        // 16-bit LSB
        configure_spi(m[1:0], 1'b1, 1'b1);
        repeat (8) transfer_and_check(`RAND16, `RAND16);
      end
    `SVTEST_END

    // 2. Verify TX/RX FIFO fill, flags, continuous burst, and ordered drain
    `SVTEST(test_fifo_operation)
      status_r_t   st;
      data_r_t     d;
      int          depth;
      logic [15:0] tx_list[$];
      logic [15:0] rx_list[$];
      logic [15:0] got_mosi;
      logic [15:0] got_miso;

      configure_spi(2'd0, 1'b0, 1'b0, 16'd8); // Slow prescaler so FIFO fills before word 0 finishes

      // Confirm FIFOs start empty
      wb_read(`SPI_STATUS_R, st);
      `FAIL_UNLESS_LOG(st.tx_empty && st.rx_empty, "Expected TX and RX FIFOs empty initially")

      // Push entries until tx_full asserts
      depth = 0;
      while (depth < 64) begin
        wb_read(`SPI_STATUS_R, st);
        if (st.tx_full) break;

        d      = '0;
        d.data = 8'h20 + depth[7:0];
        wb_write(`SPI_DATA_R, d);

        tx_list.push_back(d.data[7:0]);
        rx_list.push_back(8'hB0 + depth[7:0]);
        depth++;
      end

      `FAIL_IF_LOG(depth == 0 || depth == 64, $sformatf("Invalid FIFO depth detected: %0d", depth))

      // Slave receives all queued words back-to-back
      for (int i = 0; i < depth; i++) begin
        run_slave_word(rx_list[i], got_mosi, (i == depth - 1));
        `FAIL_IF_LOG(got_mosi !== tx_list[i],
          $sformatf("FIFO TX[%0d] mismatch: expected 0x%02h, got 0x%02h", i, tx_list[i], got_mosi))
      end

      // Wait for transfer completion and check flags
      do wb_read(`SPI_STATUS_R, st); while (st.busy);
      `FAIL_UNLESS_LOG(st.tx_empty && !st.rx_empty, "Expected tx_empty=1 and rx_empty=0 after burst")

      // Drain RX FIFO and verify order
      for (int i = 0; i < depth; i++) begin
        pop_rx(got_miso);
        `FAIL_IF_LOG(got_miso !== rx_list[i],
          $sformatf("FIFO RX[%0d] mismatch: expected 0x%02h, got 0x%02h", i, rx_list[i], got_miso))
      end

      wb_read(`SPI_STATUS_R, st);
      `FAIL_UNLESS_LOG(st.rx_empty, "Expected rx_empty=1 after draining all RX entries")
    `SVTEST_END

  `SVUNIT_TESTS_END

endmodule
// ============================================================================
// SPI Peripheral Register Offsets
// ============================================================================
`define SPI_CTRL_R           32'h00000000  // Core configuration: SPI mode, frame size, bit order, CS control
`define SPI_STATUS_R         32'h00000004  // Live bus busy flag and TX/RX FIFO status flags
`define SPI_DATA_R           32'h00000008  // Write pushes to TX FIFO; Read pops from RX FIFO
`define SPI_PR_R             32'h0000000C  // Prescale: clock divider setting SCLK frequency relative to GCLK
`define SPI_GCLK_R           32'h00000010  // Gated Clock Enable (note: overlaps 0x10 with IM)
`define SPI_IM_R             32'h00000010  // Interrupt Mask (1 = enable, 0 = mask)
`define SPI_RIS_R            32'h00000014  // Raw Interrupt Status (unmasked hardware flags)
`define SPI_MIS_R            32'h00000018  // Masked Interrupt Status (RIS & IM)
`define SPI_IC_R             32'h0000001C  // Interrupt Clear (write 1 to clear sticky error flags)

// ============================================================================
// SPI_CTRL_R (0x00)
// ============================================================================
`define SPI_CTRL_FRAME_16    32'h00000020  // Frame size: 0 = 8-bit, 1 = 16-bit (bit 5)
`define SPI_CTRL_ORDER_LSB   32'h00000010  // Bit order: 0 = MSB first, 1 = LSB first (bit 4)
`define SPI_CTRL_CS_OUT      32'h00000008  // Manual CS output: 1 pulls CS low (bit 3)
`define SPI_CTRL_CS_MANUAL   32'h00000004  // CS control: 0 = auto, 1 = manual (bit 2)
`define SPI_CTRL_MODE_M      32'h00000003  // SPI mode mask [1:0] (CPOL = bit 1, CPHA = bit 0)
`define SPI_CTRL_MODE_S      0
`define SPI_CTRL_MODE_0      32'h00000000  // CPOL=0, CPHA=0
`define SPI_CTRL_MODE_1      32'h00000001  // CPOL=0, CPHA=1
`define SPI_CTRL_MODE_2      32'h00000002  // CPOL=1, CPHA=0
`define SPI_CTRL_MODE_3      32'h00000003  // CPOL=1, CPHA=1

// ============================================================================
// SPI_STATUS_R (0x04) (Reset: 32'h0000_000A)
// ============================================================================
`define SPI_STATUS_BUFFER    32'h00000020  // Buffer status flag (bit 5)
`define SPI_STATUS_RX_FULL   32'h00000010  // RX FIFO full (bit 4)
`define SPI_STATUS_RX_EMPTY  32'h00000008  // RX FIFO empty (bit 3, reset = 1)
`define SPI_STATUS_TX_FULL   32'h00000004  // TX FIFO full (bit 2)
`define SPI_STATUS_TX_EMPTY  32'h00000002  // TX FIFO empty (bit 1, reset = 1)
`define SPI_STATUS_BUSY      32'h00000001  // Module is performing an SPI transfer (bit 0)

// ============================================================================
// SPI_DATA_R (0x08) / SPI_PR_R (0x0C) / SPI_GCLK_R (0x10)
// ============================================================================
`define SPI_DATA_M           32'h0000FFFF
`define SPI_DATA_S           0
`define SPI_PR_M             32'h0000FFFF
`define SPI_PR_S             0
`define SPI_IM_ENABLE        32'h80000000
`define SPI_INT_RXNE         32'h80000000
`define SPI_INT_TXE          32'h40000000
`define SPI_INT_TXF          32'h20000000
`define SPI_INT_EOT          32'h10000000
`define SPI_GCLK_ENABLE      32'h80000000

`define RAND16 (16'($urandom()))
`define MAX_CYCLES 16'hFFFF

`define WAIT_POSEDGE_TIMEOUT(SIG, CLK) \
  begin \
    fork \
      begin \
        @(posedge (SIG)); \
      end \
      begin \
        repeat (`MAX_CYCLES) @(posedge (CLK)); \
        `FAIL_IF_LOG(1, $sformatf("Timed out after %0d cycles waiting for posedge of %s", (`MAX_CYCLES), `"SIG`")) \
      end \
    join_any \
    disable fork; \
  end

`define WAIT_NEGEDGE_TIMEOUT(SIG, CLK) \
  begin \
    fork \
      begin \
        @(negedge (SIG)); \
      end \
      begin \
        repeat (`MAX_CYCLES) @(posedge (CLK)); \
        `FAIL_IF_LOG(1, $sformatf("Timed out after %0d cycles waiting for negedge of %s", (`MAX_CYCLES), `"SIG`")) \
      end \
    join_any \
    disable fork; \
  end

`include "../svunit/svunit_base/svunit_defines.svh"
`include "../../../rtl/wb_spi.v"

module wb_spi_unit_test;
  import svunit_pkg::svunit_testcase;

  string name = "wb_spi_ut";
  svunit_testcase svunit_ut;

  integer NUM_TESTS = 100;

  // Wishbone signals
  reg         wb_clk_i;
  reg         wb_rst_i;
  reg  [31:0] wb_adr_i;
  reg  [31:0] wb_dat_i;
  wire [31:0] wb_dat_o;
  reg  [ 3:0] wb_sel_i;
  reg         wb_cyc_i;
  reg         wb_stb_i;
  wire        wb_ack_o;
  reg         wb_we_i;
  wire        IRQ;

  // SPI interface
  wire        sclk_o;
  wire        cs_o;
  wire        mosi_o;
  reg         miso_i;

  parameter CLK_PERIOD = 25;

  //===================================
  // UUT Instantiation
  //===================================
  wb_spi dut (
      .clk_i(wb_clk_i),
      .rst_i(wb_rst_i),
      .adr_i(wb_adr_i),
      .dat_i(wb_dat_i),
      .dat_o(wb_dat_o),
      .sel_i(wb_sel_i),
      .cyc_i(wb_cyc_i),
      .stb_i(wb_stb_i),
      .ack_o(wb_ack_o),
      .we_i(wb_we_i),
      .IRQ(IRQ),
      .sclk_o(sclk_o),
      .cs_o(cs_o),
      .mosi_o(mosi_o),
      .miso_i(miso_i)
  );

  //===================================
  // Build / Setup / Teardown
  //===================================
  function void build();
    svunit_ut = new(name);
  endfunction

  task init();
    wb_clk_i = 0;
    wb_rst_i = 0;
    wb_adr_i = 0;
    wb_dat_i = 0;
    wb_sel_i = 0;
    wb_cyc_i = 0;
    wb_stb_i = 0;
    wb_we_i  = 0;
    miso_i   = 0;
  endtask

  initial forever #(CLK_PERIOD * 0.5) wb_clk_i <= ~wb_clk_i;

  task setup();
    svunit_ut.setup();
    init();
  endtask

  task teardown();
    svunit_ut.teardown();
  endtask

  //===================================
  // Wishbone Bus Tasks
  //===================================
  task automatic reset();
    @(negedge wb_clk_i);
    wb_rst_i = 1;
    repeat (2) @(posedge wb_clk_i);
    @(negedge wb_clk_i);
    wb_rst_i = 0;
    @(posedge wb_clk_i);
  endtask

  task automatic reset_wb();
    wb_adr_i = 0;
    wb_dat_i = 0;
    wb_sel_i = 0;
    wb_cyc_i = 0;
    wb_stb_i = 0;
    wb_we_i  = 0;
  endtask

  task automatic wb_read(
      input  [31:0] adr_i,
      output [31:0] dat_o
  );
    begin
      @(posedge wb_clk_i);
      wb_adr_i <= adr_i;
      wb_dat_i <= 32'h0;
      wb_sel_i <= 4'b1111;
      wb_cyc_i <= 1'b1;
      wb_stb_i <= 1'b1;
      wb_we_i  <= 1'b0;

      // Wait until wb_ack_o is sampled high on a clock edge
      fork
        begin
          do @(posedge wb_clk_i); while (!wb_ack_o);
        end
        begin
          repeat (`MAX_CYCLES) @(posedge wb_clk_i);
          `FAIL_IF_LOG(1, $sformatf("wb_read timed out at address 0x%h", adr_i))
        end
      join_any
      disable fork;

      dat_o = wb_dat_o;
      reset_wb();
    end
  endtask

  task automatic wb_write(
      input [31:0] adr_i,
      input [31:0] dat_i,
      input bit    verify = 1'b1
  );
    logic [31:0] reg_value;
    begin
      `INFO($sformatf("Writing 0x%h to WB address 0x%h.", dat_i, adr_i));
      @(posedge wb_clk_i);
      wb_adr_i <= adr_i;
      wb_dat_i <= dat_i;
      wb_sel_i <= 4'b1111;
      wb_cyc_i <= 1'b1;
      wb_stb_i <= 1'b1;
      wb_we_i  <= 1'b1;

      // Wait for Wishbone slave acknowledgment
      fork
        begin
          do @(posedge wb_clk_i); while (!wb_ack_o);
        end
        begin
          repeat (`MAX_CYCLES) @(posedge wb_clk_i);
          `FAIL_IF_LOG(1, $sformatf("wb_write timed out at address 0x%h", adr_i))
        end
      join_any
      disable fork;

      reset_wb();

      // Only verify non-FIFO configuration registers (reading SPI_DATA_R pops RX FIFO)
      if (verify && (adr_i != `SPI_DATA_R)) begin
        wb_read(adr_i, reg_value);
        `FAIL_UNLESS_EQUAL(reg_value, dat_i);
      end
    end
  endtask

  //===================================
  // SPI Tasks & Slave BFM
  //===================================
  reg  [1:0] mode;
  reg        frame_size_select;
  reg        bit_order_lsb;
  wire [4:0] frame_size = (frame_size_select) ? 5'd16 : 5'd8;

  task spi_enable_clk();
    wb_write(`SPI_GCLK_R, `SPI_GCLK_ENABLE, 1'b1);
  endtask

  task automatic spi_slave(input [15:0] data_i, output reg [15:0] data_o);
    integer    bit_idx;
    integer    bit_count;
    reg [15:0] bit_mask;
    begin
      data_o    = 16'h0;
      bit_count = 0;
      bit_idx   = (bit_order_lsb) ? 0 : (frame_size - 1);
      bit_mask  = (frame_size_select) ? 16'hFFFF : 16'h00FF;

      // Wait until CS is pulled low
      `WAIT_NEGEDGE_TIMEOUT(cs_o, wb_clk_i);

      // CPHA == 0 (Modes 0 and 2): first bit must be valid on MISO before first SCLK edge
      if (mode[0] == 1'b0) begin
        miso_i = data_i[bit_idx];
      end

      while (bit_count < frame_size) begin
        case (mode)
          2'd0: begin // CPOL=0, CPHA=0: sample on rising, shift on falling
            `WAIT_POSEDGE_TIMEOUT(sclk_o, wb_clk_i);
            data_o[bit_idx] = mosi_o;
            `WAIT_NEGEDGE_TIMEOUT(sclk_o, wb_clk_i);
            if (bit_count + 1 < frame_size) begin
              miso_i = data_i[(bit_order_lsb) ? (bit_idx + 1) : (bit_idx - 1)];
            end
          end

          2'd1: begin // CPOL=0, CPHA=1: shift on rising, sample on falling
            `WAIT_POSEDGE_TIMEOUT(sclk_o, wb_clk_i);
            miso_i = data_i[bit_idx];
            `WAIT_NEGEDGE_TIMEOUT(sclk_o, wb_clk_i);
            data_o[bit_idx] = mosi_o;
          end

          2'd2: begin // CPOL=1, CPHA=0: sample on falling, shift on rising
            `WAIT_NEGEDGE_TIMEOUT(sclk_o, wb_clk_i);
            data_o[bit_idx] = mosi_o;
            `WAIT_POSEDGE_TIMEOUT(sclk_o, wb_clk_i);
            if (bit_count + 1 < frame_size) begin
              miso_i = data_i[(bit_order_lsb) ? (bit_idx + 1) : (bit_idx - 1)];
            end
          end

          2'd3: begin // CPOL=1, CPHA=1: shift on falling, sample on rising
            `WAIT_NEGEDGE_TIMEOUT(sclk_o, wb_clk_i);
            miso_i = data_i[bit_idx];
            `WAIT_POSEDGE_TIMEOUT(sclk_o, wb_clk_i);
            data_o[bit_idx] = mosi_o;
          end
        endcase

        bit_idx   = (bit_order_lsb) ? (bit_idx + 1) : (bit_idx - 1);
        bit_count = bit_count + 1;
      end

      // Wait until CS is deasserted high
      `WAIT_POSEDGE_TIMEOUT(cs_o, wb_clk_i);
      data_o &= bit_mask;
    end
  endtask

  task automatic spi_set_mode(input [1:0] mode_i);
    reg [31:0] ctrl_r_data;
    reg [31:0] selected_mode;
    begin
      case (mode_i)
        2'd0: selected_mode = `SPI_CTRL_MODE_0;
        2'd1: selected_mode = `SPI_CTRL_MODE_1;
        2'd2: selected_mode = `SPI_CTRL_MODE_2;
        2'd3: selected_mode = `SPI_CTRL_MODE_3;
      endcase

      wb_read(`SPI_CTRL_R, ctrl_r_data);
      ctrl_r_data = (ctrl_r_data & ~`SPI_CTRL_MODE_M) | selected_mode;
      wb_write(`SPI_CTRL_R, ctrl_r_data, 1'b1);
      mode = mode_i;
    end
  endtask

  task automatic spi_set_frame_size(input [4:0] frame_size_i);
    reg [31:0] ctrl_r_data;
    begin
      wb_read(`SPI_CTRL_R, ctrl_r_data);
      case (frame_size_i)
        5'd8: begin
          ctrl_r_data &= ~(`SPI_CTRL_FRAME_16);
          frame_size_select = 1'b0;
        end
        5'd16: begin
          ctrl_r_data |= `SPI_CTRL_FRAME_16;
          frame_size_select = 1'b1;
        end
        default: `FAIL_IF_LOG(1, $sformatf("Unsupported frame size: %0d", frame_size_i))
      endcase
      wb_write(`SPI_CTRL_R, ctrl_r_data, 1'b1);
    end
  endtask

  task automatic spi_set_order(input bit lsb_first);
    reg [31:0] ctrl_r_data;
    begin
      wb_read(`SPI_CTRL_R, ctrl_r_data);
      if (lsb_first)
        ctrl_r_data |= `SPI_CTRL_ORDER_LSB;
      else
        ctrl_r_data &= ~(`SPI_CTRL_ORDER_LSB);
      wb_write(`SPI_CTRL_R, ctrl_r_data, 1'b1);
      bit_order_lsb = lsb_first;
    end
  endtask

  task automatic spi_send_to_target(input [31:0] data_i);
    logic [31:0] status_r_data;
    bit          tx_ready;
    begin
      tx_ready = 1'b0;
      for (int i = 0; i < `MAX_CYCLES; i++) begin
        wb_read(`SPI_STATUS_R, status_r_data);
        if ((status_r_data & `SPI_STATUS_TX_FULL) == 0) begin
          tx_ready = 1'b1;
          break;
        end
      end
      `FAIL_UNLESS(tx_ready);

      // Do not read back SPI_DATA_R after writing
      wb_write(`SPI_DATA_R, data_i, 1'b0);
    end
  endtask

  task automatic spi_read_target_msg(output reg [31:0] data_o);
    logic [31:0] status_r_data;
    bit          rx_ready;
    begin
      rx_ready = 1'b0;
      for (int i = 0; i < `MAX_CYCLES; i++) begin
        wb_read(`SPI_STATUS_R, status_r_data);
        if ((status_r_data & `SPI_STATUS_RX_EMPTY) == 0) begin
          rx_ready = 1'b1;
          break;
        end
      end
      `FAIL_UNLESS(rx_ready);

      wb_read(`SPI_DATA_R, data_o);
    end
  endtask

  task automatic spi_transmit(input [15:0] master_data, input [15:0] slave_data);
    reg [15:0] mosi_data;
    reg [31:0] miso_data;
    reg [15:0] mask;
    begin
      mask = (frame_size_select) ? 16'hFFFF : 16'h00FF;

      // Start the slave BFM concurrently with the Wishbone write so no edges are missed
      fork
        spi_slave(slave_data & mask, mosi_data);
        spi_send_to_target({16'h0000, master_data & mask});
      join

      spi_read_target_msg(miso_data);

      // Verify MOSI (master -> slave) and MISO (slave -> master)
      `FAIL_UNLESS_EQUAL(master_data & mask, mosi_data);
      `FAIL_UNLESS_EQUAL(slave_data & mask,  miso_data[15:0]);
    end
  endtask

  //===================================
  // Test Sequences
  //===================================
  task config_test();
    begin
      reset();
      spi_enable_clk();
      spi_set_order(1'b0); // Default MSB-first
      spi_set_frame_size(8);
      spi_set_mode(0);
    end
  endtask

  task automatic test_mode(input [1:0] mode_i);
    begin
      config_test();
      spi_set_mode(mode_i);

      // Test in 8-bit mode (MSB first)
      spi_set_order(1'b0);
      spi_set_frame_size(8);
      for (int i = 0; i < NUM_TESTS; i++) begin
        spi_transmit(.master_data(`RAND16), .slave_data(`RAND16));
      end

      // Test in 16-bit mode (MSB first)
      spi_set_frame_size(16);
      for (int i = 0; i < NUM_TESTS; i++) begin
        spi_transmit(.master_data(`RAND16), .slave_data(`RAND16));
      end

      // Test in 16-bit mode (LSB first)
      spi_set_order(1'b1);
      for (int i = 0; i < NUM_TESTS; i++) begin
        spi_transmit(.master_data(`RAND16), .slave_data(`RAND16));
      end
    end
  endtask

  //===================================
  // SVUnit Test Cases
  //===================================
  `SVUNIT_TESTS_BEGIN

    `SVTEST(test_mode_0)
      test_mode(2'd0);
    `SVTEST_END

    `SVTEST(test_mode_1)
      test_mode(2'd1);
    `SVTEST_END

    `SVTEST(test_mode_2)
      test_mode(2'd2);
    `SVTEST_END

    `SVTEST(test_mode_3)
      test_mode(2'd3);
    `SVTEST_END

  `SVUNIT_TESTS_END

endmodule
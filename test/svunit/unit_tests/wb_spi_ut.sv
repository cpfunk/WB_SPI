// ============================================================================
// SPI Peripheral Register Offsets (matches t_spi_csr_data order)
// ============================================================================
`define SPI_CTRL_R           32'h00000000  // RW  | Reset: 0x0000_0000 | Core config: mode, frame size, order, CS, enable
`define SPI_STATUS_R         32'h00000004  // RO  | Reset: 0x0000_000A | Live bus busy flag and TX/RX FIFO status flags
`define SPI_DATA_R           32'h00000008  // RW  | Reset: 0x0000_0000 | Write pushes TX FIFO; Read pops RX FIFO
`define SPI_PR_R             32'h0000000C  // RW  | Reset: 0x0000_0000 | Clock divider setting SCLK relative to GCLK
`define SPI_IM_R             32'h00000010  // RW  | Reset: 0x0000_0000 | Interrupt Mask (1=enable, 0=mask)
`define SPI_RIS_R            32'h00000014  // RO  | Reset: 0x0000_0001 | Raw Interrupt Status (unmasked flags)
`define SPI_MIS_R            32'h00000018  // RO  | Reset: 0x0000_0000 | Masked Interrupt Status (MIS = RIS & IM)
`define SPI_IC_R             32'h0000001C  // W1C | Reset: 0x0000_0000 | Interrupt Clear (write 1 to clear)
`define SPI_GCLK_R           32'h00000020  // RW  | Reset: 0x0000_0000 | Core shift-engine clock gate (1=en, 0=gated)

// ============================================================================
// Register Reset Values
// ============================================================================
`define SPI_CTRL_RESET       32'h00000000
`define SPI_STATUS_RESET     32'h0000_000A  // RX_EMPTY (bit 3) = 1, TX_EMPTY (bit 1) = 1
`define SPI_DATA_RESET       32'h00000000
`define SPI_PR_RESET         32'h00000000
`define SPI_IM_RESET         32'h0000_0000
`define SPI_RIS_RESET        32'h00000001  // TXE (bit 0) = 1 at reset
`define SPI_MIS_RESET        32'h00000000
`define SPI_IC_RESET         32'h0000_0000
`define SPI_GCLK_RESET       32'h00000000

`define RAND16 (16'($urandom()))
`define MAX_CYCLES 16'hFFFF

// Timestamped assertion wrappers
`define FAIL_IF_LOG_TS(COND, MSG) \
  `FAIL_IF_LOG((COND), $sformatf("[%0t] %s", $realtime, (MSG)))

`define FAIL_UNLESS_LOG_TS(COND, MSG) \
  `FAIL_UNLESS_LOG((COND), $sformatf("[%0t] %s", $realtime, (MSG)))

`define WAIT_POSEDGE_TIMEOUT(SIG, CLK) \
  begin \
    fork \
      begin \
        @(posedge (SIG)); \
      end \
      begin \
        repeat (`MAX_CYCLES) @(posedge (CLK)); \
        `FAIL_IF_LOG_TS(1, $sformatf("[SPI Timeout] Timed out after %0d cycles waiting for posedge of '%s' (Mode=%0d, Frame=%0d-bit, Order=%s, CS=%b, SCLK=%b)", \
          (`MAX_CYCLES), `"SIG`", mode, frame_size, bit_order_lsb ? "LSB" : "MSB", cs_o, sclk_o)) \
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
        `FAIL_IF_LOG_TS(1, $sformatf("[SPI Timeout] Timed out after %0d cycles waiting for negedge of '%s' (Mode=%0d, Frame=%0d-bit, Order=%s, CS=%b, SCLK=%b)", \
          (`MAX_CYCLES), `"SIG`", mode, frame_size, bit_order_lsb ? "LSB" : "MSB", cs_o, sclk_o)) \
      end \
    join_any \
    disable fork; \
  end

`include "../svunit/svunit_base/svunit_defines.svh"
`include "../../../rtl/spi_types.sv"
`include "../../../rtl/wb_spi.sv"

module wb_spi_unit_test;
  import svunit_pkg::svunit_testcase;
  import spi_types::*;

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
  reg         wb_stb_i;
  reg         wb_cyc_i;
  reg         wb_we_i;
  wire        wb_ack_o;
  wire        irq_o;

  // SPI interface
  wire        sclk_o;
  wire        cs_o;
  wire        mosi_o;
  reg         miso_i;

  parameter CLK_PERIOD = 25;

  //===================================
  // UUT Instantiation
  //===================================
  wb_spi dut(
    .wb_clk_i(wb_clk_i),
    .wb_rst_i(wb_rst_i), 
    .wb_stb_i(wb_stb_i),
    .wb_cyc_i(wb_cyc_i),
    .wb_we_i(wb_we_i),
    .wb_sel_i(wb_sel_i),
    .wb_dat_i(wb_dat_i),
    .wb_adr_i(wb_adr_i),
    .wb_ack_o(wb_ack_o),
    .wb_dat_o(wb_dat_o),
    .sclk_o(sclk_o),
    .cs_o(cs_o),
    .miso_i(miso_i),
    .mosi_o(mosi_o),
    .irq_o(irq_o)
  );

  initial begin
    $timeformat(-9, 2, " ns", 10);
    $dumpfile("wb_spi.vcd");
    $dumpvars(0, wb_spi_unit_test);
  end

  //===================================
  // Helper Functions for Diagnostics
  //===================================
  function automatic string get_reg_name(input [31:0] adr);
    case (adr)
      `SPI_CTRL_R:   return "SPI_CTRL_R";
      `SPI_STATUS_R: return "SPI_STATUS_R";
      `SPI_DATA_R:   return "SPI_DATA_R";
      `SPI_PR_R:     return "SPI_PR_R";
      `SPI_IM_R:     return "SPI_IM_R";
      `SPI_RIS_R:    return "SPI_RIS_R";
      `SPI_MIS_R:    return "SPI_MIS_R";
      `SPI_IC_R:     return "SPI_IC_R";
      `SPI_GCLK_R:   return "SPI_GCLK_R";
      default:       return $sformatf("UNKNOWN_REG(0x%08h)", adr);
    endcase
  endfunction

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
    reset(); // Leaves DUT in clean reset state (SPI_GCLK_R[0] == 0)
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

  task automatic wb_idle();
    wb_adr_i <= 32'h0;
    wb_dat_i <= 32'h0;
    wb_sel_i <= 4'h0;
    wb_cyc_i <= 1'b0;
    wb_stb_i <= 1'b0;
    wb_we_i  <= 1'b0;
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

      fork
        begin
          do @(posedge wb_clk_i); while (!wb_ack_o);
        end
        begin
          repeat (`MAX_CYCLES) @(posedge wb_clk_i);
          `FAIL_IF_LOG_TS(1, $sformatf("[WB Read Timeout] No wb_ack_o after %0d cycles reading %s (0x%08h)",
            `MAX_CYCLES, get_reg_name(adr_i), adr_i))
        end
      join_any
      disable fork;

      dat_o = wb_dat_o;
      wb_idle();
    end
  endtask

  task automatic wb_write(
      input [31:0] adr_i,
      input [31:0] dat_i,
      input bit    verify = 1'b1
  );
    logic [31:0] reg_value;
    begin
      `INFO($sformatf("[%0t] Writing 0x%08h to %s (0x%08h).", $realtime, dat_i, get_reg_name(adr_i), adr_i));
      @(posedge wb_clk_i);
      wb_adr_i <= adr_i;
      wb_dat_i <= dat_i;
      wb_sel_i <= 4'b1111;
      wb_cyc_i <= 1'b1;
      wb_stb_i <= 1'b1;
      wb_we_i  <= 1'b1;

      fork
        begin
          do @(posedge wb_clk_i); while (!wb_ack_o);
        end
        begin
          repeat (`MAX_CYCLES) @(posedge wb_clk_i);
          `FAIL_IF_LOG_TS(1, $sformatf("[WB Write Timeout] No wb_ack_o after %0d cycles writing 0x%08h to %s (0x%08h)",
            `MAX_CYCLES, dat_i, get_reg_name(adr_i), adr_i))
        end
      join_any
      disable fork;

      wb_idle();

      if (verify && (adr_i != `SPI_DATA_R) && (adr_i != `SPI_IC_R)) begin
        wb_read(adr_i, reg_value);
        `FAIL_IF_LOG_TS(reg_value !== dat_i,
          $sformatf("[WB Readback Mismatch] %s (0x%08h): wrote 0x%08h, read back 0x%08h",
            get_reg_name(adr_i), adr_i, dat_i, reg_value))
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

  task automatic spi_enable_clk();
    begin
      // Explicitly write bit 0 = 1 (32'h0000_0001) to enable GCLK
      wb_write(`SPI_GCLK_R, 32'h0000_0001, 1'b1);
    end
  endtask

  task automatic spi_set_prescale(input [15:0] prescale_i);
    pr_r_t pr_reg;
    begin
      pr_reg          = '0;
      pr_reg.prescale = prescale_i;
      wb_write(`SPI_PR_R, pr_reg, 1'b1);
    end
  endtask

  task automatic spi_set_enable(input bit enable_i);
    ctrl_r_t ctrl_reg;
    begin
      wb_read(`SPI_CTRL_R, ctrl_reg);
      ctrl_reg.enable = enable_i;
      wb_write(`SPI_CTRL_R, ctrl_reg, 1'b1);
    end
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

      `WAIT_NEGEDGE_TIMEOUT(cs_o, wb_clk_i);

      if (mode[0] == 1'b0) begin
        miso_i = data_i[bit_idx];
      end

      while (bit_count < frame_size) begin
        case (mode)
          2'd0: begin
            `WAIT_POSEDGE_TIMEOUT(sclk_o, wb_clk_i);
            data_o[bit_idx] = mosi_o;
            `WAIT_NEGEDGE_TIMEOUT(sclk_o, wb_clk_i);
            if (bit_count + 1 < frame_size) begin
              miso_i = data_i[(bit_order_lsb) ? (bit_idx + 1) : (bit_idx - 1)];
            end
          end

          2'd1: begin
            `WAIT_POSEDGE_TIMEOUT(sclk_o, wb_clk_i);
            miso_i = data_i[bit_idx];
            `WAIT_NEGEDGE_TIMEOUT(sclk_o, wb_clk_i);
            data_o[bit_idx] = mosi_o;
          end

          2'd2: begin
            `WAIT_NEGEDGE_TIMEOUT(sclk_o, wb_clk_i);
            data_o[bit_idx] = mosi_o;
            `WAIT_POSEDGE_TIMEOUT(sclk_o, wb_clk_i);
            if (bit_count + 1 < frame_size) begin
              miso_i = data_i[(bit_order_lsb) ? (bit_idx + 1) : (bit_idx - 1)];
            end
          end

          2'd3: begin
            `WAIT_NEGEDGE_TIMEOUT(sclk_o, wb_clk_i);
            miso_i = data_i[bit_idx];
            `WAIT_POSEDGE_TIMEOUT(sclk_o, wb_clk_i);
            data_o[bit_idx] = mosi_o;
          end
        endcase

        bit_idx   = (bit_order_lsb) ? (bit_idx + 1) : (bit_idx - 1);
        bit_count = bit_count + 1;
      end

      `WAIT_POSEDGE_TIMEOUT(cs_o, wb_clk_i);
      data_o &= bit_mask;
    end
  endtask

  task automatic spi_set_mode(input [1:0] mode_i);
    ctrl_r_t ctrl_reg;
    begin
      wb_read(`SPI_CTRL_R, ctrl_reg);
      ctrl_reg.mode = mode_i;
      wb_write(`SPI_CTRL_R, ctrl_reg, 1'b1);
      mode = mode_i;
    end
  endtask

  task automatic spi_set_frame_size(input [4:0] frame_size_i);
    ctrl_r_t ctrl_reg;
    begin
      wb_read(`SPI_CTRL_R, ctrl_reg);
      case (frame_size_i)
        5'd8: begin
          ctrl_reg.frame_size = 1'b0;
          frame_size_select   = 1'b0;
        end
        5'd16: begin
          ctrl_reg.frame_size = 1'b1;
          frame_size_select   = 1'b1;
        end
        default: `FAIL_IF_LOG_TS(1, $sformatf("[Config Error] Unsupported SPI frame size requested: %0d (valid: 8 or 16)", frame_size_i))
      endcase
      wb_write(`SPI_CTRL_R, ctrl_reg, 1'b1);
    end
  endtask

  task automatic spi_set_order(input bit lsb_first);
    ctrl_r_t ctrl_reg;
    begin
      wb_read(`SPI_CTRL_R, ctrl_reg);
      ctrl_reg.order = lsb_first;
      wb_write(`SPI_CTRL_R, ctrl_reg, 1'b1);
      bit_order_lsb = lsb_first;
    end
  endtask

  task automatic spi_send_to_target(input [15:0] data_i);
    status_r_t   status_reg;
    logic [31:0] gclk_val;
    data_r_t     data_reg;
    bit          tx_ready;
    begin
      // Ensure GCLK bit [0] is 1 (enabled) before pushing data
      wb_read(`SPI_GCLK_R, gclk_val);
      `FAIL_UNLESS_LOG_TS(gclk_val[0] === 1'b1,
        $sformatf("[Clock Gated] Attempted to transmit 0x%04h while SPI_GCLK_R=0x%08h (bit 0 must be 1). Call spi_enable_clk() after reset.",
          data_i, gclk_val))

      tx_ready = 1'b0;
      for (int i = 0; i < `MAX_CYCLES; i++) begin
        wb_read(`SPI_STATUS_R, status_reg);
        if (!status_reg.tx_full) begin
          tx_ready = 1'b1;
          break;
        end
      end
      `FAIL_UNLESS_LOG_TS(tx_ready,
        $sformatf("[TX FIFO Timeout] TX FIFO remained full after %0d polls while trying to send 0x%04h (SPI_STATUS_R=0x%08h, Mode=%0d, Frame=%0d-bit)",
          `MAX_CYCLES, data_i, status_reg, mode, frame_size))

      data_reg      = '0;
      data_reg.data = data_i;
      wb_write(`SPI_DATA_R, data_reg, 1'b0);
    end
  endtask

  task automatic spi_read_target_msg(output reg [15:0] data_o);
    status_r_t status_reg;
    data_r_t   data_reg;
    bit        rx_ready;
    begin
      rx_ready = 1'b0;
      for (int i = 0; i < `MAX_CYCLES; i++) begin
        wb_read(`SPI_STATUS_R, status_reg);
        if (!status_reg.rx_empty) begin
          rx_ready = 1'b1;
          break;
        end
      end
      `FAIL_UNLESS_LOG_TS(rx_ready,
        $sformatf("[RX FIFO Timeout] RX FIFO remained empty after %0d polls waiting for slave response (SPI_STATUS_R=0x%08h, Mode=%0d, Frame=%0d-bit)",
          `MAX_CYCLES, status_reg, mode, frame_size))

      wb_read(`SPI_DATA_R, data_reg);
      data_o = data_reg.data;
    end
  endtask

  // moved outside for debugging purposes
  reg [15:0] miso_data;
  reg [15:0] mosi_data;
  task automatic spi_transmit(
      input [15:0] master_data,
      input [15:0] slave_data,
      input int    iter = -1
  );
    reg [15:0] mask;
    string     iter_str;
    begin
      mask     = (frame_size_select) ? 16'hFFFF : 16'h00FF;
      iter_str = (iter >= 0) ? $sformatf(" [Iter %0d]", iter) : "";

      fork
        spi_slave(slave_data & mask, mosi_data);
        spi_send_to_target(master_data & mask);
      join

      spi_read_target_msg(miso_data);

      `FAIL_IF_LOG_TS((master_data & mask) !== mosi_data,
        $sformatf("[MOSI Data Mismatch]%s Mode=%0d, Frame=%0d-bit, Order=%s | Master sent 0x%04h, Slave BFM received 0x%04h",
          iter_str, mode, frame_size, bit_order_lsb ? "LSB" : "MSB", (master_data & mask), mosi_data))

      `FAIL_IF_LOG_TS((slave_data & mask) !== miso_data,
        $sformatf("[MISO Data Mismatch]%s Mode=%0d, Frame=%0d-bit, Order=%s | Slave sent 0x%04h, Master RX FIFO read 0x%04h",
          iter_str, mode, frame_size, bit_order_lsb ? "LSB" : "MSB", (slave_data & mask), miso_data))
    end
  endtask

  //===================================
  // Test Sequences
  //===================================
  task check_reset_values();
    logic [31:0] reg_val;
    begin
      // setup() already asserted hardware reset before entering this test
      wb_read(`SPI_CTRL_R, reg_val);
      `FAIL_IF_LOG_TS(reg_val !== `SPI_CTRL_RESET,
        $sformatf("[Reset Mismatch] SPI_CTRL_R: expected 0x%08h, got 0x%08h", `SPI_CTRL_RESET, reg_val))

      wb_read(`SPI_STATUS_R, reg_val);
      `FAIL_IF_LOG_TS(reg_val !== `SPI_STATUS_RESET,
        $sformatf("[Reset Mismatch] SPI_STATUS_R: expected 0x%08h, got 0x%08h", `SPI_STATUS_RESET, reg_val))

      wb_read(`SPI_PR_R, reg_val);
      `FAIL_IF_LOG_TS(reg_val !== `SPI_PR_RESET,
        $sformatf("[Reset Mismatch] SPI_PR_R: expected 0x%08h, got 0x%08h", `SPI_PR_RESET, reg_val))

      wb_read(`SPI_IM_R, reg_val);
      `FAIL_IF_LOG_TS(reg_val !== `SPI_IM_RESET,
        $sformatf("[Reset Mismatch] SPI_IM_R: expected 0x%08h, got 0x%08h", `SPI_IM_RESET, reg_val))

      wb_read(`SPI_RIS_R, reg_val);
      `FAIL_IF_LOG_TS(reg_val !== `SPI_RIS_RESET,
        $sformatf("[Reset Mismatch] SPI_RIS_R: expected 0x%08h, got 0x%08h", `SPI_RIS_RESET, reg_val))

      wb_read(`SPI_MIS_R, reg_val);
      `FAIL_IF_LOG_TS(reg_val !== `SPI_MIS_RESET,
        $sformatf("[Reset Mismatch] SPI_MIS_R: expected 0x%08h, got 0x%08h", `SPI_MIS_RESET, reg_val))

      wb_read(`SPI_GCLK_R, reg_val);
      `FAIL_IF_LOG_TS(reg_val !== `SPI_GCLK_RESET,
        $sformatf("[Reset Mismatch] SPI_GCLK_R: expected 0x%08h, got 0x%08h", `SPI_GCLK_RESET, reg_val))
    end
  endtask

  task config_test();
    begin
      spi_enable_clk();          // GCLK starts at 0 after reset; write 1 to enable before transfers
      spi_set_prescale(16'd0);   // 0 = fastest SCLK division (f_GCLK / 2)
      spi_set_enable(1'b1);      // CTRL.enable starts at 0 after reset
      spi_set_order(1'b0);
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
        spi_transmit(.master_data(`RAND16), .slave_data(`RAND16), .iter(i));
      end

      // Test in 16-bit mode (MSB first)
      spi_set_frame_size(16);
      for (int i = 0; i < NUM_TESTS; i++) begin
        spi_transmit(.master_data(`RAND16), .slave_data(`RAND16), .iter(i));
      end

      // Test in 16-bit mode (LSB first)
      spi_set_order(1'b1);
      for (int i = 0; i < NUM_TESTS; i++) begin
        spi_transmit(.master_data(`RAND16), .slave_data(`RAND16), .iter(i));
      end
    end
  endtask

  //===================================
  // SVUnit Test Cases
  //===================================
  `SVUNIT_TESTS_BEGIN

    `SVTEST(test_reset_values)
      check_reset_values();
    `SVTEST_END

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
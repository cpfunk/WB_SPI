// ============================================================================
// SPI Peripheral Register Offsets (matches t_spi_csr_data order)
// ============================================================================
`define SPI_CTRL_R           32'h00000000  // RW  | Reset: 0x0000_0040 | Core config: mode, frame size, order, CS, enable
`define SPI_STATUS_R         32'h00000004  // RO  | Reset: 0x0000_000A | Live bus busy flag and TX/RX FIFO status flags
`define SPI_DATA_R           32'h00000008  // RW  | Reset: 0x0000_0000 | Write pushes TX FIFO; Read pops RX FIFO
`define SPI_PR_R             32'h0000000C  // RW  | Reset: 0x0000_0000 | Clock divider setting SCLK relative to GCLK
`define SPI_IM_R             32'h00000010  // RW  | Reset: 0x0000_0000 | Interrupt Mask (1=enable, 0=mask)
`define SPI_RIS_R            32'h00000014  // RO  | Reset: 0x0000_0001 | Raw Interrupt Status (unmasked flags)
`define SPI_MIS_R            32'h00000018  // RO  | Reset: 0x0000_0000 | Masked Interrupt Status (MIS = RIS & IM)
`define SPI_IC_R             32'h0000001C  // W1C | Reset: 0x0000_0000 | Interrupt Clear (write 1 to clear)
`define SPI_GCLK_R           32'h00000020  // RW  | Reset: 0x0000_0000 | Core & FIFO clock gate (1=en, 0=gated)

// ============================================================================
// Register Reset Values
// ============================================================================
`define SPI_CTRL_RESET       32'h00000040  // CTRL.enable (bit 6) = 1 at reset
`define SPI_STATUS_RESET     32'h0000000A  // RX_EMPTY (bit 3) = 1, TX_EMPTY (bit 1) = 1
`define SPI_DATA_RESET       32'h00000000
`define SPI_PR_RESET         32'h00000000
`define SPI_IM_RESET         32'h00000000
`define SPI_RIS_RESET        32'h00000001  // TXE (bit 0) = 1 at reset
`define SPI_MIS_RESET        32'h00000000
`define SPI_IC_RESET         32'h00000000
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
    realtime start_t; \
    start_t = $realtime; \
    fork \
      begin \
        @(posedge (SIG)); \
      end \
      begin \
        repeat (`MAX_CYCLES) @(posedge (CLK)); \
        `FAIL_IF_LOG(1, $sformatf("[SPI Timeout] Started at %0t, timed out at %0t after %0d cycles waiting for posedge of '%s' (Mode=%0d, Frame=%0d-bit, Order=%s, CS=%b, SCLK=%b)", \
          start_t, $realtime, (`MAX_CYCLES), `"SIG`", mode, frame_size, bit_order_lsb ? "LSB" : "MSB", cs_o, sclk_o)) \
      end \
    join_any \
    disable fork; \
  end

`define WAIT_NEGEDGE_TIMEOUT(SIG, CLK) \
  begin \
    realtime start_t; \
    start_t = $realtime; \
    fork \
      begin \
        @(negedge (SIG)); \
      end \
      begin \
        repeat (`MAX_CYCLES) @(posedge (CLK)); \
        `FAIL_IF_LOG(1, $sformatf("[SPI Timeout] Started at %0t, timed out at %0t after %0d cycles waiting for negedge of '%s' (Mode=%0d, Frame=%0d-bit, Order=%s, CS=%b, SCLK=%b)", \
          start_t, $realtime, (`MAX_CYCLES), `"SIG`", mode, frame_size, bit_order_lsb ? "LSB" : "MSB", cs_o, sclk_o)) \
      end \
    join_any \
    disable fork; \
  end

`include "../svunit/svunit_base/svunit_defines.svh"
`include "../../../rtl/spi_types.sv"
`include "../../../rtl/wb_spi.sv"

module wb_spi_comprehensive_unit_test;
  import svunit_pkg::svunit_testcase;
  import spi_types::*;

  string name = "wb_spi_comprehensive_ut";
  svunit_testcase svunit_ut;

  integer NUM_TESTS = 50;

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

  // Testbench SPI & Reset state
  bit         reset_done = 1'b0;
  reg  [1:0]  mode;
  reg         frame_size_select;
  reg         bit_order_lsb;
  wire [4:0]  frame_size = (frame_size_select) ? 5'd16 : 5'd8;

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
    $dumpfile("wb_spi_comprehensive.vcd");
    $dumpvars(0, wb_spi_comprehensive_unit_test);
  end

  //===================================
  // Concurrent Protocol Assertions
  //===================================
  property p_wb_ack_valid;
    @(posedge wb_clk_i) disable iff (wb_rst_i || !reset_done)
    wb_ack_o |-> (wb_cyc_i && wb_stb_i);
  endproperty
  assert property (p_wb_ack_valid)
    else `FAIL_IF_LOG_TS(1, "[Protocol Violation] wb_ack_o asserted without wb_cyc_i && wb_stb_i");

  property p_outputs_known;
    @(posedge wb_clk_i) disable iff (wb_rst_i || !reset_done)
    !$isunknown({cs_o, sclk_o, mosi_o, wb_ack_o, irq_o});
  endproperty
  assert property (p_outputs_known)
    else `FAIL_IF_LOG_TS(1, "[X/Z Violation] One or more DUT outputs became X/Z after synchronous reset");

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
    reset_done        = 1'b0;
    wb_clk_i          = 0;
    wb_rst_i          = 0;
    wb_adr_i          = 0;
    wb_dat_i          = 0;
    wb_sel_i          = 0;
    wb_cyc_i          = 0;
    wb_stb_i          = 0;
    wb_we_i           = 0;
    miso_i            = 0;
    mode              = 2'd0;
    frame_size_select = 1'b0;
    bit_order_lsb     = 1'b0;
  endtask

  initial forever #(CLK_PERIOD * 0.5) wb_clk_i <= ~wb_clk_i;

  task setup();
    svunit_ut.setup();
    init();
    reset(); // Leaves DUT in clean reset state (SPI_GCLK_R[0] == 0, CTRL.enable == 1)
  endtask

  task teardown();
    svunit_ut.teardown();
  endtask

  //===================================
  // Wishbone Bus Tasks
  //===================================
  task automatic reset();
    reset_done = 1'b0;
    @(negedge wb_clk_i);
    wb_rst_i = 1;
    repeat (3) @(posedge wb_clk_i);
    @(negedge wb_clk_i);
    wb_rst_i = 0;
    repeat (2) @(posedge wb_clk_i);
    reset_done = 1'b1;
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
  task automatic spi_wait_not_busy();
    status_r_t status_reg;
    bit        idle_ok;
    begin
      idle_ok = 1'b0;
      for (int i = 0; i < `MAX_CYCLES; i++) begin
        wb_read(`SPI_STATUS_R, status_reg);
        if (!status_reg.busy) begin
          idle_ok = 1'b1;
          break;
        end
      end
      `FAIL_UNLESS_LOG_TS(idle_ok,
        $sformatf("[Busy Timeout] SPI remained busy after %0d polls (SPI_STATUS_R=0x%08h)",
          `MAX_CYCLES, status_reg))
    end
  endtask

  task automatic spi_enable_clk();
    begin
      wb_write(`SPI_GCLK_R, 32'h0000_0001, 1'b1);
    end
  endtask

  task automatic spi_disable_clk();
    begin
      wb_write(`SPI_GCLK_R, 32'h0000_0000, 1'b1);
    end
  endtask

  task automatic spi_set_prescale(input [15:0] prescale_i);
    pr_r_t pr_reg;
    begin
      spi_wait_not_busy();
      pr_reg          = '0;
      pr_reg.prescale = prescale_i;
      wb_write(`SPI_PR_R, pr_reg, 1'b1);
    end
  endtask

  task automatic spi_set_enable(input bit enable_i);
    ctrl_r_t ctrl_reg;
    begin
      spi_wait_not_busy();
      wb_read(`SPI_CTRL_R, ctrl_reg);
      ctrl_reg.enable = enable_i;
      wb_write(`SPI_CTRL_R, ctrl_reg, 1'b1);
    end
  endtask

  task automatic spi_set_manual_cs(input bit manual_en, input bit cs_assert_low);
    ctrl_r_t ctrl_reg;
    begin
      spi_wait_not_busy();
      wb_read(`SPI_CTRL_R, ctrl_reg);
      ctrl_reg.cs_manual = manual_en;
      ctrl_reg.cs_out    = cs_assert_low;
      wb_write(`SPI_CTRL_R, ctrl_reg, 1'b1);
    end
  endtask

  task automatic spi_set_mode(input [1:0] mode_i);
    ctrl_r_t ctrl_reg;
    begin
      spi_wait_not_busy();
      wb_read(`SPI_CTRL_R, ctrl_reg);
      ctrl_reg.mode = mode_i;
      wb_write(`SPI_CTRL_R, ctrl_reg, 1'b1);
      mode = mode_i;
    end
  endtask

  task automatic spi_set_frame_size(input [4:0] frame_size_i);
    ctrl_r_t ctrl_reg;
    begin
      spi_wait_not_busy();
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
      spi_wait_not_busy();
      wb_read(`SPI_CTRL_R, ctrl_reg);
      ctrl_reg.order = lsb_first;
      wb_write(`SPI_CTRL_R, ctrl_reg, 1'b1);
      bit_order_lsb = lsb_first;
    end
  endtask

  // Single-frame Slave BFM (purely SPI pin-level; never touches Wishbone bus)
  task automatic spi_slave(input [15:0] data_i, output reg [15:0] data_o, input bit wait_cs_high = 1'b1);
    integer    bit_idx;
    integer    bit_count;
    reg [15:0] bit_mask;
    begin
      data_o    = 16'h0;
      bit_count = 0;
      bit_idx   = (bit_order_lsb) ? 0 : (frame_size - 1);
      bit_mask  = (frame_size_select) ? 16'hFFFF : 16'h00FF;

      if (cs_o !== 1'b0) begin
        `WAIT_NEGEDGE_TIMEOUT(cs_o, wb_clk_i);
      end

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

      if (wait_cs_high && (cs_o !== 1'b1)) begin
        `WAIT_POSEDGE_TIMEOUT(cs_o, wb_clk_i);
      end
      miso_i  = 1'b0;
      data_o &= bit_mask;
    end
  endtask

  // Multi-frame Slave BFM: verifies CS stays continuously low across all queued words
  // (no mid-burst CS rising edges when num_words > 1) and rises only after the final word.
  task automatic spi_slave_burst(
      input  int          num_words,
      input  logic [15:0] tx_words[],
      output logic [15:0] rx_words[],
      input  bit          manual_cs_held = 1'b0
  );
    logic [15:0] rx_word;
    int          mid_burst_cs_rises;
    begin
      rx_words           = new[num_words];
      mid_burst_cs_rises = 0;

      if (cs_o !== 1'b0) begin
        `WAIT_NEGEDGE_TIMEOUT(cs_o, wb_clk_i);
      end

      // Count any unexpected posedge cs_o occurring between word 0 and the final word
      fork
        begin : cs_glitch_watcher
          forever begin
            @(posedge cs_o);
            mid_burst_cs_rises++;
          end
        end
        begin : word_shift_loop
          for (int w = 0; w < num_words; w++) begin
            // Never wait for CS high inside per-word spi_slave; CS stays low across burst
            spi_slave(tx_words[w], rx_word, 1'b0);
            rx_words[w] = rx_word;
          end
        end
      join_any
      disable cs_glitch_watcher;

      if (num_words > 1) begin
        `FAIL_IF_LOG_TS(mid_burst_cs_rises != 0,
          $sformatf("[Burst CS Violation] cs_o deasserted %0d time(s) mid-burst across %0d queued words (Frame=%0d-bit, Mode=%0d)",
            mid_burst_cs_rises, num_words, frame_size, mode))
      end

      if (!manual_cs_held && (cs_o !== 1'b1)) begin
        `WAIT_POSEDGE_TIMEOUT(cs_o, wb_clk_i);
      end
    end
  endtask

  task automatic spi_send_to_target(input [15:0] data_i);
    status_r_t status_reg;
    data_r_t   data_reg;
    bit        tx_ready;
    begin
      // TX FIFO can be written whenever !tx_full (even while busy == 1)
      tx_ready = 1'b0;
      for (int i = 0; i < `MAX_CYCLES; i++) begin
        wb_read(`SPI_STATUS_R, status_reg);
        if (!status_reg.tx_full) begin
          tx_ready = 1'b1;
          break;
        end
      end
      `FAIL_UNLESS_LOG_TS(tx_ready,
        $sformatf("[TX FIFO Timeout] TX FIFO remained full after %0d polls trying to send 0x%04h (SPI_STATUS_R=0x%08h)",
          `MAX_CYCLES, data_i, status_reg))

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
        $sformatf("[RX FIFO Timeout] RX FIFO remained empty after %0d polls waiting for slave response (SPI_STATUS_R=0x%08h)",
          `MAX_CYCLES, status_reg))

      wb_read(`SPI_DATA_R, data_reg);
      data_o = data_reg.data;
    end
  endtask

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
        spi_slave(slave_data & mask, mosi_data, 1'b1);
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

      `FAIL_IF_LOG_TS(cs_o !== 1'b1, "[Reset Mismatch] cs_o must idle high (1) after reset")
      `FAIL_IF_LOG_TS(sclk_o !== 1'b0, "[Reset Mismatch] sclk_o must idle low (0) in default Mode 0 after reset")
    end
  endtask

  task config_test();
    begin
      spi_enable_clk();          // GCLK starts at 0 after reset; write 1 to enable FIFO & core clock
      spi_set_prescale(16'd0);   // 0 = fastest SCLK division (f_GCLK / 2)
      spi_set_enable(1'b1);      // Ensure CTRL.enable == 1
      spi_set_order(1'b0);
      spi_set_frame_size(8);
      spi_set_mode(0);
    end
  endtask

  task automatic run_mode_sweep(input [1:0] mode_i);
    logic [15:0] corner_vecs[6];
    begin
      corner_vecs = '{16'h0000, 16'hFFFF, 16'hAAAA, 16'h5555, 16'h8001, 16'h0080};

      config_test();
      spi_set_mode(mode_i);

      // Verify idle SCLK polarity matches CPOL (mode_i[1]) before CS asserts
      repeat (2) @(posedge wb_clk_i);
      `FAIL_IF_LOG_TS(sclk_o !== mode_i[1],
        $sformatf("[CPOL Idle Mismatch] Mode %0d expects idle sclk_o=%b, got %b", mode_i, mode_i[1], sclk_o))

      // 1. 8-bit MSB first (corner vectors + random)
      spi_set_order(1'b0);
      spi_set_frame_size(8);
      foreach (corner_vecs[c]) begin
        spi_transmit(.master_data(corner_vecs[c]), .slave_data(~corner_vecs[c]), .iter(c));
      end
      for (int i = 0; i < NUM_TESTS; i++) begin
        spi_transmit(.master_data(`RAND16), .slave_data(`RAND16), .iter(i));
      end

      // 2. 8-bit LSB first (corner vectors + random)
      spi_set_order(1'b1);
      foreach (corner_vecs[c]) begin
        spi_transmit(.master_data(corner_vecs[c]), .slave_data(~corner_vecs[c]), .iter(c));
      end
      for (int i = 0; i < NUM_TESTS; i++) begin
        spi_transmit(.master_data(`RAND16), .slave_data(`RAND16), .iter(i));
      end

      // 3. 16-bit MSB first (corner vectors + random)
      spi_set_order(1'b0);
      spi_set_frame_size(16);
      foreach (corner_vecs[c]) begin
        spi_transmit(.master_data(corner_vecs[c]), .slave_data(~corner_vecs[c]), .iter(c));
      end
      for (int i = 0; i < NUM_TESTS; i++) begin
        spi_transmit(.master_data(`RAND16), .slave_data(`RAND16), .iter(i));
      end

      // 4. 16-bit LSB first (corner vectors + random)
      spi_set_order(1'b1);
      foreach (corner_vecs[c]) begin
        spi_transmit(.master_data(corner_vecs[c]), .slave_data(~corner_vecs[c]), .iter(c));
      end
      for (int i = 0; i < NUM_TESTS; i++) begin
        spi_transmit(.master_data(`RAND16), .slave_data(`RAND16), .iter(i));
      end
    end
  endtask

  task run_ro_registers();
    logic [31:0] before_val, after_val;
    begin
      wb_read(`SPI_STATUS_R, before_val);
      wb_write(`SPI_STATUS_R, 32'hFFFF_FFFF, 1'b0);
      wb_read(`SPI_STATUS_R, after_val);
      `FAIL_IF_LOG_TS(after_val !== before_val,
        $sformatf("[RO Violation] SPI_STATUS_R changed on write: before=0x%08h, after=0x%08h", before_val, after_val))

      wb_read(`SPI_RIS_R, before_val);
      wb_write(`SPI_RIS_R, 32'hFFFF_FFFF, 1'b0);
      wb_read(`SPI_RIS_R, after_val);
      `FAIL_IF_LOG_TS(after_val !== before_val,
        $sformatf("[RO Violation] SPI_RIS_R changed on write: before=0x%08h, after=0x%08h", before_val, after_val))

      wb_read(`SPI_MIS_R, before_val);
      wb_write(`SPI_MIS_R, 32'hFFFF_FFFF, 1'b0);
      wb_read(`SPI_MIS_R, after_val);
      `FAIL_IF_LOG_TS(after_val !== before_val,
        $sformatf("[RO Violation] SPI_MIS_R changed on write: before=0x%08h, after=0x%08h", before_val, after_val))
    end
  endtask

  task run_busy_write_protection();
    status_r_t   st;
    logic [31:0] ctrl_before, ctrl_after;
    logic [31:0] pr_before,   pr_after;
    logic [15:0] tx_words[2];
    logic [15:0] rx_words[2];
    logic [15:0] slave_rx[];
    logic [15:0] m_read;
    begin
      config_test();
      spi_set_mode(2'd0);
      spi_set_frame_size(16);
      spi_set_prescale(16'd4); // Slow enough to issue Wishbone writes mid-frame

      wb_read(`SPI_CTRL_R, ctrl_before);
      wb_read(`SPI_PR_R,   pr_before);

      tx_words = '{16'hA55A, 16'h1234};
      rx_words = '{16'h3C96, 16'h5678};

      fork
        begin
          spi_slave_burst(2, rx_words, slave_rx, 1'b0);
        end
        begin
          // Start first word
          spi_send_to_target(tx_words[0]);
          if (cs_o !== 1'b0) begin
            `WAIT_NEGEDGE_TIMEOUT(cs_o, wb_clk_i);
          end

          // Confirm busy is high mid-transfer
          wb_read(`SPI_STATUS_R, st);
          `FAIL_UNLESS_LOG_TS(st.busy === 1'b1,
            $sformatf("[Busy Flag] Expected status.busy == 1 during active frame, got STATUS=0x%08h", st))

          // Attempt illegal writes to CTRL_R and PR_R while busy (must be ignored)
          wb_write(`SPI_CTRL_R, ~ctrl_before, 1'b0);
          wb_write(`SPI_PR_R,   32'h0000_FFFF, 1'b0);

          wb_read(`SPI_CTRL_R, ctrl_after);
          wb_read(`SPI_PR_R,   pr_after);
          `FAIL_IF_LOG_TS(ctrl_after !== ctrl_before,
            $sformatf("[Busy Lock Violation] SPI_CTRL_R changed while busy: before=0x%08h, after=0x%08h", ctrl_before, ctrl_after))
          `FAIL_IF_LOG_TS(pr_after !== pr_before,
            $sformatf("[Busy Lock Violation] SPI_PR_R changed while busy: before=0x%08h, after=0x%08h", pr_before, pr_after))

          // Writing DATA_R while busy IS allowed (queues second word seamlessly with CS held low)
          spi_send_to_target(tx_words[1]);
        end
      join

      for (int i = 0; i < 2; i++) begin
        `FAIL_IF_LOG_TS(slave_rx[i] !== tx_words[i],
          $sformatf("[Busy Queue MOSI][Word %0d] Expected 0x%04h, got 0x%04h", i, tx_words[i], slave_rx[i]))
        spi_read_target_msg(m_read);
        `FAIL_IF_LOG_TS(m_read !== rx_words[i],
          $sformatf("[Busy Queue MISO][Word %0d] Expected 0x%04h, got 0x%04h", i, rx_words[i], m_read))
      end

      wb_read(`SPI_STATUS_R, st);
      `FAIL_UNLESS_LOG_TS(st.tx_empty && st.rx_empty && !st.busy,
        $sformatf("[Busy Post-Xfer] Expected empty FIFOs and !busy, got STATUS=0x%08h", st))
    end
  endtask

  task run_gclk_and_enable_gating();
    data_r_t     data_reg;
    logic [15:0] rx_word;
    begin
      // Case A: CTRL.enable == 0 -> TX FIFO accepts pre-load while CS & SCLK stay idle;
      // once CTRL.enable = 1, the single pre-loaded word shifts out cleanly without extra queued words.
      spi_enable_clk();
      spi_set_enable(1'b0);
      spi_set_mode(2'd0);
      spi_set_frame_size(8);
      spi_set_prescale(16'd0);

      data_reg      = '0;
      data_reg.data = 16'h003B;
      wb_write(`SPI_DATA_R, data_reg, 1'b0);

      repeat (30) begin
        @(posedge wb_clk_i);
        `FAIL_IF_LOG_TS(cs_o !== 1'b1, "[Enable Gate Fail] cs_o asserted while SPI_CTRL_R.enable == 0")
        `FAIL_IF_LOG_TS(sclk_o !== 1'b0, "[Enable Gate Fail] sclk_o toggled while SPI_CTRL_R.enable == 0")
      end

      // Launch slave BFM concurrently with CTRL.enable = 1 so the single pre-loaded word (0x003B) is captured cleanly
      fork
        spi_slave(16'h00E2, mosi_data, 1'b1);
        spi_set_enable(1'b1);
      join

      spi_read_target_msg(rx_word);
      `FAIL_IF_LOG_TS(mosi_data !== 16'h003B, $sformatf("[Enable Resume] Expected MOSI 0x003B, got 0x%04h", mosi_data))
      `FAIL_IF_LOG_TS(rx_word   !== 16'h00E2, $sformatf("[Enable Resume] Expected MISO 0x00E2, got 0x%04h", rx_word))

      // Case B: Gate GCLK mid-transfer (SPI_GCLK_R.en = 0) -> SCLK, FSM, shift_reg, and FIFOs freeze together,
      // then resume cleanly when GCLK = 1.
      spi_set_prescale(16'd4);
      data_reg      = '0;
      data_reg.data = 16'h00C7;
      fork
        begin
          spi_slave(16'h005A, mosi_data, 1'b1);
        end
        begin
          wb_write(`SPI_DATA_R, data_reg, 1'b0);
          if (cs_o !== 1'b0) begin
            `WAIT_NEGEDGE_TIMEOUT(cs_o, wb_clk_i);
          end
          repeat (3) @(negedge sclk_o);
          @(posedge wb_clk_i);

          // Gate GCLK off mid-bit and verify SCLK freezes
          spi_disable_clk();
          begin
            logic frozen_sclk;
            frozen_sclk = sclk_o;
            repeat (25) begin
              @(posedge wb_clk_i);
              `FAIL_IF_LOG_TS(sclk_o !== frozen_sclk,
                "[GCLK Gate Fail] sclk_o continued toggling while SPI_GCLK_R.en == 0")
            end
          end

          // Re-enable GCLK and let transfer finish
          spi_enable_clk();
        end
      join

      spi_read_target_msg(rx_word);
      `FAIL_IF_LOG_TS(mosi_data !== 16'h00C7, $sformatf("[GCLK Resume] Expected MOSI 0x00C7, got 0x%04h", mosi_data))
      `FAIL_IF_LOG_TS(rx_word   !== 16'h005A, $sformatf("[GCLK Resume] Expected MISO 0x005A, got 0x%04h", rx_word))
    end
  endtask

  task run_prescaler_dividers();
    int          prev_cycles, curr_cycles;
    logic [15:0] divs[4];
    begin
      divs = '{16'd0, 16'd1, 16'd3, 16'd7};
      config_test();
      spi_set_mode(2'd0);
      spi_set_frame_size(8);

      prev_cycles = 0;
      foreach (divs[d]) begin
        spi_set_prescale(divs[d]);
        fork
          spi_slave(16'h00A5, mosi_data, 1'b1);
          begin
            spi_send_to_target(16'h005A);
            @(posedge sclk_o);
            curr_cycles = 0;
            while (sclk_o === 1'b1) begin
              @(posedge wb_clk_i);
              curr_cycles++;
            end
          end
        join
        spi_read_target_msg(miso_data);

        `FAIL_IF_LOG_TS(curr_cycles <= prev_cycles,
          $sformatf("[Prescaler Error] prescale=%0d gave SCLK high-time %0d cycles (expected > %0d from previous divider)",
            divs[d], curr_cycles, prev_cycles))
        prev_cycles = curr_cycles;
      end
    end
  endtask

  task run_fifo_burst_and_flags();
    status_r_t   st;
    data_r_t     d_reg;
    int          fifo_depth;
    logic [4:0]  widths[2];
    logic [15:0] mask;
    logic [15:0] tx_burst[];
    logic [15:0] rx_expected[];
    logic [15:0] slave_captured[];
    logic [15:0] master_read;
    begin
      widths = '{5'd8, 5'd16};

      // Sweep both 8-bit (byte) and 16-bit (2-byte) full-FIFO bursts
      foreach (widths[w_idx]) begin
        mask = (widths[w_idx] == 5'd16) ? 16'hFFFF : 16'h00FF;

        spi_enable_clk();
        spi_set_enable(1'b1);
        spi_set_mode(2'd0);
        spi_set_frame_size(widths[w_idx]);
        spi_set_order(1'b0);
        spi_set_prescale(16'd8);

        wb_read(`SPI_STATUS_R, st);
        `FAIL_UNLESS_LOG_TS(st.tx_empty && !st.tx_full && st.rx_empty && !st.rx_full && !st.busy,
          $sformatf("[FIFO Init Flags][%0d-bit] Expected TX_EMPTY=1, RX_EMPTY=1, BUSY=0 before burst, got STATUS=0x%08h",
            widths[w_idx], st))

        // Fill TX FIFO until tx_full asserts (up to 64 max guard)
        fifo_depth = 0;
        while (fifo_depth < 64) begin
          wb_read(`SPI_STATUS_R, st);
          if (st.tx_full) break;

          d_reg      = '0;
          d_reg.data = (16'h1000 + fifo_depth[15:0]) & mask;
          wb_write(`SPI_DATA_R, d_reg, 1'b0);
          fifo_depth++;
        end

        `FAIL_IF_LOG_TS(fifo_depth == 0 || fifo_depth == 64,
          $sformatf("[FIFO Depth Error][%0d-bit] Unexpected detected TX FIFO depth: %0d", widths[w_idx], fifo_depth))

        wb_read(`SPI_STATUS_R, st);
        `FAIL_UNLESS_LOG_TS(st.tx_full && !st.tx_empty,
          $sformatf("[FIFO Full Flags][%0d-bit] Expected tx_full=1, tx_empty=0 after %0d pushes, got STATUS=0x%08h",
            widths[w_idx], fifo_depth, st))

        // Attempt one extra overflow push while full; verify it does not corrupt stored entries
        d_reg.data = 16'hDEAD & mask;
        wb_write(`SPI_DATA_R, d_reg, 1'b0);

        tx_burst    = new[fifo_depth];
        rx_expected = new[fifo_depth];
        for (int i = 0; i < fifo_depth; i++) begin
          tx_burst[i]    = (16'h1000 + i[15:0]) & mask;
          rx_expected[i] = (16'hA000 + i[15:0]) & mask;
        end

        spi_slave_burst(fifo_depth, rx_expected, slave_captured, 1'b0);

        // Wait until busy clears and TX FIFO is empty
        do wb_read(`SPI_STATUS_R, st); while (st.busy || !st.tx_empty);
        `FAIL_UNLESS_LOG_TS(st.tx_empty && !st.tx_full && !st.rx_empty,
          $sformatf("[FIFO Post-Burst Flags][%0d-bit] Expected tx_empty=1, rx_empty=0, got STATUS=0x%08h",
            widths[w_idx], st))

        // Verify all words transferred in exact FIFO order without overflow corruption
        for (int i = 0; i < fifo_depth; i++) begin
          `FAIL_IF_LOG_TS(slave_captured[i] !== tx_burst[i],
            $sformatf("[FIFO Burst MOSI][%0d-bit][Word %0d] Expected 0x%04h, Slave got 0x%04h",
              widths[w_idx], i, tx_burst[i], slave_captured[i]))

          spi_read_target_msg(master_read);
          `FAIL_IF_LOG_TS(master_read !== rx_expected[i],
            $sformatf("[FIFO Burst MISO][%0d-bit][Word %0d] Expected 0x%04h, Master RX got 0x%04h",
              widths[w_idx], i, rx_expected[i], master_read))
        end

        wb_read(`SPI_STATUS_R, st);
        `FAIL_UNLESS_LOG_TS(st.rx_empty && !st.rx_full,
          $sformatf("[FIFO Drain Flags][%0d-bit] Expected rx_empty=1 after reading all %0d words, got STATUS=0x%08h",
            widths[w_idx], fifo_depth, st))
      end
    end
  endtask

  task run_manual_cs_control();
    logic [15:0] tx_words[2];
    logic [15:0] rx_words[2];
    logic [15:0] slave_rx[];
    logic [15:0] m_read;
    begin
      config_test();
      spi_set_prescale(16'd4); // Ensure both words queue back-to-back in TX FIFO cleanly
      spi_set_mode(2'd1);
      spi_set_frame_size(8);

      // Assert CS low manually (cs_manual = 1, cs_out = 1 -> cs_o = 0)
      spi_set_manual_cs(1'b1, 1'b1);
      repeat (2) @(posedge wb_clk_i);
      `FAIL_IF_LOG_TS(cs_o !== 1'b0, "[Manual CS] Expected cs_o == 0 when cs_manual=1 and cs_out=1")

      tx_words = '{16'h0012, 16'h0034};
      rx_words = '{16'h0056, 16'h0078};

      fork
        spi_slave_burst(2, rx_words, slave_rx, 1'b1);
        begin
          spi_send_to_target(tx_words[0]);
          spi_send_to_target(tx_words[1]);
        end
      join

      // Wait for second word to finish before checking CS and releasing it
      spi_wait_not_busy();

      // CS must still be held low after transfers complete because cs_manual=1, cs_out=1
      repeat (4) @(posedge wb_clk_i);
      `FAIL_IF_LOG_TS(cs_o !== 1'b0, "[Manual CS] cs_o de-asserted prematurely while cs_manual=1, cs_out=1")

      // Release CS manually (cs_out = 0 -> cs_o = 1)
      spi_set_manual_cs(1'b1, 1'b0);
      repeat (2) @(posedge wb_clk_i);
      `FAIL_IF_LOG_TS(cs_o !== 1'b1, "[Manual CS] Expected cs_o == 1 after setting cs_out=0")

      for (int i = 0; i < 2; i++) begin
        `FAIL_IF_LOG_TS(slave_rx[i] !== tx_words[i],
          $sformatf("[Manual CS MOSI][Word %0d] Expected 0x%04h, got 0x%04h", i, tx_words[i], slave_rx[i]))
        spi_read_target_msg(m_read);
        `FAIL_IF_LOG_TS(m_read !== rx_words[i],
          $sformatf("[Manual CS MISO][Word %0d] Expected 0x%04h, got 0x%04h", i, rx_words[i], m_read))
      end

      // Restore auto CS
      spi_set_manual_cs(1'b0, 1'b0);
    end
  endtask

  task run_interrupts_and_clear();
    im_r_t  im_reg;
    ris_r_t ris_reg;
    mis_r_t mis_reg;
    ic_r_t  ic_reg;
    begin
      config_test();

      // At reset, TXE is 1 in RIS, IM is 0 -> MIS must be 0 and irq_o must be 0
      wb_read(`SPI_RIS_R, ris_reg);
      wb_read(`SPI_MIS_R, mis_reg);
      `FAIL_UNLESS_LOG_TS(ris_reg.txe === 1'b1, "[IRQ Reset] Expected RIS.txe == 1 at reset")
      `FAIL_UNLESS_LOG_TS(mis_reg == '0 && irq_o === 1'b0,
        $sformatf("[IRQ Masking] Expected MIS==0 and irq_o==0 when IM==0, got MIS=0x%08h, irq_o=%b", mis_reg, irq_o))

      // Enable TXE interrupt in IM -> MIS.txe and irq_o must assert immediately
      im_reg        = '0;
      im_reg.txe_en = 1'b1;
      wb_write(`SPI_IM_R, im_reg, 1'b1);
      wb_read(`SPI_MIS_R, mis_reg);
      `FAIL_UNLESS_LOG_TS(mis_reg.txe === 1'b1 && irq_o === 1'b1,
        $sformatf("[IRQ Unmask] Expected MIS.txe=1 and irq_o=1, got MIS=0x%08h, irq_o=%b", mis_reg, irq_o))

      // Enable RXNE and EOT masks, mask TXE, then run 1 frame transfer
      im_reg         = '0;
      im_reg.rxne_en = 1'b1;
      im_reg.eot_en  = 1'b1;
      wb_write(`SPI_IM_R, im_reg, 1'b1);

      fork
        spi_slave(16'h0099, mosi_data, 1'b1);
        spi_send_to_target(16'h0066);
      join

      wb_read(`SPI_RIS_R, ris_reg);
      wb_read(`SPI_MIS_R, mis_reg);
      `FAIL_UNLESS_LOG_TS(ris_reg.rxne === 1'b1 && ris_reg.eot === 1'b1,
        $sformatf("[IRQ Post-Xfer] Expected RIS.rxne=1 and RIS.eot=1, got RIS=0x%08h", ris_reg))
      `FAIL_UNLESS_LOG_TS(mis_reg.rxne === 1'b1 && mis_reg.eot === 1'b1 && irq_o === 1'b1,
        $sformatf("[IRQ Post-Xfer MIS] Expected MIS.rxne=1, MIS.eot=1, irq_o=1, got MIS=0x%08h, irq_o=%b", mis_reg, irq_o))

      // Write-1-to-Clear EOT via SPI_IC_R
      ic_reg     = '0;
      ic_reg.eot = 1'b1;
      wb_write(`SPI_IC_R, ic_reg, 1'b0);
      wb_read(`SPI_RIS_R, ris_reg);
      `FAIL_IF_LOG_TS(ris_reg.eot !== 1'b0,
        $sformatf("[IRQ W1C] RIS.eot failed to clear after writing SPI_IC_R.eot=1 (RIS=0x%08h)", ris_reg))

      // Pop RX FIFO to clear RXNE condition and clear RXNE in IC
      spi_read_target_msg(miso_data);
      ic_reg      = '0;
      ic_reg.rxne = 1'b1;
      wb_write(`SPI_IC_R, ic_reg, 1'b0);
      wb_read(`SPI_MIS_R, mis_reg);
      `FAIL_IF_LOG_TS(mis_reg != '0 || irq_o !== 1'b0,
        $sformatf("[IRQ Clear All] Expected MIS==0 and irq_o==0 after clearing, got MIS=0x%08h, irq_o=%b", mis_reg, irq_o))
    end
  endtask

  task run_mid_frame_reset();
    data_r_t data_reg;
    begin
      config_test();
      spi_set_mode(2'd3);
      spi_set_frame_size(16);
      spi_set_prescale(16'd2);

      data_reg      = '0;
      data_reg.data = 16'hBEEF;
      wb_write(`SPI_DATA_R, data_reg, 1'b0);

      if (cs_o !== 1'b0) begin
        `WAIT_NEGEDGE_TIMEOUT(cs_o, wb_clk_i);
      end
      repeat (5) @(negedge sclk_o);

      // Assert synchronous reset in the middle of a 16-bit Mode 3 frame
      reset();
      check_reset_values();
    end
  endtask

  //===================================
  // SVUnit Test Cases
  //===================================
  `SVUNIT_TESTS_BEGIN

    `SVTEST(test_reset_values)
      check_reset_values();
    `SVTEST_END

    `SVTEST(test_ro_registers)
      run_ro_registers();
    `SVTEST_END

    `SVTEST(test_busy_write_protection)
      run_busy_write_protection();
    `SVTEST_END

    `SVTEST(test_gclk_and_enable_gating)
      run_gclk_and_enable_gating();
    `SVTEST_END

    `SVTEST(test_prescaler_dividers)
      run_prescaler_dividers();
    `SVTEST_END

    `SVTEST(test_mode_0)
      run_mode_sweep(2'd0);
    `SVTEST_END

    `SVTEST(test_mode_1)
      run_mode_sweep(2'd1);
    `SVTEST_END

    `SVTEST(test_mode_2)
      run_mode_sweep(2'd2);
    `SVTEST_END

    `SVTEST(test_mode_3)
      run_mode_sweep(2'd3);
    `SVTEST_END

    `SVTEST(test_fifo_burst_and_flags)
      run_fifo_burst_and_flags();
    `SVTEST_END

    `SVTEST(test_manual_cs_control)
      run_manual_cs_control();
    `SVTEST_END

    `SVTEST(test_interrupts_and_clear)
      run_interrupts_and_clear();
    `SVTEST_END

    `SVTEST(test_mid_frame_reset)
      run_mid_frame_reset();
    `SVTEST_END

  `SVUNIT_TESTS_END

endmodule
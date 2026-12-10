// ============================================================================
// SPI Peripheral Register Offsets (wb_spi byte addresses)
// ============================================================================
`define SPI_CTRL_R           32'h00000000  // RW  | Reset: 0x0000_0000 | Core config: mode, frame size, order, CS
`define SPI_STATUS_R         32'h00000004  // RO  | Reset: 0x0000_000A | Live bus busy flag and TX/RX FIFO status flags
`define SPI_DATA_R           32'h00000008  // RW  | Reset: 0x0000_0000 | Write pushes TX FIFO; Read pops RX FIFO
`define SPI_PRESCALE_R             32'h0000000C  // RW  | Reset: 0x0000_0000 | Clock divider setting SCLK relative to GCLK
`define SPI_IM_R             32'h00000014  // RW  | Reset: 0x0000_0000 | Interrupt Mask (1=enable, 0=mask)
`define SPI_RIS_R            32'h00000018  // RO  | Reset: 0x0000_0002 | Raw Interrupt Status (unmasked flags)
`define SPI_MIS_R            32'h0000001C  // RO  | Reset: 0x0000_0000 | Masked Interrupt Status (MIS = RIS & IM)
`define SPI_IC_R             32'h00000020  // W1C | Reset: 0x0000_0000 | Interrupt Clear (write 1 to clear)
`define SPI_GCLK_R           32'h00000010  // RW  | Reset: 0x0000_0000 | Core shift-engine clock gate (1=en, 0=gated)

// ============================================================================
// Register Reset Values
// ============================================================================
`define SPI_CTRL_RESET       32'h00000000
`define SPI_STATUS_RESET     32'h0000000A  // RX_EMPTY (bit 3) = 1, TX_EMPTY (bit 1) = 1
`define SPI_DATA_RESET       32'h00000000
`define SPI_PRESCALE_RESET         32'h00000000
`define SPI_IM_RESET         32'h00000000
`define SPI_RIS_RESET        32'h00000002  // TXE (bit 1) = 1 at reset
`define SPI_MIS_RESET        32'h00000000
`define SPI_IC_RESET         32'h00000000
`define SPI_GCLK_RESET       32'h00000000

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
        trace($sformatf("Timed out after %0d cycles waiting for posedge of %s", (`MAX_CYCLES), `"SIG`")); \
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
        trace($sformatf("Timed out after %0d cycles waiting for negedge of %s", (`MAX_CYCLES), `"SIG`")); \
        `FAIL_IF_LOG(1, $sformatf("Timed out after %0d cycles waiting for negedge of %s", (`MAX_CYCLES), `"SIG`")) \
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
  reg         wb_clk_i = 0;
  bit         startup_reset_done;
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
  localparam logic [15:0] TEST_PRESCALE = 16'd7;

  string log_path = "wb_spi_unit_test.log";
  integer log_fd;
  int unsigned transfer_id = 0;
  string test_label = "startup";

  function automatic void trace(input string message);
    if (log_fd != 0) begin
      $fdisplay(log_fd, "[%0t] %s transfer=%0d %s",
                $realtime, test_label, transfer_id, message);
      $fflush(log_fd);
    end
  endfunction

  initial begin
    $timeformat(-9, 3, " ns", 0);
    void'($value$plusargs("WB_SPI_LOG=%s", log_path));
    log_fd = $fopen(log_path, "w");
    if (!log_fd)
      $warning("Cannot open SPI test log %s", log_path);
    else
      $display("SPI test log: %s", log_path);
  end

  final if (log_fd != 0) $fclose(log_fd);

  always @(cs_o)
    if (wb_rst_i === 1'b0)
      trace($sformatf("SPI CS=%b SCLK=%b", cs_o, sclk_o));

  // Capture the operation at the FIFO clock edge. Inspect storage after its NBA writes settle.
  always @(posedge wb_clk_i) begin : log_tx_fifo
    string entry;
    if (!wb_rst_i && dut.master.tx_fifo.en_i) begin
      entry = "";
      if (dut.master.tx_fifo.write_pulse_i && !dut.master.tx_fifo.full_o)
        entry = $sformatf(" WRITE slot=%0d in=%04h", dut.master.tx_fifo.write_ptr_r,
                          dut.master.tx_fifo.data_i);
      if (dut.master.tx_fifo.read_pulse_i && !dut.master.tx_fifo.empty_o)
        entry = {entry, $sformatf(" READ slot=%0d out=%04h", dut.master.tx_fifo.read_ptr_r,
                                  dut.master.tx_fifo.data_o)};
      if (entry != "") begin
        entry = $sformatf("TX_FIFO edge=%0t%s", $realtime, entry);
        @(negedge wb_clk_i);
        for (int i = 0; i < $size(dut.master.tx_fifo.fifo_r); i++)
          entry = {entry, $sformatf(" [%0d]=%04h", i, dut.master.tx_fifo.fifo_r[i])};
        trace(entry);
      end
    end
  end

  function automatic string reg_name(input logic [31:0] addr);
    case (addr)
      `SPI_CTRL_R: return "CTRL";
      `SPI_STATUS_R: return "STATUS";
      `SPI_DATA_R: return "DATA";
      `SPI_PRESCALE_R: return "PRESCALE";
      `SPI_GCLK_R: return "GCLK";
      `SPI_IM_R: return "IM";
      `SPI_RIS_R: return "RIS";
      `SPI_MIS_R: return "MIS";
      `SPI_IC_R: return "IC";
      default: return "unknown";
    endcase
  endfunction

  //===================================
  // UUT Instantiation
  //===================================
  wb_spi dut(
    .wb_clk_i(wb_clk_i),
    .wb_rst_i(wb_rst_i), 
    .wbs_stb_i(wb_stb_i),
    .wbs_cyc_i(wb_cyc_i),
    .wbs_we_i(wb_we_i),
    .wbs_sel_i(wb_sel_i),
    .wbs_dat_i(wb_dat_i),
    .wbs_adr_i(wb_adr_i),
    .wbs_ack_o(wb_ack_o),
    .wbs_dat_o(wb_dat_o),
    .sclk_o(sclk_o),
    .cs_o(cs_o),
    .miso_i(miso_i),
    .mosi_o(mosi_o),
    .eot(1'b0),
    .irq_o(irq_o)
  );

  // Packed signals expose each TX FIFO word in the waveform dump.
  wire [15:0] tx_slot_0 = dut.master.tx_fifo.fifo_r[0];
  wire [15:0] tx_slot_1 = dut.master.tx_fifo.fifo_r[1];
  wire [15:0] tx_slot_2 = dut.master.tx_fifo.fifo_r[2];
  wire [15:0] tx_slot_3 = dut.master.tx_fifo.fifo_r[3];

  initial begin
    $dumpfile("wb_spi.vcd");
    $dumpvars(0, wb_spi_unit_test);
  end

  //===================================
  // Build / Setup / Teardown
  //===================================
  function void build();
    svunit_ut = new(name);
  endfunction

  // One hardware reset per simulation. All SVUnit cases share the running DUT.
  initial begin
    wb_rst_i = 1;
    reset_wb();
    miso_i = 0;
    repeat (2) @(posedge wb_clk_i);
    @(negedge wb_clk_i);
    wb_rst_i = 0;
    trace("STARTUP RESET released");
    startup_reset_done = 1;
  end

  initial forever #(CLK_PERIOD * 0.5) wb_clk_i <= ~wb_clk_i;

  task setup();
    svunit_ut.setup();
    wait (startup_reset_done);
  endtask

  task teardown();
    trace("TEST END");
    svunit_ut.teardown();
  endtask

  //===================================
  // Wishbone Bus Tasks
  //===================================
  // Release Wishbone request signals after an access.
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

      fork
        begin
          do @(posedge wb_clk_i); while (!wb_ack_o);
          trace($sformatf("WB READ %s addr=%08h data=%08h ACK=%b",
                          reg_name(adr_i), adr_i, wb_dat_o, wb_ack_o));
        end
        begin
          repeat (`MAX_CYCLES) @(posedge wb_clk_i);
          trace($sformatf("wb_read timed out at address 0x%h", adr_i));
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

      fork
        begin
          do @(posedge wb_clk_i); while (!wb_ack_o);
          trace($sformatf("WB WRITE %s addr=%08h data=%08h ACK=%b",
                          reg_name(adr_i), adr_i, dat_i, wb_ack_o));
        end
        begin
          repeat (`MAX_CYCLES) @(posedge wb_clk_i);
          trace($sformatf("wb_write timed out at address 0x%h", adr_i));
          `FAIL_IF_LOG(1, $sformatf("wb_write timed out at address 0x%h", adr_i))
        end
      join_any
      disable fork;

      reset_wb();

      if (verify && (adr_i != `SPI_DATA_R) && (adr_i != `SPI_IC_R)) begin
        wb_read(adr_i, reg_value);
        // GCLK accepts enable on write bit 0 and returns it on read bit 31.
        `FAIL_UNLESS_EQUAL(reg_value, ((adr_i == `SPI_GCLK_R) ? {dat_i[0], 31'b0} : dat_i));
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
    gclk_r_t gclk_reg;
    begin
      gclk_reg    = '0;
      gclk_reg.en = 1'b1;
      wb_write(`SPI_GCLK_R, {31'b0, gclk_reg.en}, 1'b1);
    end
  endtask

  task automatic spi_set_prescale(input [15:0] prescale_i);
    prescale_r_t pr_reg;
    begin
      pr_reg          = '0;
      pr_reg.prescale = prescale_i;
      wb_write(`SPI_PRESCALE_R, pr_reg, 1'b1);
    end
  endtask

  task automatic spi_set_enable(input bit enable_i);
    gclk_r_t gclk_reg;
    begin
      wb_read(`SPI_GCLK_R, gclk_reg);
      gclk_reg.en = enable_i;
      wb_write(`SPI_GCLK_R, {31'b0, gclk_reg.en}, 1'b1);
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
        default: `FAIL_IF_LOG(1, $sformatf("Unsupported frame size: %0d", frame_size_i))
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
    status_r_t status_reg;
    data_r_t   data_reg;
    bit        tx_ready;
    begin
      tx_ready = 1'b0;
      for (int i = 0; i < `MAX_CYCLES; i++) begin
        wb_read(`SPI_STATUS_R, status_reg);
        if (!status_reg.tx_full) begin
          tx_ready = 1'b1;
          break;
        end
      end
      if (!tx_ready) trace($sformatf("TIMEOUT waiting for TX ready STATUS=%08h", status_reg));
      `FAIL_UNLESS(tx_ready);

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
      if (!rx_ready) trace($sformatf("TIMEOUT waiting for RX ready STATUS=%08h", status_reg));
      `FAIL_UNLESS(rx_ready);

      wb_read(`SPI_DATA_R, data_reg);
      data_o = data_reg.data;
    end
  endtask

  task automatic spi_transmit(input [15:0] master_data, input [15:0] slave_data);
    reg [15:0] mosi_data;
    reg [15:0] miso_data;
    reg [15:0] mask;
    logic [15:0] expected_mosi, expected_rx;
    bit [15:0] mosi_diff, rx_diff;
    string comparison;
    realtime transfer_start;
    begin
      transfer_start = $realtime;
      transfer_id++;
      mask = (frame_size_select) ? 16'hFFFF : 16'h00FF;
      trace($sformatf("BEGIN mode=%0d bits=%0d lsb_first=%b master_tx=%04h target_tx=%04h",
                      mode, frame_size, bit_order_lsb, master_data & mask, slave_data & mask));

      fork
        spi_slave(slave_data & mask, mosi_data);
        spi_send_to_target(master_data & mask);
      join

      spi_read_target_msg(miso_data);

      expected_mosi = master_data & mask;
      expected_rx = slave_data & mask;
      // Each 1 marks a mismatching bit, including an unexpected X or Z.
      for (int i = 0; i < 16; i++) begin
        mosi_diff[i] = expected_mosi[i] !== mosi_data[i];
        rx_diff[i] = expected_rx[i] !== miso_data[i];
      end
      comparison = $sformatf("start=%0t checked=%0t mode=%0d transfer=%0d bits=%0d lsb_first=%b",
                             transfer_start, $realtime,
                             mode, transfer_id, frame_size, bit_order_lsb);
      comparison = {comparison, $sformatf(" MOSI expected=%04h actual=%04h diff=%04h",
                                          expected_mosi, mosi_data, mosi_diff)};
      comparison = {comparison, $sformatf(" RX expected=%04h actual=%04h diff=%04h",
                                          expected_rx, miso_data, rx_diff)};
      if (mosi_diff != 0 || rx_diff != 0) begin
        trace({"MISMATCH ", comparison});
        `FAIL_IF_LOG(1, $sformatf("SPI mismatch: %s", comparison))
      end else begin
        trace({"MATCH ", comparison});
      end
    end
  endtask

  //===================================
  // Test Sequences
  //===================================
  task check_reset_values();
    logic [31:0] reg_val;
    begin
      test_label = "reset_values";
      transfer_id = 0;
      trace("TEST START");

      wb_read(`SPI_CTRL_R, reg_val);
      `FAIL_UNLESS_EQUAL(reg_val, `SPI_CTRL_RESET);

      wb_read(`SPI_STATUS_R, reg_val);
      `FAIL_UNLESS_EQUAL(reg_val, `SPI_STATUS_RESET);

      wb_read(`SPI_PRESCALE_R, reg_val);
      `FAIL_UNLESS_EQUAL(reg_val, `SPI_PRESCALE_RESET);

      wb_read(`SPI_IM_R, reg_val);
      `FAIL_UNLESS_EQUAL(reg_val, `SPI_IM_RESET);

      wb_read(`SPI_RIS_R, reg_val);
      `FAIL_UNLESS_EQUAL(reg_val, `SPI_RIS_RESET);

      wb_read(`SPI_MIS_R, reg_val);
      `FAIL_UNLESS_EQUAL(reg_val, `SPI_MIS_RESET);

      wb_read(`SPI_GCLK_R, reg_val);
      `FAIL_UNLESS_EQUAL(reg_val, `SPI_GCLK_RESET);
    end
  endtask

  task config_test();
    begin
      spi_enable_clk();          // Enable GCLK before transfers
      spi_set_prescale(TEST_PRESCALE);
      spi_set_enable(1'b1);      // Engine enable maps to GCLK.en
      spi_set_order(1'b0);
      spi_set_frame_size(8);
      spi_set_mode(0);
    end
  endtask

  task automatic test_mode(input [1:0] mode_i);
    begin
      test_label = $sformatf("mode_%0d", mode_i);
      transfer_id = 0;
      trace("TEST START");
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
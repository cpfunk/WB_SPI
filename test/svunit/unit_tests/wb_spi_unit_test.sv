

// ============================================================================
// SPI Peripheral Register Offsets
// ============================================================================
`define SPI_CTRL_R           32'h00000000  // Core configuration: SPI mode, frame
                                            // size, bit order, CS control
`define SPI_STATUS_R         32'h00000004  // Live bus busy flag and TX/RX FIFO
                                            // status flags
`define SPI_DATA_R           32'h00000008  // Write pushes to TX FIFO (triggers
                                            // transfer); Read pops from RX FIFO
`define SPI_PR_R             32'h0000000C  // Prescale: clock divider setting SCLK
                                            // frequency relative to GCLK
`define SPI_GCLK_R           32'h00000010  // Gated Clock Enable (note: overlaps
                                            // 0x10 with IM in source table)
`define SPI_IM_R             32'h00000010  // Interrupt Mask (1 = enable, 0 = mask)
`define SPI_RIS_R            32'h00000014  // Raw Interrupt Status (unmasked
                                            // hardware flags)
`define SPI_MIS_R            32'h00000018  // Masked Interrupt Status (RIS & IM)
`define SPI_IC_R             32'h0000001C  // Interrupt Clear (write 1 to clear
                                            // sticky error flags)

// ============================================================================
// SPI_CTRL_R (0x00) - ctrl_r_t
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
// SPI_STATUS_R (0x04) - status_r_t (Reset: 32'h0000_000A)
// ============================================================================
`define SPI_STATUS_BUFFER    32'h00000020  // Buffer status flag (bit 5)
`define SPI_STATUS_RX_FULL   32'h00000010  // RX FIFO full (bit 4)
`define SPI_STATUS_RX_EMPTY  32'h00000008  // RX FIFO empty (bit 3, reset = 1)
`define SPI_STATUS_TX_FULL   32'h00000004  // TX FIFO full (bit 2)
`define SPI_STATUS_TX_EMPTY  32'h00000002  // TX FIFO empty (bit 1, reset = 1)
`define SPI_STATUS_BUSY      32'h00000001  // Module is performing an SPI transfer (bit 0)

// ============================================================================
// SPI_DATA_R (0x08) - data_r_t
// ============================================================================
`define SPI_DATA_M           32'h0000FFFF  // TX/RX Data [15:0] (write: push TX FIFO,
                                            // read: pull RX FIFO)
`define SPI_DATA_S           0

// ============================================================================
// SPI_PR_R (0x0C) - prescale_r_t (Reset: 32'h0000_0002)
// ============================================================================
`define SPI_PR_M             32'h0000FFFF  // SPI clock prescale divider [15:0]
`define SPI_PR_S             0

// ============================================================================
// SPI_IM_R (0x10) - im_r_t
// ============================================================================
`define SPI_IM_ENABLE        32'h80000000  // Global interrupt enable (bit 31)

// ============================================================================
// SPI_RIS_R (0x14) / SPI_MIS_R (0x18) / SPI_IC_R (0x1C) - ris_r_t / mis_r_t / ic_r_t
// ============================================================================
`define SPI_INT_RXNE         32'h80000000  // Receive buffer not empty / full (bit 31)
`define SPI_INT_TXE          32'h40000000  // Transmit buffer empty (bit 30)
`define SPI_INT_TXF          32'h20000000  // Transmit buffer full (bit 29)
`define SPI_INT_EOT          32'h10000000  // End of transmission (bit 28)

// ============================================================================
// SPI_GCLK_R (0x10) - gclk_r_t
// ============================================================================
`define SPI_GCLK_ENABLE      32'h80000000  // Gated clock enable (bit 31: 1 = enabled,
                                            // 0 = gated)

// Generates an unsigned 16-bit random value (0x0000 to 0xFFFF)
`define RAND16 (16'($urandom()))

`define MAX_CYCLES 16'hFFFF

`define MAX_FRAME_SIZE 16

// Macro for waiting for positive edge. Makes sure that the unit test doesn't get stuck in an infinite loop.
// Note: fork spawns many threads,
// join_any means that the fork will end if any one ends 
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
        repeat (`MAX_CYCLES) @(negedge (CLK)); \
        `FAIL_IF_LOG(1, $sformatf("Timed out after %0d cycles waiting for posedge of %s", (`MAX_CYCLES), `"SIG`")) \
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
  // This is the UUT that we're 
  // running the Unit Tests on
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
  // Build
  //===================================
  function void build();
    svunit_ut = new(name);
  endfunction

    task init();
        wb_clk_i  = 0;
        wb_rst_i  = 0;
        wb_adr_i  = 0;
        wb_dat_i  = 0;
        wb_sel_i  = 0;
        wb_cyc_i  = 0;
        wb_stb_i  = 0;
        wb_we_i   = 0;
    endtask

  //===================================
  // Setup for running the Unit Tests
  //===================================
    initial forever #(CLK_PERIOD*0.5) wb_clk_i <= ~wb_clk_i; // Clock tick

  task setup();
    svunit_ut.setup();
    /* Place Setup Code Here */
    init();
  endtask


  //===================================
  // Here we deconstruct anything we 
  // need after running the Unit Tests
  //===================================
  task teardown();
    svunit_ut.teardown();
    /* Place Teardown Code Here */

  endtask

  //===================================
  // Wishbone tasks
  //===================================

  task automatic reset();
      #(CLK_PERIOD*0.5);
      wb_rst_i = 1;
      #(CLK_PERIOD);
      wb_rst_i = 0;
      #(CLK_PERIOD*0.25);
  endtask
  
    task automatic reset_wb();
    begin
        #(CLK_PERIOD);
        wb_adr_i    = 0;
        wb_dat_i    = 0;
        wb_sel_i    = 0;
        wb_cyc_i    = 0;
        wb_stb_i    = 0;
        wb_we_i     = 0;
    end
    endtask

    task wb_read(
        input       [31:0]  adr_i,
        output reg  [31:0]  dat_o
    );
        integer i;
    begin
        wb_adr_i    = adr_i;
        wb_dat_i    = dat_o;
        wb_sel_i    = 4'b1111;
        wb_cyc_i    = 1;
        wb_stb_i    = 1;
        wb_we_i     = 0;

        // wait for ack signal
        `WAIT_POSEDGE_TIMEOUT(wb_ack_o, wb_clk_i);

        `INFO($sformatf("wb_ack_o signal asserted (wb_ack_o == %d).", wb_ack_o));

        // read data
        dat_o = wb_dat_o;
        reset_wb();
    end
    endtask

    task wb_write(
        input [31:0]    adr_i,
        input [31:0]    dat_i,
    );
        logic [31:0]   reg_value;
    begin
        `INFO($sformatf("Attempting to write 0x%h to WB address 0x%h.", dat_i, adr_i));
        wb_adr_i    = adr_i;
        wb_dat_i    = dat_i;
        wb_sel_i    = 4'b1111;
        wb_cyc_i    = 1;
        wb_stb_i    = 1;
        wb_we_i     = 1;
        #(CLK_PERIOD);
        // read data to confirm successful write
        wb_read(adr_i, reg_value, 0);
        `INFO($sformatf("Read from WB register 0x%h returned: 0x%h", adr_i, reg_value));
        `FAIL_UNLESS_EQUAL(reg_value, dat_i);
        reset_wb();
    end
    endtask

    //===================================
    // SPI tasks
    //===================================

    reg  [1:0]  mode;
    reg         frame_size_select;
    reg         order               = dut.csr.order;
    wire [4:0]  frame_size         = (frame_size_select) ? 4'd16 : 4'd8;

    task spi_enable_clk();
        wb_write(`SPI_GCLK_R, `SPI_GCLK_ENABLE, 1); // enable clock to SPI module
    endtask

    task spi_slave(input [15:0] data_i, output reg [15:0] data_o);
        reg         start;
        reg         done;
        reg [3:0]   i;
        reg [32:0]  bit_mask;
        begin
            data_o = 0;
            done = 0;
            start = 1;
            i = (order) ? 0 : frame_size-1;
            bit_mask = (frame_size_sel_i) ? 32'h0000FFFF : 32'h000000FF;
            
            // wait until cs is pulled low
            `WAIT_NEGEDGE_TIMEOUT(cs_o, wb_clk_i);
            
            while (!done) begin
                case (mode)
                    0: begin // sample on sclk rising
                        if (!start) begin
                            `WAIT_NEGEDGE_TIMEOUT(sclk_o, wb_clk_i);
                        end

                        miso_i = data_i[i];

                        `WAIT_POSEDGE_TIMEOUT(sclk_o, wb_clk_i);
                        data_o[i] = mosi_o;
                    end
                    1: begin // sample on sclk falling
                        `WAIT_POSEDGE_TIMEOUT(sclk_o, wb_clk_i);
                        miso_i = data_i[i];

                        `WAIT_NEGEDGE_TIMEOUT(sclk_o, wb_clk_i);
                        data_o[i] = mosi_o;
                    end
                    2: begin // sample on sclk falling
                        `WAIT_POSEDGE_TIMEOUT(sclk_o, wb_clk_i);
                        miso_i = data_i[i];

                        `WAIT_NEGEDGE_TIMEOUT(sclk_o, wb_clk_i);
                        data_o[i] = mosi_o;
                    end
                    default: begin // sample on sclk rising
                        if (!start) begin
                            `WAIT_NEGEDGE_TIMEOUT(sclk_o, wb_clk_i);
                        end

                        miso_i = send_data_i[i];

                        `WAIT_POSEDGE_TIMEOUT(sclk_o, wb_clk_i);
                        data_o[i] = mosi_o;
                    end
                endcase

                start = 0; // deassert start after first byte is sent

                if ((order && (i != `MAX_FRAME_SIZE)) || (!order && (i != 0))) begin
                    i = (order) ? i + 1 : i - 1;
                end
                else begin
                    done = 1;
                end
            end

            // wait until cs is pulled high
            `WAIT_POSEDGE_TIMEOUT(cs_o, wb_clk_i);

            data_o &= bit_mask;
        end
    endtask

    task automatic spi_set_mode(input [1:0] mode_i);
    reg [31:0] ctrl_r_data;
    reg [31:0] slected_mode;
    begin
        
        case (mode_i)
            0: slected_mode = `SPI_CTRL_MODE_0;
            1: slected_mode = `SPI_CTRL_MODE_1;
            2: slected_mode = `SPI_CTRL_MODE_2;
            3: slected_mode = `SPI_CTRL_MODE_3;
        endcase
        
        wb_read(`SPI_CTRL_R, ctrl_r_data);
        ctrl_r_data |= slected_mode;
        wb_write(`SPI_CTRL_R, ctrl_r_data);
        mode = mode_i;
    end
    endtask

    task automatic spi_set_frame_size(input [4:0] frame_size_i);
    reg [31:0] ctrl_r_data;
    begin
        wb_read(`SPI_CTRL_R, ctrl_r_data);

        case (frame_size_i)
            8: begin
                ctrl_r_data &= ~(`SPI_CTRL_FRAME_16);
                frame_size_select = 0;
            end
            16: begin
                ctrl_r_data |= `SPI_CTRL_FRAME_16;
                frame_size_select = 1;
            end
        endcase

        wb_write(`SPI_CTRL_R, ctrl_r_data);
    end
    endtask

    task automatic spi_send_to_target(input [31:0] data_i);
    logic [31:0]    status_r_data;
    logic           busy;
    begin
        status_r_data = 0;
        busy = 1;

        // make sure the target isn't busy before transmitting
        for (int i = 0; i < `MAX_CYCLES; i++) begin
            wb_read(`SPI_STATUS_R, status_r_data);
            
            if (status_r_data && `SPI_STATUS_TX_FULL == 0) break;
        end

        wb_write(`SPI_DATA_R, data_i);
    end    
    endtask //automatic

    task automatic spi_read_target_msg(output reg [31:0] data_o);
        
        for (int i = 0; i < `MAX_CYCLES; i++) begin
            wb_read(`SPI_STATUS_R, status_r_data);
            
            if (status_r_data && `SPI_STATUS_RX_EMPTY != 1) break;
        end
        
        wb_read(`SPI_DATA_R, data_o);
        
    endtask

    task automatic spi_transmit(input [31:0] master_data, input [31:0] slave_data);
    reg [31:0] mosi_data;
    reg [31:0] miso_data;
    begin
        spi_send_to_target(master_data);
        spi_slave(slave_data, mosi_data);
        spi_read_target_msg(miso_data);

        // compare the data and see if the recieved data is the same as the sent data

        // make sure rx works
        `FAIL_UNLESS_EQUAL(master_data, mosi_data);
        
        // make sure tx works
        `FAIL_UNLESS_EQUAL(slave_data,  miso_data);
    end
    endtask //automatic
 
    //===================================
    // Test tasks
    //===================================

    task config_test();
    begin
        reset();
        spi_enable_clk();
        spi_set_frame_size(8);
        spi_set_mode(0);
    end
    endtask

    task automatic test_mode(input [1:0] mode_i);

        config_test();
        spi_set_mode(0);

        // test in 8-bit mode
        spi_set_frame_size(8);

        for (int i = 0; i < NUM_TESTS; i++) begin
            spi_transmit(.master_data(`RAND16), .slave_data(`RAND16));
            spi_read_slave_message()
        end

        // test 16-bit mode
        spi_set_frame_size(16);

        for (int i = 0; i < NUM_TESTS; i++) begin
            spi_transmit(.master_data(`RAND16), .slave_data(`RAND16));
        end
    endtask

  //===================================
  // All tests are defined between the
  // SVUNIT_TESTS_BEGIN/END macros
  //
  // Each individual test must be
  // defined between `SVTEST(_NAME_)
  // `SVTEST_END
  //
  // i.e.
  //   `SVTEST(mytest)
  //     <test code>
  //   `SVTEST_END
  //===================================
  `SVUNIT_TESTS_BEGIN

    `SVTEST(test_mode_0)
        test_mode(0);
    `SVTEST_END
        
    `SVTEST(test_mode_1)
        test_mode(1);
    `SVTEST_END
        
    `SVTEST(test_mode_2)
        test_mode(2);
    `SVTEST_END
        
    `SVTEST(test_mode_3)
        test_mode(3);
    `SVTEST_END

  `SVUNIT_TESTS_END

endmodule
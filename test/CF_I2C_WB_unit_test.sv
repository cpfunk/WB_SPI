`include "svunit_defines.svh"

//===================================
// REG CONSTANTS
//===================================

// Adapted from I2C.h

`define I2C_STATUS_R         32'h00000000  // Status
`define I2C_COMMAND_R        32'h00000004  // Command
`define I2C_DATA_R           32'h00000008  // Data
`define I2C_PR_R             32'h0000000C  // Prescale
`define I2C_IM_R             32'h0000FF00  // Interrupt Mask
`define I2C_MIS_R            32'h0000FF04  // Masked Interrupt Status
`define I2C_RIS_R            32'h0000FF08  // Raw Interrupt Status
`define I2C_IC_R             32'h0000FF0C  // Interrupt Clear
`define I2C_GCLK_R           32'h0000FF10  // Gated Clock Enable

`define I2C_STATUS_RD_FULL   32'h00008000  // Read data FIFO full
`define I2C_STATUS_RD_EMPTY  32'h00004000  // Read data FIFO empty
`define I2C_STATUS_WR_OVF    32'h00002000  // Write data FIFO overflow
                                            // (write 1 to clear)
`define I2C_STATUS_WR_FULL   32'h00001000  // Write data FIFO full
`define I2C_STATUS_WR_EMPTY  32'h00000800  // Write data FIFO empty
`define I2C_STATUS_CMD_OVF   32'h00000400  // Command FIFO overflow
                                            // (write 1 to clear)
`define I2C_STATUS_CMD_FULL  32'h00000200  // Command FIFO full
`define I2C_STATUS_CMD_EMPTY 32'h00000100  // Command FIFO empty
`define I2C_STATUS_MISS_ACK  32'h00000008  // Slave ACK not seen
                                            // (write 1 to clear)
`define I2C_STATUS_BUS_ACT   32'h00000004  // Bus is active
`define I2C_STATUS_BUS_CONT  32'h00000002  // Module has control of active bus
`define I2C_STATUS_BUSY      32'h00000001  // Module is performing an I2C
                                            // operation
`define I2C_COMMAND_STOP     32'h00001000  // Issue I2C stop
`define I2C_COMMAND_WR_M     32'h00000800  // Block write (write multiple)
`define I2C_COMMAND_WRITE    32'h00000400  // Start write
`define I2C_COMMAND_READ     32'h00000200  // Start read
`define I2C_COMMAND_START    32'h00000100  // Issue I2C start
`define I2C_COMMAND_ADDR_M   32'h0000007F  // I2C Address for Command
`define I2C_COMMAND_ADDR_S   0

`define I2C_DATA_LAST        32'h00000200  // Last byte of block write
`define I2C_DATA_VALID       32'h00000100  // Read data is valid
`define I2C_DATA_M           32'h000000FF  // I2C Data (write: push to write
                                            // FIFO, read: pull from read FIFO)
`define I2C_DATA_S           0

`define I2C_GCLK_ENABLE      32'h00000001  // Gated clock enable


// file paths
`include "../svunit/svunit_base/svunit_defines.svh"
`include "../../../rtl/CF_IP/CF_I2C/hdl/rtl/bus_wrappers/CF_I2C_WB.v"
`include "../../../rtl/CF_IP/CF_IP_UTIL/hdl/cf_util_lib.v"
`include "../../../rtl/CF_IP/CF_I2C/hdl/rtl/i2c_master_wbs_16.v"
`include "../../../rtl/CF_IP/CF_I2C/hdl/rtl/axis_fifo.v"
`include "../../../rtl/CF_IP/CF_I2C/hdl/rtl/i2c_master.v"

module CF_I2C_WB_unit_test;
  import svunit_pkg::svunit_testcase;

  string name = "CF_I2C_WB_ut";
  svunit_testcase svunit_ut;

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

    // I2C interface
    wire        scl_o;
    wire        scl_i = scl_o;
    wire        scl_oen_o;
    wire        sda_o;
    reg         slave_data;
    wire        sda_i = sda_o & slave_data;
    wire        sda_oen_o;

    reg         read_test_running;

    parameter CLK_PERIOD = 25;

  //===================================
  // This is the UUT that we're 
  // running the Unit Tests on
  //===================================
  CF_I2C_WB #(
        .DEFAULT_PRESCALE(1),
        .FIXED_PRESCALE(0),
        .CMD_FIFO(1),
        .CMD_FIFO_DEPTH(16),
        .WRITE_FIFO(1),
        .WRITE_FIFO_DEPTH(16),
        .READ_FIFO(1),
        .READ_FIFO_DEPTH(16)
    ) my_CF_I2C_WB (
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
        .scl_i(scl_i),
        .scl_o(scl_o),
        .scl_oen_o(scl_oen_o),
        .sda_i(sda_i),
        .sda_o(sda_o),
        .sda_oen_o(sda_oen_o)
    );


  //===================================
  // Build
  //===================================
  function void build();
    svunit_ut = new(name);
  endfunction

    task init();
        read_test_running = 0; // FIXME
        slave_data = 1;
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
  // Utility tasks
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
        output reg  [31:0]  dat_o,
        input               silent
    );
        integer i;
    begin
        wb_adr_i    = adr_i;
        wb_dat_i    = dat_o;
        wb_sel_i    = 4'b1111;
        wb_cyc_i    = 1;
        wb_stb_i    = 1;
        wb_we_i     = 0;
        #(CLK_PERIOD);
        for (i = 0; i < 10001 && wb_ack_o != 1; i = i + 1) begin

            // wait for ack bit
            #(CLK_PERIOD*0.25)

            if (i == 10000) begin
                `ERROR("wb_read timed out! Failed to recieve ack!");
                `FAIL_IF(1);
            end
        end
        if (silent == 0) begin
            `INFO($sformatf("wb_ack_o signal asserted (wb_ack_o == %d).", wb_ack_o));
        end

        // read data
        dat_o = wb_dat_o;
        reset_wb();
        end
    endtask

    task wb_write(
        input [31:0]    adr_i,
        input [31:0]    dat_i,
        input           check_write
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
        if(check_write == 1) begin
            wb_read(adr_i, reg_value, 0);
            `INFO($sformatf("Read from WB register 0x%h returned: 0x%h", adr_i, reg_value));
            `FAIL_UNLESS_EQUAL(reg_value, dat_i);
        end
        reset_wb();
    end
    endtask

    task init_i2c();
    begin
        wb_write(`I2C_GCLK_R, `I2C_GCLK_ENABLE, 1); // enable clock to I2C module
    end
    endtask

    task automatic set_slave_addr(
        input [6:0] i_addr
    );
    logic [31:0] command_r;
    begin
        wb_read(`I2C_COMMAND_R, command_r, 0);
        wb_write(`I2C_COMMAND_R, (command_r & 7'h0) | i_addr, 1);
    end
    endtask

    task automatic write_to_slave_i2c(
        input [7:0] dat_i
    );
    integer i;
    logic [31:0] status_r;
    logic [31:0] data_r;
    logic [31:0] command_r;
    begin
        for (i = 0; i < 10001; i = i + 1) begin

            // make sure status reg is not buisy
            wb_read(`I2C_STATUS_R, status_r, .silent(1));
            if (status_r & `I2C_STATUS_BUSY == 0) begin
                `INFO($sformatf("I2C_STATUS_R busy deasserted (busy == %d).", status_r & `I2C_STATUS_BUSY));
                break;
            end

            #(CLK_PERIOD*0.25);
            
            if (i == 10000) begin
                `ERROR("write_to_slave_i2c timed out! I2C_STATUS_R busy signal never deasserted!");
            end
        end
    end
    wb_read(`I2C_DATA_R, data_r, .silent(0));
    wb_write(`I2C_DATA_R, (data_r & 8'h00) | dat_i, 0);
    wb_read(`I2C_COMMAND_R, command_r, .silent(0));
    wb_write(`I2C_COMMAND_R, command_r | `I2C_COMMAND_WRITE | `I2C_COMMAND_START | `I2C_COMMAND_STOP, 0); // start transmission
    
    endtask

    task automatic read_written_to_slave_i2c(
        output reg [6:0] slave_addr,
        output reg [7:0] recieved_byte
    );
    integer i;
    integer j;
    integer bit_number;
    begin
        // detect start condition
        @(negedge sda_o) begin
            if (sda_o == 0 & scl_o == 1) begin
                `INFO("I2C transmission frame start detected.");
            end
            else begin
                `ERROR("No valid I2C transmission frame start detected.");
                `FAIL_IF(1);
            end
        end
        
        // get data from 
        for(i = 6; i >= 0; i--) begin
            // wait for next posedge of 
            @(posedge scl_o);

            // get bit
            slave_addr[i] = sda_o;
        end
        
        `INFO($sformatf("Slave addressed: 0x%h", slave_addr));
        
        // wait for R/W posedge 
        @(posedge scl_o);
        // pritnt R/W bit
        `INFO($sformatf("Read/Write bit sent: %s", (sda_o == 1) ? "R": "W"));
        
        // send ack 
        @(negedge scl_o);
        slave_data = 0; // set low to ack
        @(negedge scl_o);
        slave_data = 1;
        `INFO("Ack sent.");

        // get data bits
        for(i = 7; i >= 0; i--) begin
            // get bit
            @(posedge scl_o);
            recieved_byte[i] = sda_o;
        end

        `INFO($sformatf("Data recieved: 0x%h", recieved_byte));
        // send end ack
        @(negedge scl_o);
        slave_data = 0;
        @(negedge scl_o);
        slave_data = 1;
        
        @(posedge sda_o);
        // detect stop condition
        if (sda_o == 1 & scl_o == 1) begin
            `INFO("I2C transmission frame stop detected.");
        end
        else begin
            `ERROR("No valid I2C transmission frame stop detected.");
            `FAIL_IF(1);
        end
    end
    endtask

    task automatic read_from_slave_i2c(
        input [7:0] dat_i
    );
    integer i;
    logic [31:0] status_r;
    logic [31:0] data_r;
    logic [31:0] command_r;
    begin
        for (i = 0; i < 10001; i = i + 1) begin

            // make sure status reg is not buisy
            wb_read(`I2C_STATUS_R, status_r, .silent(1));
            if (status_r & `I2C_STATUS_BUSY == 0) begin
                `INFO($sformatf("I2C_STATUS_R busy deasserted (busy == %d).", status_r & `I2C_STATUS_BUSY));
                break;
            end

            #(CLK_PERIOD);
            
            if (i == 10000000) begin
                `ERROR("read_from_slave_i2c timed out! I2C_STATUS_R busy signal never deasserted!");
            end
        end
    wb_read(`I2C_COMMAND_R, command_r, .silent(0));
    wb_write(`I2C_COMMAND_R, command_r | `I2C_COMMAND_READ, 0); // start transmission
    end
    endtask

    task automatic send_from_slave_i2c(
        output reg [6:0] slave_addr,
        input      [7:0] sent_byte
    );
    integer i;
    integer j;
    integer bit_number;
    integer read = 0;
    begin
        // detect start condition
        @(negedge sda_o) begin
            if (sda_o == 0 & scl_o == 1) begin
                `INFO("I2C transmission frame start detected.");
            end
            else begin
                `ERROR("No valid I2C transmission frame start detected.");
                `FAIL_IF(1);
            end
        end;

        // get slave address
        for(i = 6; i > -1; i = i - 1) begin
            // wait for next posedge of 
            @(posedge scl_o);

            // get bit
            slave_addr[i] = sda_o;
        end
        
        `INFO($sformatf("Slave addressed: 0x%h", slave_addr));
        
        // wait for R/W posedge 
        @(posedge scl_o);
        // pritnt R/W bit
        `INFO($sformatf("Read/Write bit sent: %s", (sda_o == 1) ? "R": "W"));
        read = sda_o;
        
        // send ack
        @(posedge scl_o);
        slave_data = 0;
        @(posedge scl_o);
        slave_data = 1;
        `INFO("Ack sent.");
        if (read == 1) begin
            // send data bits
            for(i = 6; i > -1; i = i - 1) begin
                // send data bit
                slave_data  = sent_byte[i];
                @(posedge scl_o);
            end
            `INFO($sformatf("Data sent: 0x%h", sent_byte));
        end
    end
    endtask

    // FIXME
    integer edge_count = 0;
    always @(posedge scl_o) begin
        if (read_test_running) begin
            edge_count = edge_count + 1;
            `INFO($sformatf("number of read posedges: %d", edge_count));
        end
    end

    task automatic read_recieved_from_slave_i2c(
        output reg [7:0] recieved_byte
    );
    integer i;
    integer status_r;
    integer data_r;
    begin
        for (i = 0; i < 10001; i = i + 1) begin

            // make sure status reg is not buisy
            wb_read(`I2C_STATUS_R, status_r, .silent(1));
            if (status_r & `I2C_STATUS_BUSY == 0) begin
                `INFO($sformatf("I2C_STATUS_R busy deasserted (busy == %d).", status_r & `I2C_STATUS_BUSY));
                break;
            end

            #(CLK_PERIOD);
            
            if (i == 10000000) begin
                `ERROR("read_recieved_from_slave_i2c timed out! I2C_STATUS_R busy signal never deasserted!");
            end
        end
    wb_read(`I2C_DATA_R, data_r, .silent(0));
    recieved_byte = data_r[7:0];
    end
    endtask

    //===================================
    // Test tasks
    //===================================

    task config_test();
    begin
        reset();
        init_i2c();
    end
    endtask

    task automatic send_test(input [6:0] slave_addr, input [7:0] sent_byte);
    logic [7:0] recieved_addr;
    logic [7:0] recieved_byte;
    begin
        config_test();
        set_slave_addr(slave_addr);
        write_to_slave_i2c(sent_byte);
        read_written_to_slave_i2c(recieved_addr, recieved_byte);
        `FAIL_UNLESS_EQUAL(slave_addr, recieved_addr);
        `FAIL_UNLESS_EQUAL(sent_byte, recieved_byte);
    end
    endtask

    task automatic read_test(input [6:0] slave_addr, input [7:0] sent_byte);
    logic [7:0] recieved_addr;
    logic [7:0] recieved_byte;
    begin
        config_test();
        set_slave_addr(slave_addr);
        read_from_slave_i2c(sent_byte);
        send_from_slave_i2c(recieved_addr, sent_byte);
        read_recieved_from_slave_i2c(recieved_byte);
        `FAIL_UNLESS_EQUAL(slave_addr, recieved_addr);
        `FAIL_UNLESS_EQUAL(sent_byte, recieved_byte);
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

    `SVTEST(test_write)
        config_test();
        send_test(7'h3F, 8'h81);
        send_test(7'h41, 8'h00);
        send_test(7'h00, 8'hFF);
        send_test(7'h12, 8'h53);
    `SVTEST_END

    // FIXME: test_read does not work yet
    // `SVTEST(test_read)
    //     read_test_running = 1; // FIXME
    //     config_test();
    //     read_test(7'h3F, 8'h81);
    //     read_test(7'h41, 8'h00);
    //     read_test(7'h00, 8'hFF);
    //     read_test(7'h12, 8'h53);
    // `SVTEST_END

  `SVUNIT_TESTS_END

endmodule
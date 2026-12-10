`timescale 1ns/1ns

`define CLK_PERIOD 20
`define RAND8 ((16'($urandom())) & 16'h00FF)
`define RAND16 (16'($urandom()))

module shift_reg_tb;

    integer i;
  
    reg         clk_i;
    reg         rst_i;
    reg         frame_size_sel_i;
    reg         order_i;
    reg         load_i;
    reg         read_i;
    reg         shift_out_i;
    reg         shift_in_i;
    reg  [15:0] data_i;
    reg         rx_i;
    reg         enable_slave;
    reg [7:0]   slave_data;

    reg  [15:0] shift_data;
    
    wire [15:0] data_o;
    wire        busy_o;
    wire        tx_full_o;
    wire        rx_full_o;
    wire        empty_o;
    wire        tx_o;

    always #10 clk_i = ~clk_i;

    // reset the design
    initial begin
      // reset the design
      rst_i               = 0;
      #5;
      rst_i               = 1;
      #`CLK_PERIOD;
      rst_i               = 0;
    end

    task setup();
    begin
      slave_data          = (frame_size_sel_i) ? `RAND16 : `RAND8;
      clk_i               = 0;
      frame_size_sel_i    = 1; // 8-bit mode
      order_i             = 0;
      load_i              = 0;
      read_i              = 0;
      shift_out_i         = 0;
      shift_in_i          = 0;
      data_i              = 0;
    end
    endtask

    task shift(input integer n);
    begin
      for (i = 0; i < n; i++) begin
        shift_out_i = 1;
        shift_in_i  = 0;
        #`CLK_PERIOD;
        shift_out_i = 0;
        shift_in_i  = 0;
        #`CLK_PERIOD;
        shift_out_i = 0;
        shift_in_i  = 1;
        #`CLK_PERIOD;
        shift_out_i = 0;
        shift_in_i  = 0;
        #`CLK_PERIOD;
      end
    end
    endtask

    task unload_shift_reg(output reg [31:0] data); begin
      #`CLK_PERIOD;
      if (rx_full_o == 0) begin
        $error("rx_full_o NOT ASSERTED! (rx_full_o = %d)", rx_full_o);  
      end
      data = data_o;
      read_i = 1;
      $display("Value read from shift reg = %h", data);
      #`CLK_PERIOD;
      read_i = 0;
    end
    endtask

    task wait_cycles(input integer n);
    begin
      for (i = 0; i < n; i++) begin
        #`CLK_PERIOD;
      end
    end
    endtask

    // test tasks
    initial begin
      #5;
      setup();
      #`CLK_PERIOD;
      
      // load shift reg
      data_i = (frame_size_sel_i) ? `RAND16 : `RAND8;
      load_i = '1;
      #`CLK_PERIOD;
      data_i = '0;
      load_i = '0;

      shift(17);
      unload_shift_reg(shift_data);
      wait_cycles(10);
      $stop;
    end

    // mini spi data shifter for simulating MISO data
    reg [2:0] n;
    always @(posedge shift_in_i) begin
      if (enable_slave) begin
        rx_i  <= slave_data[n];
        n     <= (order_i) ? n + 1 : n - 1;
      end
      else begin
        rx_i  <= 0;
        n     <= (order_i) ? 0 : 7;
      end
    end

    shift_reg #(
      .DATA_WIDTH(16)
    ) dut (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .en_i(1),                               // enable for clock gating
      .frame_size_sel_i(frame_size_sel_i),    // 1 --> 16-bit; 0 --> 8-bit (default to 8-bit)
      .order_i(order_i),                      // assert to start transmitting least significat bit first
      .load_i(load_i),        
      .read_i(read_i),                        // you need to assert the read signal when reading, otherwise the empty_o signal will not deassert
      .shift_out_i(shift_out_i),              // when shift_i is asserted, one bit is shifted out
      .shift_in_i(shift_in_i),                // when shift_i is asserted, one bit is shifted in
      .data_i(data_i),                        // 16-bit data input
      .data_o(data_o),                        // 16-bit data output
      .busy_o(busy_o),                        // indicates that bits are currently being shifted in/out
      .tx_full_o(tx_full_o),
      .rx_full_o(rx_full_o),
      .empty_o(empty_o),
      .rx_i(rx_i),
      .tx_o(tx_o)
    );

endmodule

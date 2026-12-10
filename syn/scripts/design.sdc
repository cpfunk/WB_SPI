set sdc_version 1.4

# Wishbone clock
create_clock -name wb_clk -period 1000 -waveform {0 500} \
    [get_ports wb_clk_i]

# Wishbone inputs, synchronous reset, and external end-of-transfer input
set_input_delay 0.001 -max -clock wb_clk \
    [get_ports {wb_rst_i wbs_cyc_i wbs_stb_i wbs_we_i wbs_sel_i* wbs_adr_i* wbs_dat_i* eot}]

# Wishbone read data, acknowledge, and interrupt
set_output_delay 0.001 -max -clock wb_clk \
    [get_ports {wbs_dat_o* wbs_ack_o irq_o}]

# SPI pins: provisional system-clock budgets for the first synthesis run
set_input_delay 0.001 -max -clock wb_clk [get_ports miso_i]
set_output_delay 0.001 -max -clock wb_clk [get_ports {sclk_o cs_o mosi_o}]

# this constraint is to insert special cells along with flipflop to enable clock gating which is useful in saving dynamic power
set_attribute lp_insert_clock_gating true

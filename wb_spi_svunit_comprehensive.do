dataset close -all

dataset open ./test/svunit/unit_tests/vsim.wlf vsim

view wave

add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/csr/wb_we_i
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/csr/wb_stb_i
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/csr/wb_sel_i
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/csr/wb_rst_i
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/csr/wb_dat_o
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/csr/wb_dat_i
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/csr/wb_cyc_i
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/csr/wb_clk_i
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/csr/wb_adr_i
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/csr/wb_ack_o
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/csr/tx_fifo_push_o
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/csr/rx_fifo_pop_o
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/spi_controller/sclk_o
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/spi_controller/mosi_o
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/spi_controller/miso_i
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/spi_controller/cs_o
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/spi_controller/shift_reg/order_i
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/spi_controller/shift_reg/frame_size
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/spi_controller/shift_reg/rx_full_o
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/spi_controller/prescale
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/spi_controller/clk_en
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/spi_controller/shift_reg/shift_ptr
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/spi_controller/shift_reg/read_i
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/spi_controller/shift_reg/load_i
add wave -noupdate /testrunner/__ts/wb_spi_comprehensive_ut/dut/spi_controller/shift_reg/state
TreeUpdate [SetDefaultTree]
quietly wave cursor active 1
configure wave -namecolwidth 150
configure wave -valuecolwidth 100
configure wave -justifyvalue left
configure wave -signalnamewidth 1
configure wave -snapdistance 10
configure wave -datasetprefix 0
configure wave -rowmargin 4
configure wave -childrowmargin 2
configure wave -gridoffset 0
configure wave -gridperiod 1
configure wave -griddelta 40
configure wave -timeline 0
configure wave -timelineunits us
update

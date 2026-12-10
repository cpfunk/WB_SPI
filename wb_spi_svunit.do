onerror {resume}
quietly set dataset_list [list vsim13 vsim12 vsim11 vsim10 vsim9 vsim8 vsim7 vsim6 vsim5 vsim4 vsim3 vsim2 vsim1 vsim]
if {[catch {datasetcheck $dataset_list}]} {abort}
quietly WaveActivateNextPane {} 0
add wave -noupdate /testrunner/__ts/wb_spi_ut/dut/csr/wb_we_i
add wave -noupdate /testrunner/__ts/wb_spi_ut/dut/csr/wb_stb_i
add wave -noupdate /testrunner/__ts/wb_spi_ut/dut/csr/wb_sel_i
add wave -noupdate /testrunner/__ts/wb_spi_ut/dut/csr/wb_rst_i
add wave -noupdate /testrunner/__ts/wb_spi_ut/dut/csr/wb_dat_o
add wave -noupdate /testrunner/__ts/wb_spi_ut/dut/csr/wb_dat_i
add wave -noupdate /testrunner/__ts/wb_spi_ut/dut/csr/wb_cyc_i
add wave -noupdate /testrunner/__ts/wb_spi_ut/dut/csr/wb_clk_i
add wave -noupdate /testrunner/__ts/wb_spi_ut/dut/csr/wb_adr_i
add wave -noupdate /testrunner/__ts/wb_spi_ut/dut/csr/wb_ack_o
add wave -noupdate /testrunner/__ts/wb_spi_ut/dut/csr/tx_fifo_push_o
add wave -noupdate /testrunner/__ts/wb_spi_ut/dut/csr/rx_fifo_pop_o
TreeUpdate [SetDefaultTree]
WaveRestoreCursors {{Cursor 1} {1898 ns} 0}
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
WaveRestoreZoom {1857 ns} {1957 ns}

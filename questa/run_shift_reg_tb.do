vsim -voptargs="+acc" work.shift_reg_tb

log -r /*
run -all

onerror {resume}
quietly WaveActivateNextPane {} 0
add wave -noupdate /shift_reg_tb/tx_o
add wave -noupdate /shift_reg_tb/tx_full_o
add wave -noupdate /shift_reg_tb/shift_out_i
add wave -noupdate /shift_reg_tb/shift_in_i
add wave -noupdate /shift_reg_tb/shift_data
add wave -noupdate /shift_reg_tb/rx_i
add wave -noupdate /shift_reg_tb/rx_full_o
add wave -noupdate /shift_reg_tb/rst_i
add wave -noupdate /shift_reg_tb/read_i
add wave -noupdate /shift_reg_tb/order_i
add wave -noupdate /shift_reg_tb/load_i
add wave -noupdate /shift_reg_tb/frame_size_sel_i
add wave -noupdate /shift_reg_tb/empty_o
add wave -noupdate /shift_reg_tb/data_o
add wave -noupdate /shift_reg_tb/data_i
add wave -noupdate /shift_reg_tb/clk_i
add wave -noupdate /shift_reg_tb/busy_o
add wave -position insertpoint  \
sim:/shift_reg_tb/dut/shift_ptr

TreeUpdate [SetDefaultTree]
WaveRestoreCursors {{Cursor 1} {0 ns} 0}
quietly wave cursor active 0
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
WaveRestoreZoom {0 ns} {1 us}

# load -sv2008 ../rtl/wb_spi.sv
# load -sv2008 ../rtl/spi_wb_config_reg.sv
# load -sv2008 ../rtl/fifo.sv
# load -sv2008 ../rtl/shift_reg.sv
# load -sv2008 ../rtl/spi_master_sm.sv
# load -sv2008 ../rtl/spi_types.sv

set_attribute init_hdl_search_path {../rtl} /
read_hdl -sv ../rtl/wb_spi.sv


# read_hdl -language systemverilog {pkg.sv ../rtl/wb_spi.sv}
## I would strongly suggest you to understand this file, then you can modify it easily after understanding what each command does according to your needs!


## This sets the name of the directory in which area/timing/power reports 
## and synthesized (mapped) netlists are stored.
set OUTPUT_DIR ./run_dir
if { ![file exists ${OUTPUT_DIR}] }  { sh mkdir ${OUTPUT_DIR} }


#### Step 1 ####
## This tells the compiler where to look for the libraries
set_attribute lib_search_path ../libdir

## This defines the libraries to use
set_attribute library {tcbn65gpluswc.lib}
##set_attribute library {tcbn65gplustc.lib}
##set_attribute library {tcbn90ghpbc_ccs.lib}
##set_attribute lp_insert_clock_gating true 
 
#set_attribute lp_insert_operand_isolation true 

#### Step 2 ####
##This must point to your VHDL/verilog file
source ./scripts/read_rtl.tcl


#### Step 3 ####
## This builds the general block
set_attribute lp_insert_clock_gating true
elaborate
set_attribute retime true [find / -design ../rtl/wb_spi.sv]



#set_attribute dft_scan_style {muxed_scan|clocked_lssd_scan} 
#define_dft  test_mode test_mode_signal -active high
#define_dft shift_enable shift_enable_signal -active high
#check_dft_rules

#### Step 4 ####
## This allows you to define a clock and the maximum allowable delays
## READ MORE ABOUT THIS SO THAT YOU CAN PROPERLY CREATE A TIMING FILE
#set clock [define_clock -period 300 -name clk]
#external delay -input 300 -edge rise clk
#external delay -output 2000 -edge rise p1

#DESADAWADDAW
read_sdc ./scripts/design.sdc


#### Step 5 ####
##This synthesizes your code
# new tool has removed the following command and replaced it with 3 simpler commands, for interest you can see the changey  s in schematic at the end of each command if you run them individually one by one in the genus command prompt, you willneed to to restart the genus if you want to re synthesize your design.
# synthesize -to_mapped -effort high

# FYI follow these steps to understand more: 
# quit the current genus prompt if it is not already closed, using quit command
# delete the fv folder created where all the design checkpoints are stored inside the run folder which would be "syn" in your case
# and begin new iteration of "genus -legacy_ui" and run the uncommented commands from this file one by one by typing them in the genus prompt instead of sourcing this file directly!
syn_gen -effort high
syn_map -effort high
syn_opt -effort high

#set_attribute unmap_scan_flops true
#retime -min_delay
#report timing
#replace_scan
#connect_scan_chain -auto_create
#report dft_chains
#report clock_gating
#report dft_setup
#synthesize -to_mapped -incremental
#report timing


#### Step 6 ####
## This writes area/timing/power reports 
report area > ${OUTPUT_DIR}/area_clkg.rpt
report gates > ${OUTPUT_DIR}/gates_clkg_1000clk.rpt
report timing > ${OUTPUT_DIR}/timing_clkg_1000clk.rpt
report timing -lint > ${OUTPUT_DIR}/lint_clkg.rpt
report summary > ${OUTPUT_DIR}/summary_clkg.rpt
report power > ${OUTPUT_DIR}/power_clkg.rpt


#### Step 7 ####
## This writes synthesized design files
write_sdc > ${OUTPUT_DIR}/design_mapped.sdc
write -mapped > ${OUTPUT_DIR}/design_mapped.v
write_script > ${OUTPUT_DIR}/design_mapped.g

dc::set_time_unit -nanoseconds
dc::set_load_unit -nanofarads

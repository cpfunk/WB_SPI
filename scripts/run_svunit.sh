file="$1"

cd ./test/svunit

source setup-svunit.bsh

cd unit_tests

echo "Running unit test $file"
#runSVUnit -s questa -c "+acc" -r '-do "log -r /*; log /*/wb_spi_ut/dut/spi_controller/rx_fifo/fifo_r; log /*/wb_spi_ut/dut/spi_controller/tx_fifo/fifo_r; run -all; quit -f"'
runSVUnit -s questa -r '-voptargs="+acc" -do "set WildcardFilter [lsearch -all -inline -not -exact \$WildcardFilter Memory]; log -r /*; run -all; quit -f"'

cd ../../..
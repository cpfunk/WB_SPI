file="$1"

cd ./test/svunit

source setup-svunit.bsh

cd unit_tests

echo "Running unit test $file"
#unSVUnit -s questa -c "+acc" -r '-do "log -r /*; run -all; quit -f"'
runSVUnit -s questa -r '-voptargs="+acc" -do "set WildcardFilter [lsearch -all -inline -not -exact \$WildcardFilter Memory]; log -r /*; run -all; quit -f"'
 
echo "Finish unit test $file"
cd ../../..
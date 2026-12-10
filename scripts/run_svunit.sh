file="$1"

cd ./test/svunit

source setup-svunit.bsh

cd unit_tests

echo "Running unit test $file"
runSVUnit -s questa -t $file -r '-voptargs="+acc" -do "set WildcardFilter [lsearch -all -inline -not -exact \$WildcardFilter Memory]; log -r /*; run -all; quit -f"'

cd ../../..
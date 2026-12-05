file="$1"

cd ./test/svunit

source setup-svunit.bsh

cd unit_tests

echo "Running unit test $file"
cf_run_svunit $file

cd ../../..
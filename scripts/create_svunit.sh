ABS_PATH=$(realpath "$1")

cd ./test/svunit/unit_tests

echo "Creating SVUnit template for $ABS_PATH"
./../svunit/bin/create_unit_test.pl "$ABS_PATH"

cd ../../..


cd verilog/dv/svunit

source setup-svunit.bsh

cd unit_tests

current_time=$(date +%T)

successes=()
failures=()
failure_outputs=()

for file in *; do
    if [[ "$file" == *.sv ]]; then
        echo "Running unit test $file"
        LAST_LINE=$(cf_run_svunit $file | tail -n 5)
        STATUS=$?
        echo "Tail IS $LAST_LINE"
        if [[ "$LAST_LINE" == *"PASSED"* ]]; then
            echo "Unit test $file passed"
            successes+=($file)
        else
            echo "Unit test $file failed"
            echo "Rerunning unit test $file with waves"
            failures+=$(cf_run_svunit_waves $file)
            # failures+=($failure)
        fi
    fi
done


cd ../../../..

file_name="./scripts/unit_tests_$current_time.log"

echo "Unit tests ran at start time: $current_time" >> $file_name

echo "==================================================" >> $file_name
echo "====                Sucesses                  ====" >> $file_name
echo "==================================================" >> $file_name
for i in "${successes[@]}"; do
  echo "Success: $i" >> $file_name
done



echo "==================================================" >> $file_name
echo "====                Failures                  ====" >> $file_name
echo "==================================================" >> $file_name
for i in "${failures[@]}"; do
  echo -e "$i" >> $file_name
  echo -e "\n\n\n\n\n\n\n" >> $file_name
#   echo "failure message: ${failure_outputs[$i]}" >> $file_name
done

# for i in "${!failure_outputs[@]}"; do
#   echo -e "failure: ${failures_outputs[$i]} \n\n" >> $file_name
# done


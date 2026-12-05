#!/bin/bash
# Run seeds FIRST..LAST, each as its own model run, results in outputs/seed_N/
# usage: ./run_seeds.sh 1 10
FIRST=${1:-1}; LAST=${2:-10}
unset LD_LIBRARY_PATH
mkdir -p results
for s in $(seq $FIRST $LAST); do
  echo "=== seed $s"
  ./bin/main.exe ./props/config.props ./props/model.props random.seed=$s || exit 1
  mkdir -p results/seed_$s && cp outputs/*.* results/seed_$s/ 2>/dev/null
done
echo "Done - results in results/seed_*/"

#!/bin/zsh
# Runs every test offline and in parallel, as main.lua + test code. Usage: tests/run.sh [-v]
cd "${0:h}/.."
one() {
  local f=$1 name=.run_${1:t} out rc
  cat main.lua $f > $name
  out=$(flua --api local --step $name 2>&1); rc=$?
  rm -f $name
  print -r -- "$out" | sed $'s/\033\\[[0-9;]*m//g' | grep -v "icon:" | grep -E "${V:-FAIL|failures|[Ee]rror|ERROR|exited}" | sed "s/^/${f:t}: /"
  return $rc
}
[[ $1 == -v ]] && V="PASS|FAIL|failures|rror|WARN"
pids=(); for f in tests/*_test.lua; do one $f & pids+=($!); done
rc=0; for p in $pids; do wait $p || rc=1; done
exit $rc

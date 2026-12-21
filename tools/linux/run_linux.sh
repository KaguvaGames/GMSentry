#!/bin/bash
# Runs a Linux build of the demo on the machine with a desktop:  bash run_linux.sh <folder with the program GMSentry and assets/> [autotest|clicks]
# The self-test crashes the game for real several times: this starts it again until its log ends. The pretend server must run.
set -u
D="$(cd "${1:?folder}" && pwd)"; MODE="${2:-autotest}"; export DISPLAY="${DISPLAY:-:0}"
S="$HOME/.config/GMSentry"; rm -rf "${S:?}/gmsentry"; rm -f "${S:?}"/gmsentry_autotest_* "${S:?}/demo_clicks.txt" "${D:?}"/run_*.log
cd "$D"; export LD_LIBRARY_PATH="$D/assets:${LD_LIBRARY_PATH:-}"
for i in $(seq 1 12); do
    env "GMSENTRY_$(echo $MODE | tr a-z A-Z)=1" timeout -k 5 "${SECONDS_MAX:-150}" ./GMSentry > "run_$i.log" 2>&1 < /dev/null
    echo "start $i: exit code $?"
    grep -qE "RESULT=|CLICKS=DONE" "run_$i.log" && break
done
if [ "$MODE" = autotest ]; then cat "$S/gmsentry_autotest_log.txt" || tail -30 run_1.log; else grep -hE "CLICKS|demo\]" run_*.log; fi

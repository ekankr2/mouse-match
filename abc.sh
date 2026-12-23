#!/bin/zsh
# Compare three ways of moving the cursor, 45 s each. Restarts the background program when done.
cd "$(dirname "$0")"
L=gui/$(id -u)/kr.eklab.mousematch
launchctl kill SIGTERM $L
sleep 2
run() {
  echo "=== $1: keep moving the mouse for 45 seconds"
  env ${=2} ./mousematch.new --test 50 &
  sleep 2
  ./stutter 45 | tail -n +2
  wait
}
run "1/3 current method" "MM_X=1"
run "2/3 skip the re-associate call" "MM_NOASSOC=1"
run "3/3 skip re-associate + warp at 250 Hz" "MM_NOASSOC=1 MM_WARPHZ=250"
launchctl kickstart $L
echo "Done. Background program restarted."

#!/bin/zsh
# Is the stutter caused by mousematch or by macOS itself? 60 s with it off, then 60 s with it on
cd "$(dirname "$0")"
L=gui/$(id -u)/kr.eklab.mousematch
echo "=== 1/2 mousematch off (default macOS feel). Keep moving the mouse for 60 seconds"
launchctl kill SIGTERM $L
sleep 2
./stutter 60 | tail -n +2
echo "=== 2/2 mousematch on. Keep moving the mouse for 60 seconds"
launchctl kickstart $L
sleep 2
./stutter 60 | tail -n +2

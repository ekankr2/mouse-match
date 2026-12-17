#!/bin/zsh
# 버벅임이 mousematch 탓인지 macOS 원래 그런지 비교: 끈 채 60초 → 켠 채 60초
cd "$(dirname "$0")"
L=gui/$(id -u)/kr.eklab.mousematch
echo "=== 1/2 mousematch 끔 (macOS 기본 감도). 60초 동안 계속 움직이기"
launchctl kill SIGTERM $L
sleep 2
./stutter 60 | tail -n +2
echo "=== 2/2 mousematch 켬. 60초 동안 계속 움직이기"
launchctl kickstart $L
sleep 2
./stutter 60 | tail -n +2

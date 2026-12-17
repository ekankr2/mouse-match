#!/bin/zsh
# 커서 옮기는 호출 방식 세 가지를 45초씩 비교. 끝나면 상주 프로그램을 다시 켠다.
cd "$(dirname "$0")"
L=gui/$(id -u)/kr.eklab.mousematch
launchctl kill SIGTERM $L
sleep 2
run() {
  echo "=== $1 — 45초 동안 계속 움직이기"
  env ${=2} ./mousematch.new --test 50 &
  sleep 2
  ./stutter 45 | tail -n +2
  wait
}
run "1/3 지금 방식" "MM_X=1"
run "2/3 재연결 호출 생략" "MM_NOASSOC=1"
run "3/3 재연결 생략 + 워프 250Hz" "MM_NOASSOC=1 MM_WARPHZ=250"
launchctl kickstart $L
echo "끝. 상주 프로그램 다시 켬."

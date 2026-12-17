#!/bin/zsh
# 새 빌드(mousematch)를 30초만 걸고, 20초 동안 G102 원시 보고를 기록해
# 윈도우 엔진 예측 이동량과 실제 커서 이동량을 대조. 끝나면 저절로 풀림.
cd "$(dirname "$0")"
D=$(mktemp)
./mousematch --test 30 &
sleep 1.5
DBG=1 ./measure 20 $D | awk '/^d=/{if(++n>12)next}1'
./mousematch --replay < $D | awk '{s+=($1<0?-$1:$1)+($2<0?-$2:$2)} END{print "윈도우 엔진 예측 이동량", s, "pt"}'
wait

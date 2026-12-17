#!/bin/zsh
# mousematch가 켜진 상태에서: G102 원시 보고를 기록해 윈도우 엔진에 다시 넣은 예측값과 실제 커서 이동량을 대조
cd "$(dirname "$0")"
D=$(mktemp)
./measure 20 $D | grep -E "움직|raw|진짜"
./mousematch --replay < $D | awk '{s+=($1<0?-$1:$1)+($2<0?-$2:$2)} END{print "윈도우 엔진 예측 이동량", s, "pt"}'

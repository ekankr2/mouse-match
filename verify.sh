#!/bin/zsh
# With mousematch running: record raw G102 reports, replay them through the Windows engine, and compare the prediction with the real cursor travel
cd "$(dirname "$0")"
D=$(mktemp)
./measure 20 $D | grep -E "[Mm]ov|raw"
./mousematch --replay < $D | awk '{s+=($1<0?-$1:$1)+($2<0?-$2:$2)} END{print "Travel predicted by the Windows engine:", s, "pt"}'

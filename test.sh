#!/bin/zsh
# Run a new build (mousematch) for 30 s and record raw G102 reports for 20 s of it,
# then compare the travel predicted by the Windows engine with the real cursor travel. Reverts by itself.
cd "$(dirname "$0")"
D=$(mktemp)
./mousematch --test 30 &
sleep 1.5
DBG=1 ./measure 20 $D | awk '/^d=/{if(++n>12)next}1'
./mousematch --replay < $D | awk '{s+=($1<0?-$1:$1)+($2<0?-$2:$2)} END{print "Travel predicted by the Windows engine:", s, "pt"}'
wait

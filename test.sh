#!/bin/zsh
# Feeds 200,000 random mouse reports to the app's math and compares with sums recorded from the first version,
# whose output was identical to the original C++ engine.
cd "$(dirname "$0")"
IN=$(mktemp)
python3 -I -c '
import random
random.seed(7)
for i in range(200000):
    s = random.choice([1, 2, 4, 10, 40, 127, 900])
    print(random.randint(-s, s), random.randint(-s, s))' > $IN
fail=0
check() {
  got=$(build/MouseMatch.app/Contents/MacOS/MouseMatch --replay $1 1 $2 < $IN | shasum | cut -c1-12)
  [ $got = $3 ] && echo "ok   speed $1, scale $2%" || { echo "FAIL speed $1, scale $2%"; fail=1 }
}
check 10 125 f453a55c93fa
check 6 100 91b37855dffb
check 14 150 4af09fbeb563
check 20 200 9f131df5b994
check 1 175 bb5796354297
check 10 225 65d3a451328b
# With pointer precision off and speed 10, one count is one pixel
build/MouseMatch.app/Contents/MacOS/MouseMatch --replay 10 0 100 < $IN | cmp -s - $IN && echo "ok   precision off" || { echo "FAIL precision off"; fail=1 }
exit $fail

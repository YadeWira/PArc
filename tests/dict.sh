#!/bin/bash
# tests/dict.sh — the dict filter (src/parc_dict.pas): round trips with the presets' parameters and
# back ends (each back end picks a profile: lzma, plz, ppmd, cm, bwt) and edge ones (tiny blocks,
# 100 %) on empty/tiny inputs, English text, PArc's sources, random data, zeros, data where every
# byte value occurs (escapes everywhere) and capitalised text; the same output for any write
# sizes; text shrinks; damaged streams (hundreds per file): always data or a clean error, never a
# crash; through parc with every preset that uses dict.
# Uso: tests/dict.sh   (DICT_FUZZ=<n> damaged streams per file; default 300)
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
B=$ROOT/build/tests
T=$B/test_filters
W=${DICT_WORK:-${TMPDIR:-/tmp}/parc_dict}
FUZZ=${DICT_FUZZ:-300}
mkdir -p "$B/filtunits"
gcc -O3 -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns -w -fno-pie \
  -c "$ROOT/src/bwt/bwt_core.c" -o "$B/filtunits/bwt_core.o" || { echo "no compila bwt_core"; exit 2; }
fpc -O3 -Fu"$ROOT/src" -Fo"$B/filtunits" -FU"$B/filtunits" -FE"$B" "$ROOT/tests/test_filters.lpr" >/dev/null ||
  { echo "no compila test_filters"; exit 2; }
rm -rf -- "${W:?}"; mkdir -p "$W" && cd "$W" || exit 2
fail=0; pass=0
ck() { if eval "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "  FAIL $1"; fi; }

: > empty
printf 'a' > one
printf 'the cat and the dog and the bird' > s32
cat "$ROOT"/src/*.pas > text
python3 -c "
import random
random.seed(7)
w='the of and to in is was that for it with as his on be at by had are but from or have an they which one you were her all she there would their we him been has when who will more no if out so said what up its about into than them can only other new some could time these two may then do first any my now such like our over man me even most made after also did many before must through back years where much your way well down should because each just those people how too little state good very make world still own see men work long get here between both life being under never day same another know while last might us great old year off come since against go came right used take three'.split()
out=[]
for i in range(400000):
    w1=random.choice(w[:40]) if random.random()<.6 else random.choice(w)
    if random.random()<.08: w1=w1.capitalize()
    out.append(w1)
    if random.random()<.07: out.append('.\n')
open('prose','w').write(' '.join(out))"
head -c 2000000 /dev/urandom > rnd
head -c 3000000 /dev/zero > zeros
python3 -c "
import sys, random
random.seed(5)
b = bytes(range(256)) * 4
out = bytearray()
for i in range(3000):
    out += b[random.randrange(0, 512):][:random.randrange(40, 600)]
    out += b' and the Other Words of a Text '
sys.stdout.buffer.write(bytes(out))" > allbytes
# capitals next to letters, at the ends, words of one letter
python3 -c "
import random
random.seed(3)
w=['The','the','A','a','Zebra','zebra','QUIET','x','Yz','yZ','\x01Ab','Ab\x01']
open('caps','w').write(''.join(random.choice(w) + random.choice([' ', '', '.', '\n', 'Q']) for _ in range(300000)))"
{ head -c 300000 rnd; cat text; head -c 100000 rnd; cat prose; } > mix
FILES="empty one s32 text prose rnd zeros allbytes caps mix"
METHODS="dict dict+lzma dict:64m:75%+lzma:96m:normal:16:mc8:lc4 dict:64m:80%+plz:5:96m
 dict:p:64m:80%+lzp:80m:105:d1m:s32:h22:92%+ppmd:13:192m dict:p:128m:75%:l8192:m800:s250+lzp+cm
 dict:p:64m:85%+bwt:m1:8m:32:h20:a dict:p+4x4:ppmd:12 dict:b64kb+ppmd dict:b64kb+lzma
 dict:300000b:100%+cm dict:f:100% dict:p:10%+ppmd dict:b200000b:5%+ppmd"

rt() {   # rt <method> <file>
  local m=$1 f=$2
  "$T" enc "$m" "$f" a.x 65536 || return 1
  "$T" enc "$m" "$f" b.x 0 || return 1
  cmp -s a.x b.x || { echo "    write sizes change the output"; return 1; }
  "$T" dec "$m" a.x a.out && cmp -s "$f" a.out || { echo "    dec"; return 1; }
  return 0
}
for f in $FILES; do
  for m in $METHODS; do
    ck "rt $m $f" "rt '$m' $f"
  done
done

# text shrinks (lzma profile) and the context-model profile codes it too
"$T" enc dict+lzma prose p.x 0
a=$(stat -c %s prose); b=$(stat -c %s p.x)
ck "prose (lzma): $a -> $b" "[ $b -lt $((a * 70 / 100)) ]"
"$T" enc 'dict:p:64m:80%+ppmd' prose q.x 0
b=$(stat -c %s q.x)
ck "prose (ppmd): $a -> $b" "[ $b -lt $((a * 80 / 100)) ]"
# random data is stored (a few bytes more)
"$T" enc dict+lzma rnd r.x 0
a=$(stat -c %s rnd); b=$(stat -c %s r.x)
ck "rnd stored: $a -> $b" "[ $b -le $((a + 16)) ]"

# damaged streams
for f in prose text allbytes caps mix; do
  for m in dict+lzma 'dict:p:64m:80%+ppmd' dict:b64kb+lzma; do
    "$T" enc "$m" "$f" z.x 0
    ck "fuzz $m $f" "\"$T\" fuzz '$m' z.x $FUZZ 1 >/dev/null"
  done
done

# through PArc: every preset that uses dict, and an explicit chain
P=$ROOT/build/linux64/parc
if [ -x "$P" ]; then
  mkdir -p in; cp text prose allbytes caps in/
  for lv in 3 4 5 9 3x 4x 9x 5d ex5; do
    rm -f a.parc
    "$P" a -m$lv -mt1 a.parc in --no-progress >/dev/null 2>&1 && "$P" t a.parc --no-progress >/dev/null 2>&1
    ck "parc -m$lv" "[ \$? -eq 0 ]"
  done
  rm -f a.parc
  "$P" a -mdict+ppmd:8:64m -mt1 a.parc in --no-progress >/dev/null 2>&1 && "$P" t a.parc --no-progress >/dev/null 2>&1
  ck "parc -mdict+ppmd" "[ \$? -eq 0 ]"
  rm -rf out; mkdir out; "$P" x a.parc -dpout --no-progress >/dev/null 2>&1
  ck "parc extract" "cmp -s in/prose out/in/prose && cmp -s in/allbytes out/in/allbytes && cmp -s in/caps out/in/caps"
fi

echo "dict: $pass ok, $fail failed"
[ $fail -eq 0 ]

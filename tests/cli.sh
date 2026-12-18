#!/bin/bash
# tests/cli.sh — humo de toda la CLI: comandos, opciones y códigos de salida.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PARC=${PARC_BIN:-$ROOT/build/linux64/parc}
W=${CLI_WORK:-${TMPDIR:-/tmp}/parc_cli}
rm -rf -- "${W:?}"; mkdir -p "$W/src/sub" "$W/src/empty" && cd "$W" || exit 2
fail=0
ck() { if eval "$2"; then printf '  ok    %s\n' "$1"; else printf '  FAIL %s\n' "$1"; fail=$((fail+1)); fi; }

printf 'alpha\n' > src/a.txt; printf 'beta\n' > src/sub/b.txt; printf 'gamma\n' > src/c.txt
ln -s a.txt src/link

# a, l, lb, t
ck "a crea"                    '"$PARC" a t.parc src -m4 --no-progress >/dev/null 2>&1; [ -s t.parc ]'
ck "l lista"                   '"$PARC" l t.parc | grep -q "src/a.txt"'
ck "l filtro"                  '"$PARC" l t.parc "*.txt" | grep -q "a.txt"'
ck "lb bloques"                '"$PARC" lb t.parc | grep -q "Data blocks"'
ck "t verifica"                '"$PARC" t t.parc --no-progress | grep -q "All OK"'

# x, e, enlaces, -so
mkdir outx; ck "x con rutas"    '"$PARC" x t.parc -dpoutx --no-progress >/dev/null 2>&1; [ -f outx/src/a.txt ] && [ -f outx/src/sub/b.txt ]'
mkdir oute; (cd oute && "$PARC" e ../t.parc --no-progress >/dev/null 2>&1); ck "e sin rutas" 'test -f oute/a.txt && test -f oute/b.txt'
ck "x symlink"                 'test -L outx/src/link'
ck "-so a stdout"              '"$PARC" x t.parc src/a.txt -so 2>/dev/null | grep -q alpha'

# a reemplaza
printf 'alpha2\n' > src/a.txt
ck "a reemplaza"               '"$PARC" a t.parc src/a.txt --no-progress >/dev/null 2>&1; "$PARC" x t.parc src/a.txt -so 2>/dev/null | grep -q alpha2'

# u agrega y reemplaza; f solo existentes; d borra
sleep 1; printf 'alpha3\n' > src/a.txt; printf 'delta\n' > src/d.txt
ck "u actualiza y agrega"      '"$PARC" u t.parc src --no-progress >/dev/null 2>&1; "$PARC" x t.parc src/a.txt -so 2>/dev/null | grep -q alpha3 && "$PARC" l t.parc | grep -q d.txt'
sleep 1; printf 'alpha4\n' > src/a.txt; printf 'epsilon\n' > src/e.txt
ck "f actualiza, no agrega"    '"$PARC" f t.parc src --no-progress >/dev/null 2>&1; "$PARC" x t.parc src/a.txt -so 2>/dev/null | grep -q alpha4 && ! "$PARC" l t.parc | grep -q e.txt'
ck "d borra"                   '"$PARC" d t.parc src/c.txt --no-progress >/dev/null 2>&1; ! "$PARC" l t.parc | grep -q "src/c.txt"'

# stdin/stdout
ck "a -si"                     'printf "zeta\n" | "$PARC" a si.parc -siz.txt --no-progress >/dev/null 2>&1; "$PARC" l si.parc | grep -q z.txt'
ck "a a stdout (-)"            '"$PARC" a - src/a.txt --no-progress > so.parc 2>/dev/null; "$PARC" l so.parc | grep -q a.txt'

# cifrado
ck "a -p / x -p"               '"$PARC" a enc.parc src/a.txt -psecreto --no-progress >/dev/null 2>&1; "$PARC" x enc.parc src/a.txt -psecreto -so 2>/dev/null | grep -q alpha4'
ck "a -hp oculta lista"        '"$PARC" a hdr.parc src/a.txt -hpsecreto --no-progress >/dev/null 2>&1; ! "$PARC" l hdr.parc 2>/dev/null | grep -q a.txt; "$PARC" l hdr.parc -psecreto 2>/dev/null | grep -q a.txt'

# volúmenes, recuperación, sólidos, exclusiones y máscaras recursivas
ck "a -v / x"                  '"$PARC" a vol.parc src/a.txt -v1k --no-progress >/dev/null 2>&1; [ -f vol.parc.001 ]; "$PARC" x vol.parc.001 -so 2>/dev/null | grep -q alpha4'
ck "a -rr / r"                 '"$PARC" a rr.parc src -rr5% --no-progress >/dev/null 2>&1; "$PARC" r rr.parc | grep -q "No damaged sectors"'
ck "-s- no sólido"             '"$PARC" a solid.parc src -s- --no-progress >/dev/null 2>&1; [ -s solid.parc ]'
ck "-x excluye"                '"$PARC" a ex.parc src "-x*.txt" --no-progress >/dev/null 2>&1; ! "$PARC" l ex.parc | grep -q "src/a.txt"'
ck "-r máscara recursiva"      '"$PARC" a rec.parc "src/*.txt" -r --no-progress >/dev/null 2>&1; "$PARC" l rec.parc | grep -q "sub/b.txt"'
ck "-m método explícito"       '"$PARC" a met.parc src/a.txt -mlzma --no-progress >/dev/null 2>&1; "$PARC" l met.parc | grep -q a.txt'

# sobrescritura
mkdir ov; "$PARC" x t.parc -dpov --no-progress >/dev/null 2>&1
printf 'cambiado\n' > ov/src/a.txt
ck "-o- no sobrescribe"        '"$PARC" x t.parc -dpov -o- --no-progress >/dev/null 2>&1; grep -q cambiado ov/src/a.txt'
ck "-o+ sobrescribe"           '"$PARC" x t.parc -dpov -o+ --no-progress >/dev/null 2>&1; grep -q alpha4 ov/src/a.txt'

# 4x4: un bloque con order-0 >= 99 % en total pero con un MB repetitivo se comprime igual
# (FreeArc lo guardaba sin intentar); uno aleatorio entero se guarda
mkdir -p o0
head -c $((7 << 20)) /dev/urandom > o0/mix
for i in $(seq 1 4096); do head -c 256 /dev/urandom; done | head -c $((1 << 20)) > o0/rnd1
for i in $(seq 1 8); do head -c $((128 << 10)) o0/rnd1; done >> o0/mix
head -c $((8 << 20)) /dev/urandom > o0/rnd
ck "4x4 bloque mixto se comprime" '"$PARC" a o0m.parc o0/mix -m4x4:lzma:8mb:fast >/dev/null 2>&1 && [ $(stat -c %s o0m.parc) -lt $((8 << 20)) ] && "$PARC" t o0m.parc >/dev/null 2>&1'
ck "4x4 bloque aleatorio guardado" '"$PARC" a o0r.parc o0/rnd -m4x4:lzma:8mb:fast >/dev/null 2>&1 && [ $(stat -c %s o0r.parc) -gt $((8 << 20)) ] && "$PARC" t o0r.parc >/dev/null 2>&1'

# ayuda y versión
ck "sin argumentos: 0"         '"$PARC" >/dev/null 2>&1; [ $? = 0 ]'
ck "--version"                '"$PARC" --version | grep -q "^PArc [0-9]"'
ck "help: 0"                  '"$PARC" help >/dev/null 2>&1; [ $? = 0 ]'
ck "help de comando"          '"$PARC" help x | grep -q "Extract keeping"'
ck "comando desconocido: 1"   '"$PARC" nope >/dev/null 2>&1; [ $? = 1 ]'

# dañado (un byte en el medio del bloque de datos, que empieza en 31: los últimos bytes del
# stream de lzma pueden ser relleno del codificador de rango, y cambiarlos no daña nada)
cp t.parc bad.parc; printf X | dd of=bad.parc bs=1 seek=60 conv=notrunc 2>/dev/null
ck "t dañado: código 2"        '"$PARC" t bad.parc --no-progress >/dev/null 2>&1; [ $? = 2 ]'
ck "x dañado: código 2"        '"$PARC" x bad.parc -dpbadout --no-progress >/dev/null 2>&1; [ $? = 2 ]'

# errores de uso y E/S
ck "archivo inexistente: 4"    '"$PARC" l noexiste.parc >/dev/null 2>&1; [ $? = 4 ]'
ck "mensaje de apertura"       '"$PARC" l noexiste.parc 2>&1 | grep -q "could not open"'
ck ".arc rechazado"            '"$PARC" a x.arc src >/dev/null 2>&1; [ $? = 1 ] && "$PARC" a x.arc src 2>&1 | grep -q "only .parc"'
ck "-fmt Unknown option"          '"$PARC" a x.parc src -fmt=arc >/dev/null 2>&1; [ $? = 1 ] && "$PARC" a x.parc src -fmt=arc 2>&1 | grep -q "Unknown option"'
ck "-sfx Unknown option"          '"$PARC" a x.parc src -sfx >/dev/null 2>&1; [ $? = 1 ] && "$PARC" a x.parc src -sfx 2>&1 | grep -q "Unknown option"'
ck "opción Unknown option"        '"$PARC" a x.parc src -qqq >/dev/null 2>&1; [ $? = 1 ] && "$PARC" a x.parc src -qqq 2>&1 | grep -q "Unknown option"'
ck "sin archivos"              '"$PARC" a vacio.parc >/dev/null 2>&1; [ $? = 1 ]'
ck "-si solo con a"            '"$PARC" l t.parc -si >/dev/null 2>&1; [ $? = 1 ]'
ck "-x sin máscara: 1"         '"$PARC" a x.parc src -x >/dev/null 2>&1; [ $? = 1 ]'
ck "-dp sin directorio: 1"     '"$PARC" x t.parc -dp >/dev/null 2>&1; [ $? = 1 ]'
ck "f sin archivo: 1"          '"$PARC" f no.parc src >/dev/null 2>&1; [ $? = 1 ]'
ck "d sin archivo: 1"          '"$PARC" d no.parc src >/dev/null 2>&1; [ $? = 1 ]'
ck "r sin registro: 1"         '"$PARC" r t.parc >/dev/null 2>&1; [ $? = 1 ]'
ck "r avisa el registro"       '"$PARC" r t.parc 2>&1 | grep -q "recovery record"'

# 4x4 con un bloque casi aleatorio: solo el trozo de 1 MB que repite se comprime (bloque propio),
# los MB aleatorios van guardados; el resultado se decodifica igual
python3 -c "
import os
r=os.urandom(64*1024)
open('mezcla.bin','wb').write(os.urandom(2<<20)+r*16+os.urandom(2<<20))"
PARC_THREADS=2 "$PARC" a mezcla.parc mezcla.bin -m4x4:lzma:8mb:normal --no-progress >/dev/null 2>&1
ck "4x4: trozo repetido comprimido"  '[ "$(stat -c %s mezcla.parc)" -lt 4300000 ] && [ "$(stat -c %s mezcla.parc)" -gt 4194304 ]'
mkdir outm; ck "4x4: bloques partidos extraen" '"$PARC" x mezcla.parc -dpoutm --no-progress >/dev/null 2>&1 && cmp -s mezcla.bin outm/mezcla.bin'

# 4x4 de lzma con 2+ hilos: si los bloques entran en una vuelta y el último está casi lleno se
# reparten parejos (2,8 MB en bloques de 1 MB con 4 hilos: 3 de 960 KB, no 1+1+0,8); con un
# resto chico (2,2 MB: 1+1+0,2), más trabajos que hilos o un hilo, sin :b. Parejos extraen igual.
python3 -c "
import random
r=random.Random(7); w=[''.join(r.choice('abcdefghij') for _ in range(r.randint(2,9))) for _ in range(4000)]
t=' '.join(r.choice(w) for _ in range(600000))
open('par.txt','w').write(t[:2936013]); open('par22.txt','w').write(t[:2306867])"
PARC_THREADS=4 "$PARC" a par4.parc par.txt -m4x4:lzma:1mb:normal --no-progress >/dev/null 2>&1
PARC_THREADS=4 "$PARC" a par22.parc par22.txt -m4x4:lzma:1mb:normal --no-progress >/dev/null 2>&1
PARC_THREADS=2 "$PARC" a par2.parc par.txt -m4x4:lzma:1mb:normal --no-progress >/dev/null 2>&1
PARC_THREADS=1 "$PARC" a par1.parc par.txt -m4x4:lzma:1mb:normal --no-progress >/dev/null 2>&1
ck "4x4: bloques parejos (4 hilos)"  '"$PARC" lb par4.parc | grep -q "4x4:b960kb:lzma"'
ck "4x4: resto chico sin :b"         '"$PARC" lb par22.parc | grep "4x4:" | grep -vq ":b"'
ck "4x4: más trabajos que hilos"     '"$PARC" lb par2.parc | grep "4x4:" | grep -vq ":b"'
ck "4x4: un hilo sin :b"             '"$PARC" lb par1.parc | grep "4x4:" | grep -vq ":b"'
mkdir outp; ck "4x4: parejos extraen" '"$PARC" x par4.parc -dpoutp --no-progress >/dev/null 2>&1 && cmp -s par.txt outp/par.txt'
# presets con hilos/sin hilos (perf3/presets fix): -m5 de un hilo con pb1 y lc4, -m4 con 4 hilos pb1 y lc5
head -c 300000 "$PARC" > bin.dat
PARC_THREADS=1 "$PARC" a p51.parc bin.dat -m5 --no-progress >/dev/null 2>&1
PARC_THREADS=4 "$PARC" a p44.parc bin.dat -m4 --no-progress >/dev/null 2>&1
ck "-m5 un hilo: bt4 pb1 lc4"        '"$PARC" lb p51.parc | grep -q "lzma:[^ ]*bt4[^ ]*pb1:lc4"'
# (un bloque que entra en la ventana de 96 MB: un stream, no 4x4; ver parc_encoders.OneJobMethod)
ck "-m4 4 hilos: un stream pb1 lc5"  '"$PARC" lb p44.parc | grep -q "+lzma:[^ ]*normal:20:mc8:pb1:lc5" && ! "$PARC" lb p44.parc | grep -q 4x4'

echo "== CLI: $fail failures"
[ $fail -eq 0 ]

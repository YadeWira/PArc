#!/bin/sh
# Compila PArc. Uso: ./build.sh [linux64|linux32|linuxarm64|macos|win64|win32|all] (default: linux64)
# Todo es Pascal (con ensamblador en línea) salvo el núcleo de OREP (src/orep/orep_core.c, MIT,
# C sin libc), el de OSREP (`srep`: src/osrep/*.c, MIT, C sin libc), el de `bwt` (src/bwt/bwt_core.c: libsais y QLFC, Apache-2.0, C sin libc) y el
# modelo de cm (src/cm/pcm_core.c, MIT, C sin libc), que se compilan acá con el gcc/clang de cada
# target y se enlazan estáticos (no hace falta libstdc++ ni libgcc). Con -dOREP_NO_NATIVE (OREP)
# y -dOSREP_NO_NATIVE (OSREP) se usa la referencia en Pascal (mismos bytes).
# win32, linux32 y linuxarm64 (y win64 si está) usan el cross de PA-Lab en $FPC_CROSS.
set -e
cd "$(dirname "$0")"

FPCFLAGS="-O3 -Xs -vewn -Fusrc -Fusrc/orep -Fusrc/osrep -Fusrc/bwt"
FPC_CROSS="${FPC_CROSS:-/mnt/IA_LAB/compartido/parc/fpc-cross}"

# corep <dir> <cc> [opciones]: el núcleo en C de OREP -> <dir>/units/orep_core.o, que
# src/orep/orep.pas enlaza con {$L}. Opciones del README de OREP.
# -fno-tree-loop-distribute-patterns es solo de gcc: clang (macOS) no lo conoce.
COREPFLAGS="-O2 -fno-builtin -ffreestanding -fno-stack-protector -w"
corep() {
  out=$1; cc=$2; shift 2
  mkdir -p "$out/units"
  extra=""
  case "$cc" in *clang*) ;; *) extra="-fno-tree-loop-distribute-patterns" ;; esac
  $cc $COREPFLAGS $extra "$@" -c src/orep/orep_core.c -o "$out/units/orep_core.o"
  # OSREP -m6 (src/osrep, `srep`): las opciones de su README (-O3 -fno-builtin
  # -fno-stack-protector) y las de arriba para que no llame a libc; los objetos precompilados
  # del tarball no se usan (ver src/osrep/VERSION). Desde OSREP 0.1 las units enlazan
  # osrep_lr-<target>.o en linux-x86_64/x86/arm64 y win64/win32, y osrep_lr.o en lo demás (macOS)
  case "$out" in
    */linux64) osfx=-linux-x86_64 ;; */linux32) osfx=-linux-x86 ;; */linuxarm64) osfx=-linux-arm64 ;;
    */win64) osfx=-win64 ;; */win32) osfx=-win32 ;; *) osfx= ;;
  esac
  for f in osrep_lr osrep_match osrep_vhash_nh osrep_crc_native; do
    $cc -O3 -fno-builtin -ffreestanding -fno-stack-protector -w $extra "$@" -c src/osrep/$f.c -o "$out/units/$f$osfx.o"
  done
  # the C core of `bwt` (libsais + QLFC, src/bwt/bwt_core.c), same rules: no libc
  $cc -O3 -fno-builtin -ffreestanding -fno-stack-protector -w $extra "$@" -c src/bwt/bwt_core.c -o "$out/units/bwt_core.o"
  # the cm model (src/cm/pcm_core.c, MIT, also without libc)
  # (32-bit x86 with -msse2 for the SSE2 mixer: same bytes as the portable C path)
  sse=""
  case "$cc $*" in *-m32*|*i686*) sse="-msse2" ;; esac
  $cc $COREPFLAGS -O3 -funroll-loops $sse $extra "$@" -c src/cm/pcm_core.c -o "$out/units/pcm_core.o"
}

# cmm <dir> <cc> [opciones]: el núcleo en C de tta/mm (src/tta/mmtta_core.c, MIT, propio)
# -> <dir>/units/mmtta_core.o, que parc_tta/parc_mm enlazan con {$L}. -fwrapv: el código ya
# envuelve con unsigned, es por las dudas.
MMFLAGS="-O3 -fwrapv -fno-builtin -ffreestanding -fno-stack-protector -w"
cmm() {
  out=$1; cc=$2; shift 2
  mkdir -p "$out/units"
  extra=""
  case "$cc" in *clang*) ;; *) extra="-fno-tree-loop-distribute-patterns" ;; esac
  $cc $MMFLAGS $extra "$@" -c src/tta/mmtta_core.c -o "$out/units/mmtta_core.o"
}

build() {
  target=$1; compiler=$2; shift 2
  out="build/$target"
  mkdir -p "$out/units"
  echo "== $target"
  $compiler $FPCFLAGS "$@" -Fo"$out/units" -FU"$out/units" -FE"$out" src/parc.lpr
}

case "${1:-linux64}" in
  linux64) corep build/linux64 gcc -fno-pie
           cmm build/linux64 gcc -fno-pie
           build linux64 fpc -Tlinux -Px86_64 ;;
  win64)   corep build/win64 x86_64-w64-mingw32-gcc
           cmm build/win64 x86_64-w64-mingw32-gcc
           if [ -x "$FPC_CROSS/bin/fpc-win64" ]; then build win64 "$FPC_CROSS/bin/fpc-win64"
           else build win64 fpc -Twin64 -Px86_64; fi ;;
  linux32) corep build/linux32 gcc -m32 -fno-pie -mstackrealign
           cmm build/linux32 gcc -m32 -fno-pie -mstackrealign
           build linux32 "$FPC_CROSS/bin/fpc-linux32" ;;
  # Linux aarch64: nativo (p. ej. el runner ARM de CI) con el fpc del sistema, si no el cross
  linuxarm64)
           if [ "$(uname -m)" = aarch64 ]; then
             corep build/linuxarm64 gcc -fno-pie
             cmm build/linuxarm64 gcc -fno-pie
             build linuxarm64 fpc -Tlinux -Paarch64
           else
             corep build/linuxarm64 aarch64-linux-gnu-gcc -fno-pie
             cmm build/linuxarm64 aarch64-linux-gnu-gcc -fno-pie
             build linuxarm64 "$FPC_CROSS/bin/fpc-linuxarm64"
           fi ;;
  # macOS arm64 (solo en un Mac: el fpc de Homebrew y clang de Xcode), contra el SDK de xcrun
  macos)   corep build/macos clang
           cmm build/macos clang
           build macos fpc -Tdarwin -Paarch64 -XR"$(xcrun --show-sdk-path)" ;;
  # i686: la pila realineada (FPC la deja a 4)
  win32)   corep build/win32 i686-w64-mingw32-gcc -mstackrealign
           cmm build/win32 i686-w64-mingw32-gcc -mstackrealign
           build win32 "$FPC_CROSS/bin/fpc-win32" ;;
  all)     for t in linux64 linux32 linuxarm64 win64 win32; do "$0" $t; done ;;
  *)       echo "target desconocido: $1" >&2; exit 1 ;;
esac

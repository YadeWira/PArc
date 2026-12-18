# PArc status (2026-12-18)

PArc is an archiver written in **Free Pascal** with its own format, **`.parc`**, for Windows 7+
(x86/x64) and Linux x64. It does not read or write `.arc` and has no GUI: support for `.arc`
and the other containers (`.zip`/`.7z`/`.rar`) lives in
[FreeArc-ex](https://github.com/YadeWira/FreeArc-ex).

## Layout

```
src/                     Pascal sources (with inline assembler; freestanding C cores below)
src/orep/, src/osrep/    OREP and OSREP (MIT, vendored unchanged): long-range matchers (`orep`, `srep`)
src/bwt/                 C core of `bwt`: libsais, libbsc's QLFC coder and ST5 (Apache-2.0), own LZP/segmenter
src/cm/, src/tta/        C cores of PArc's own `cm` and `tta`/`mm` (MIT)
docs/                    manual (USO.md), format (formato/FORMATO-PARC.md), codecs
tests/                   tests, codec oracles and fuzzers (tests/ref: the LZMA SDK's public-domain BCJ)
```

**License: MIT since 2026-12-18** (third-party notices in `LICENSE`). No FreeArc code is left;
the FreeArc 0.67 tree is in git history (whole tree up to `82ea8d9`, `Compression/` up to
`de4a3d8`) and in FreeArc-ex.

## Phases

| phase | status |
|---|---|
| FreeArc/PArc bugs | ✅ closed (the `.arc` parity fixes remain as history; see tag `entrega-arc`) |
| Ported codecs | ✅ closed, all replaced (MIT since 2026-12-18; Dict was the last, merged 2026-12-18 in `de4a3d8`); the file planning port (`ArhiveFileList.hs`) was replaced by the own `parc_solid` 2026-11-23 and 4x4 by the own `parc_4x4` 2026-11-24, see GPL-AUDIT.md (LZMA, LZ4, PPMd, Dict, LZP, Delta, MM, TTA, BCJ; Dict replaced by an own `dict` in the round-4 branch, 2026-11-27; DisPack replaced by an own x86/x64 filter 2026-11-23; Tornado was ported too and removed after 0.0.5, replaced by the own `plz`; REP replaced by OREP, MIT, 2026-11; SREP replaced by OSREP -m6, MIT, 2026-11-26; GRZip replaced by the own `bwt`, 2026-11-23; 4x4 replaced by an own stage, 2026-11-23) |
| `.arc` compatibility | ❌ dropped: rejected with a message pointing to FreeArc-ex |
| GUI | ❌ dropped |
| `.zip/.7z/.rar` containers | ➡ moved to FreeArc-ex (tag `entrega-arc`) |
| SFX (creation) | ❌ dropped: `parcsfx` is not built and `-sfx` does not exist; old SFX archives are read/extracted and updating them preserves their stub |
| Performance vs FreeArc 0.67.1 | 2026-12-18 full comparison (6 sets × 10 levels × T1/T4): PArc smaller in 101 of 120 cells, faster to compress in all and to decode in all but table `-m2` T4 (a tie); open losses in [§ Performance](#performance-vs-freearc-0671). Earlier: ✅ on TILIN.tar (2026-10-30) PArc wins size, compression and verify time at every `-m1`…`-m9` with 1 thread, and with 4 threads except `-m5` compression (a tie); remaining small losses per set are listed in TODO.md; `-mx` is fast to decode, `-mxx` is the CM maximum (see below) |

## What it does today

- `.parc` format (own container, format 2 since 2026-11-26; FORMATO-PARC.md §1-§5): nanosecond timestamps, Windows attributes, Unix permissions and links,
  Reed-Solomon recovery (`-rr`), volumes (`-v`), authenticated encryption (`-p`/`-hp`:
  XChaCha20-Poly1305 or AES-256-GCM in 64 KiB chunks, Argon2id; own code, see
  [FORMATO-PARC.md §3b](formato/FORMATO-PARC.md)), stdin/stdout (`-si`, `-so`, `-`), long paths and cancellation without partial files.
- Existing self-extractors can be listed, tested and extracted; no new ones are created.
- Commands: `l`, `lb`, `t`, `x`, `e`, `a`, `u`, `f`, `d`, `r`, and FreeArc's `v`, `lt`, `create`,
  `m`, `mf`, `ch`, `rr<spec>`, `c`, `cw`, `j`, `k` (tests/cli_commands.sh). Not implemented: `s`
  (SFX) and `modify`.
- Methods: `storing`, `lzma`, `ppmd`, `bwt`, `dict`, `orep`, `delta`, `plz`, `lzp`, `mm`,
  `tta`, `4x4`, `exe` (BCJ), `lz4`, `dispack070`, `srep` and `cm` (context mixing), alone or
  chained.
- `plz` (2026-11) is PArc's own LZ77 codec (no FreeArc code). Since 2026-11-20 it is the LZ of
  the presets (`-m1`/`-m2`, `$compressed` up to `-m4`, `3xt`) and Tornado (`tor`) is gone: see
  "plz" and "Tornado removed" below for the design and the measurements; stream format in
  `formato/FORMATO-PARC.md` §6.2.
- Presets `-m0`…`-m9`, `-mx`, `-mxx` and the `d/t/xt/xb/binary/ex` families (the `rep` family
  is now `orep`: `-m5orep` = `orep:96m:l512`), with the same syntax as FreeArc's; since
  2026-11-24 the preset table, the file groups, the canonical method text and the data-type
  detector are PArc's own code (see "Own policy layer" below).
- `ppmd` (2026-11) is PPMd var.I from the public-domain LZMA SDK (`Ppmd8`), ported to Pascal
  with x86-64 assembler for the symbol coder and `UpdateModel`; it replaced FreeArc's PPMd (a
  step towards relicensing). Same ratio as before plus an 8-byte stream header; `ppmd` blocks
  from earlier versions no longer decode. Stream format in `formato/FORMATO-PARC.md` §6.1.
- FreeArc 0.67 command-line options (own implementation, see [USO.md](USO.md)): `-mt<N>`,
  `-t`/`-tp`, `-y`, `-n<pattern>` and `@listfile`, `-ep`/`-ep1`/`-ap<dir>`, `-ag[FMT]`,
  `-sm`/`-sl`/`-ta`/`-tb`/`-tn`/`-to`, `--dirs`/`-ed`, `--nodates`, `-tk`/`-tl`, `-w<dir>`,
  `-lc`/`-ld`, `-kb`, `--sync`, `-mc-<alg>`, `--print-config` and `-kf<file>`
  (tests/cli_options.sh). Differences from FreeArc: `-x`/`-n` and the size/time filters also
  apply to `l`/`t`/`x`/`e`/`d`; `-ep3` (absolute paths) and `-mc+`/`-mca/b` are not supported;
  without `-kb` broken extracted files are deleted (before, they were kept); `-ld` refuses
  blocks (exit code 7) instead of FreeArc's reduction when compressing.

## Performance vs FreeArc 0.67.1

Goal: make `-m1`…`-m9`/`-mx` produce **smaller archives in less time** than FreeArc 0.67.1
with its built-in presets (`arc.exe -cfg-`), without comparing containers or compatibility.

### Full comparison 2026-12-18 (after own dict, MIT)

Main `f931022` and then the grouping fix below, against FreeArc 0.67.1 (`Arc.exe -cfg- -mtN`
under Wine, which adds about 0.4–1 s per run), `-m1`…`-m9`/`-mx`, 1 and 4 threads, sets
`text`, `prose`, `document`, `exe`, `table` (17–275 MB, best of 2) and TILIN.tar (1.88 GB, one
run); 4 cores per run (taskset). Scripts and raw CSVs: `/mnt/IA_LAB/agentes/PArc/vsfa/`
(`job.sh`, `results.csv` = main and FreeArc, `results_new*.csv` = the fix, `final.txt`).

On main the codecs were not the problem (the same chain on the same files ties or wins:
prose, one block of `dict+lzp+ppmd:16`, PArc 2,863,327 vs 2,870,477; exe, one block of
`rep/orep+exe+delta+lzma:fast`, 51,211,821 vs 51,207,927); the losses came from the content
grouping:
- TILIN.tar `-m5`…`-mx` +17…+45 % (and ~1000 s to decode): its 5 samples split between
  compressed and binary, so the name decided, and `*.tar` is `$text` (ppmd over 1.9 GB);
  at `-m2`…`-m4` the compressed majority sent it to the `$compressed` chains (+0.8…+4 %).
- exe `-m2`…`-m4` +2…+4 %: 33 MB of installers (MZ + compressed payload) in `orep+plz`.
- text `-m4`…`-mx` +2.7…+3.4 %, prose `-m6`…`-mx` +0.9 %: borderline files (RTF with
  pictures, tables with words) in the ppmd block.

Fix (`parc_solid.pas`, `parc_filetype_weights.inc`): no majority and no text sample -> binary;
compressed in most samples but not all -> binary; an executable header (MZ, ELF, Mach-O) with
a compressed verdict -> binary; compressed data in a `$text` file at levels with no
`$compressed` method -> binary; `TEXT_LEVEL_BIAS` 50000 from `-m4` (sweep 0…80000 on four
sets: 50000 best on text/prose, neutral on document/exe).

Size, PArc − FreeArc (negative = PArc smaller), main -> fix; only cells that changed or lose:

| set | levels | T | main | fix |
|---|---|---|---:|---:|
| TILIN | `-m5`…`-mx` | 1, 4 | +16.8…+45.2 % | −0.05…−1.54 % |
| TILIN | `-m2`/`-m3`/`-m4` | 4 | −0.22/+2.23/+0.81 % | −2.55/−2.07/−1.58 % |
| TILIN | `-m2`/`-m3`/`-m4` | 1 | +1.24/+4.24/+3.31 % | −1.12/+0.20/+0.09 % |
| text | `-m6`…`-mx` | 1, 4 | +2.72…+2.75 % | −0.09…−0.11 % |
| text | `-m4`/`-m5` | 1 | +3.38/+3.06 % | +1.07/+0.45 % |
| text | `-m5` | 4 | +3.18 % | +0.50 % |
| prose | `-m6`…`-mx` | 1, 4 | +0.88 % | +0.19 % |
| exe | `-m3`/`-m4` | 1 | +4.15/+3.47 % | +0.07/+0.18 % |
| exe | `-m3`/`-m4`/`-m5` | 4 | +4.39/+4.23/+0.72 % | +0.50/+0.71/+0.71 % |
| document | `-m5` | 1 | +0.10 % | +0.10 % |

Every other cell of the 120 was already smaller and stays so (table −2.98…−18.12 %). Compression
is faster than FreeArc in all 120 cells (TILIN `-m6`…`-mx` 1.3–1.6×, `-m2`…`-m4` 1.3–14×).
Decompression is faster except `table` `-m3`…`-mx` with 1 thread (bwt/ppmd blocks: 17–26 s vs
14–16 s) and `-m2`…`-m4` with 4 threads (4.3–7.4 s vs 2.8–7.2 s), and prose `-mx` T4 (2.50 vs
2.44 s). TILIN with 1 thread now decodes `-m6`…`-mx` in 41–50 s (FreeArc 67–75 s).

Table decode (same day): PArc found images in `table` that FreeArc codes with lzma (its
`$bmp` chain is only used by name; on real `.bmp` files FreeArc also used lzma) and coded them
with `mm+bwt` and the adaptive QLFC coder, symmetric and slow to decode (110 MB of images:
13.2 s; static coder `e1` 6.8 s, +1.1 %; fast coder `e0` 4.4 s, +2.3 %); and the first-sample
rule sent an 8 MB PCX (first 64 KB text-like, 4 of 5 samples binary) and other images to ppmd at
`-m4`/`-m5`. Changes: `bmp` and `bmpfast` = `mm+bwt:m1:l2048:a:e0`; from `-m3` the first-sample
rule needs no more binary samples than text ones. (`tta:m1` for audio was measured, 2.2× faster
to decode but +4.9 %: not taken, FreeArc codes `.wav` with full `tta`.) Table, PArc − FreeArc
size and decode time:

| T | level | size before | size now | decode before | decode now | FreeArc |
|---|---|---:|---:|---:|---:|---:|
| 1 | `-m3` | −9.20 % | −11.13 % | 17.1 s | 11.7 s | 13.8 s |
| 1 | `-m4` | −5.60 % | −6.79 % | 26.3 s | 14.3 s | 14.8 s |
| 1 | `-m5` | −10.12 % | −11.63 % | 24.6 s | 12.2 s | 15.5 s |
| 1 | `-m6`…`-mx` | −6.5…−7.2 % | −5.7…−6.5 % | 21.6–22.3 s | 11.9–13.1 s | 15.0–16.5 s |
| 4 | `-m2` | −18.12 % | −18.44 % | 4.3 s | 2.9 s | 2.8 s (best of 5: 2.86 vs 2.81, a tie) |
| 4 | `-m3`/`-m4` | −13.1/−7.0 % | −12.2/−7.0 % | 7.4/7.3 s | 4.3/4.6 s | 6.9/7.2 s |

document `-m5` T1 also turned from +0.10 % to −0.48 %.

### exe and TILIN `-m3`…`-m5` (2026-12-18, branch `vsfa-exe`)

The last exe/TILIN losses (exe `-m3`/`-m4`/`-m5` T4 +0.50/+0.71/+0.71 %, exe `-m3`/`-m4` T1
+0.07/+0.18 %, TILIN `-m3`/`-m4` T1 +0.20/+0.09 %) had two causes:
- **4x4 cuts.** With 2+ threads `exNbinary` cut the 87 MB exe block into 16/24 MB pieces; each
  cut loses the window. FreeArc's 4x4 uses its dictionary as block, i.e. one piece when the data
  fits (`4x4:lzma:72mb:fast:32:mc4` on 74.6 MB). Now (`parc_encoders.OneJobMethod`): with 2+
  threads a solid block that fits the lzma window of the one-thread chain (96 MB) is one lzma
  stream instead of 4x4. `-m4`/`-m5` use the one-thread chain itself (same stream as `-mt1`; the
  multi-threaded match finder gives the threads: ht4 2, bt4 3); `-m3` uses the new row
  `jNbinary [3]` = `lzma:96m:normal:16:mc4:lc4:pb1:h256m` (the one-thread `-m3` chain is
  `:fast`, which on text-like binary blocks was 6 % larger). Bigger blocks (TILIN, table's 102 MB)
  keep 4x4. Two equal pieces instead of one stream were measured: exe `-m4` +1.0 %.
- **ht4 rows.** The ht4 finder's rows default to 3/4 of the dictionary (72 MB for 96 MB), too few
  for 96 MB windows: `h256m` (more candidates kept) is −0.5 % on exe at `-m3` and `-m4` at the
  same speed. `h` now scales with the dictionary when it is cut to the block or to the memory
  limit (`parc_canon.ScaleLzmaRows`: a 1 MB block of `lzma:96m:h256m` gets `h2816kb`).

Presets: `Nbinary [3]` `lzma:96m:fast:32:mc6:lc4:pb1:h256m` (was without `pb1:h256m`),
`Nbinary [4]` `lzma:96m:normal:20:mc8:lc5:pb1:h256m` (was `normal:16:mc8:lc4`; `fb20` and `lc5`
are what the text set needs), `exNbinary [3]` `4x4:lzma:24mb:normal:20:mc5:lc5:pb1:h64m` (was
`16mb:normal:16:mc4:lc4`, now only for blocks over 96 MB), new `jNbinary [3]`.

The one-stream blocks made the ht4 multi-threaded finder the bottleneck: its LZ thread did the
hash2/hash3 mixing of every position (12 % of the samples of exe `-m4` T4) while the BT thread
had less work. Now in ht4 the BT thread does the mixing (`MtBtGetMatches`; the hash2/hash3 tables
belong to it and it normalizes them with the rows) and the LZ thread only copies each position's
list (`MtHtGetMatches`/`MtHtSkip`). Same bytes as one thread (tests/lzma_enc.sh multi-thread ==
one thread, with normalization; archives of exe/text/prose with `-mt1` and `-mt4` identical);
lzma alone on exe, 4 threads: 11.86 -> 10.25 s. bt4 is unchanged.

Size, PArc − FreeArc (main `40e9df5` -> this branch; every cell the change touches):

| set | level | T | main | now |
|---|---|---|---:|---:|
| exe | `-m3`/`-m4`/`-m5` | 4 | +0.50/+0.71/+0.71 % | −1.80/−1.11/−0.92 % |
| exe | `-m3`/`-m4` | 1 | +0.07/+0.18 % | −0.51/−0.59 % |
| TILIN | `-m3`/`-m4` | 1 | +0.20/+0.09 % | −0.85/−1.34 % |
| TILIN | `-m3` | 4 | −2.07 % (final3) | −2.37 % |
| text | `-m3`/`-m4` | 1 | −3.18/+0.95 % | −3.23/−0.06 % |
| text | `-m3`/`-m4`/`-m5` | 4 | −9.83/−1.99/+0.44 % | −9.92/−2.19/+0.21 % |
| document | `-m3`/`-m4` | 1 | −3.17/−2.67 % | −3.19/−2.82 % |
| document | `-m3`/`-m4`/`-m5` | 4 | −6.39/−5.32/−0.59 % | −6.50/−5.43/−0.49 % |
| prose | `-m3`/`-m4` | 1 | −5.11/−0.40 % | −5.11/−0.44 % |
| prose | `-m3`/`-m4`/`-m5` | 4 | −4.69/−2.28/−0.20 % | −4.70/−2.30/−0.22 % |
| table | `-m3`/`-m4` | 1 | −11.13/−6.79 % | −11.92/−7.82 % |
| table | `-m3`/`-m4`/`-m5` | 4 | −12.19/−6.96/−8.55 % | −13.56/−6.96/−8.55 % |

`-m1`/`-m2`, `-m5` T1 and `-m6`…`-mx` are byte-identical (checked on exe/text/document `-m1`,
`-m2`, `-m6` T4). The only cell that got larger is document `-m5` T4 (33,461,415 -> 33,495,481,
still −0.49 %); text `-m5` T4 is still a loss (+0.21 %, grouping: see TODO.md).

Compression time, best of 3, PArc / FreeArc, both pinned to the same 4 cores and interleaved
(the machine was shared: absolute times vary ±20 % between runs, the pairs do not; TILIN T1 one
run each):

| set | T4 `-m3` | T4 `-m4` | T4 `-m5` | T1 `-m3` | T1 `-m4` |
|---|---|---|---|---|---|
| exe | 9.46 / 11.59 | 10.41 / 14.16 | 16.43 / 20.67 | 9.90 / 13.09 | 16.05 / 19.28 |
| text | 5.14 / 6.35 | 9.37 / 12.98 | 10.52 / 21.69 | 9.11 / 10.40 | 15.48 / 20.20 |
| document | 4.91 / 5.93 | 5.85 / 8.16 | 11.81 / 14.74 | 4.77 / 8.16 | 9.45 / 12.00 |
| prose | 0.48 / 1.56 | 1.00 / 2.31 | 2.66 / 3.51 | 1.78 / 2.15 | 2.62 / 3.12 |
| table | 11.95 / 22.92 | 14.78 / 37.20 | 17.30 / 43.17 | 29.48 / 48.44 | 43.84 / 82.96 |
| TILIN | 54.3 / 96.1 | (4x4, unchanged) | (unchanged) | 156.4 / 319.5 | 305.6 / 419.6 |

Decoding stays faster in every cell above (one stream decodes in one thread: exe `-m4` T4 2.6 s
vs 3.6 s, text `-m4` T4 1.3 vs 3.1 s).

Base64 in text (same day): prose `-m6`…`-mx` was +0.19 % because files that are text by name
and by the detector but carry encoded binary (a JPEG as a `data:` URI in `example.htm`/`.html`,
Post-it ink in `TIMREL*.txt`, PEM keys, vCard photos, license blobs) went to ppmd, where in a solid
block they cost more than lzma takes for them (moving `example.htm`+`.html` alone out of the prose
text block: −16 KB; with the Post-it notes −31 KB). FreeArc put RTF with pictures in its lzma
block, but with PArc's codecs that split is worse (+7 KB; hex dumps suit ppmd). The detector now
measures the bytes in runs of 40+ base64 characters that mix lower and upper case, digits and a
letter beyond `f` (not words, numbers or hex); a chunk that would be `$text` with at least
32/1024 of them answers `base64`, and when the text chain is ppmd (`-m4`/`-m5` with 1 thread,
`-m5` with 4, `-m6`…`-mx`) those files get their own block with the default chain. Its own block
and not the binary one: the big binary block of `text` swings by ±0.6 % when a few hundred KB are
added to it (LZMA's parse falls into one of two modes on that data; xz does the same), which
made the same move +0.25 % there. Not with bwt (`-m2`, `-m3`, `-m4` T4): +0.1…+0.9 %. Sizes,
PArc − FreeArc (other sets and TILIN unchanged; all times still faster than FreeArc):

| set | levels | T | before | now |
|---|---|---|---:|---:|
| prose | `-m6`…`-mx` | 1, 4 | +0.19 % | −0.87 % |
| prose | `-m5` | 1 / 4 | −0.29/−0.20 % | −1.06/−1.10 % |
| prose | `-m4` | 1 | −0.40 % | −0.97 % |
| text | `-m6`…`-mx` | 1, 4 | −0.09…−0.11 % | −0.41…−0.43 % |
| text | `-m5` | 1 / 4 | +0.25/+0.44 % | −0.06/+0.12 % |
| text | `-m4` | 1 | +0.95 % | +0.62 % |

Integrated (`vsfa-integrated` = main + `vsfa-exe` + `vsfa-prose` + `vsfa-decode`), full matrix
vs FreeArc 0.67.1 (5 sets x 2 passes + TILIN, `-m1`…`-mx`, T1/T4, 12 slots of 4 cores, both tools
interleaved): every cell wins on size, including the former losses text `-m4` T1 (−0.37 %),
`-m5` T1 (−0.06 %), `-m5` T4 (−0.14 %, the two changes together), prose `-m6`+ (−0.87 %), exe
`-m3`…`-m5` and TILIN `-m3`/`-m4` T1. The only cells the loaded matrix showed as lost were
compression time of text `-m4` T1 (17.81 vs 17.14 s) and `-m6` T1 (38.84 vs 38.61 s); re-measured
serially, pinned, best of 3, they win (15.66 vs 18.68 s, 33.26 vs 40.82 s). Thinnest margins left:
text `-m5` T1/T4 size (−0.06/−0.14 %), TILIN `-m6`…`-m8` size (−0.05…−0.11 %), prose `-m8` T4
decode. Table and details: `/mnt/IA_LAB/agentes/PArc/vsfa/agents/integrate/final.md`.

Measured with `tests/bench_vs_freearc.sh` on four corpora (5–43 MB): text, binaries, mixed
and 3,000 small files. Both use 4 threads (`PARC_THREADS=4`, `-mt4`); time is the best of two
runs. PArc wins on size at **every** level on all four. Total-size delta (PArc − FreeArc;
negative = PArc smaller):

| level | text | binaries | mixed | 3,000 small files |
|---|---|---|---|---|
| `-m1` | −14.0% | −10.2% | −9.7% | −17.8% |
| `-m2` | −3.9% | −13.5% | −9.1% | −10.2% |
| `-m3` | −2.9% | −7.4% | −5.0% | −4.8% |
| `-m4` | −4.5% | −2.8% | −2.5% | −5.4% |
| `-m5` | −1.3% | −0.9% | −0.9% | −0.5% |
| `-m6`…`-m9` | −1.0% | −0.2% | −0.3% | −0.3% |
| `-mx` (fast decode) | −1.0% | −0.2% | −0.4% | −0.3% |
| `-mxx` (CM, lpaq1 port; the own `cm` of 2026-11-23 is smaller still, see below) | −16.1% | −8.2% | −8.2% | −7.5% |

Speed on the 44 MB mixed corpus (wall-clock; FreeArc includes Wine startup):

| level | PArc | FreeArc | | level | PArc | FreeArc |
|---|---|---|---|---|---|---|
| `-m1` | 0.99 s | 1.68 s | | `-m6` | 6.28 s | 10.28 s |
| `-m2` | 1.39 s | 2.44 s | | `-m7` | 6.06 s | 10.32 s |
| `-m3` | 2.93 s | 3.97 s | | `-m8` | 5.80 s | 10.29 s |
| `-m4` | 4.63 s | 6.21 s | | `-m9` | 5.93 s | 10.60 s |
| `-m5` | 4.03 s | 8.60 s | | `-mx` (fast) | 5.62 s | 10.48 s |

`-mx` replaces CM with PPMd/LZMA: it is still smaller than FreeArc `-mx` and decompresses
about 12× faster than the old CM path on the mixed corpus (31 s → 2.5 s). Decompression
of `-mxx` is 5–40× slower than `-mx` depending on the corpus, in exchange for 7.5–16.1%
smaller archives. Size margins at `-m5`/`-m6` are small (0.3–0.9%), so other data may end
up close.

What makes this possible (all inside `.parc`; the codecs are unchanged):

- **Buffered output**: `TStreamSink` accumulates 64 KB before writing. Codecs emitted many
  small pieces (especially PPMd's range coder) and ~14% of the time went into `write`. PPMd on
  20 MB of text dropped from 4.6 s to ~2.7–3.5 s (FreeArc: 2.86 s).
- **LZMA `fast`**: since 2026-11-23 the SDK's `GetOptimumFast` with own thresholds (FreeArc's
  additions, ported earlier, were removed; see "LZMA encoder without FreeArc code" below).
- **LZMA `ht4`**: since 2026-11-23 PArc's own row finder (FreeArc's hash-table finder, ported
  earlier, was removed). Streams are standard LZMA: 0.0.2 decodes them.
- **LZMA decoder fast path**: whole symbols are decoded without input checks while 20 or more
  input bytes remain (LzmaDec style); the literal and match symbols are x86-64 assembler with a
  Pascal fallback (i386, or `-dPARC_NOASM`). The stream tail and truncated/corrupt input take
  the old path, and `tests/test_lzma_diff` checks that both decoders give identical output and
  errors on valid, truncated and corrupted streams.
- **Tornado encoder**: every `tor:1`…`tor:16` combination runs a loop specialized for its
  match finder and coder (no virtual calls), with the same stream as FreeArc. On x86-64,
  `tor:1`…`tor:4` spans are assembler, `tor:5`/`tor:6` split match finding and arithmetic
  coding into two assembler passes, and the optimal parser (`tor:11`…`tor:16`) prefetches
  like FreeArc;
  `-dPARC_NOASM`/i386 use Pascal loops. `4x4:tor` reuses its engines between blocks, and the
  decoder has fast loops for `c1`/`c2` too. All `tor:` options (`l`, `p`, `s`, `x`, `u`, `t`,
  `ah`, `al`, `fb`) now reach the encoder (they used to be dropped from the stored method).
  512 MB of TILIN, one thread, compress CPU: `tor:1` 5.4 → 1.8 s (FreeArc 2.7), `tor:3`
  6.4 → 5.0 s (6.5), `tor:5` 18.4 → 14.4 s (23.4), `tor:6` 23.9 → 20.4 s (40.4).
- **FreeArc's own Tornado encoder (C++) where it is faster**: `build.sh` compiles
  `reference/freearc-0.67/Compression/Tornado` with g++ (linux64) or MinGW-w64 g++ (win64/win32,
  libgcc/libmingwex static; the `.exe` imports the same system DLLs as before) through `src/parc_torglue.cpp`
  (`extern "C"`, no exceptions across the boundary, `CHECK` → error code, out of memory →
  `EOutOfMemory`, per-call `compress_all_at_once` for 4x4 threads). A single-stream `tor` runs
  it in its own thread that hands the turn back and forth with the caller, so only one of the
  two is busy. Chosen per method by measurement (compress CPU, one thread, minimum of 3–6 runs
  on 128 MB of TILIN, the `text` and `exe` sets): the C++ wins at `tor:10` (combination 8:
  0.85–1.00× the Pascal time; its Pascal engine was removed) and in the optimal parser with
  CachingMatchFinder<6> and rows ≥ 64 (`tor:15`: 0.73–0.95×). Everywhere else the Pascal/asm
  engine is faster or equal (C++ 0.98–2.1× at `tor:1`…`9`, `11`…`14`, `16`; 1.04–2.2× in `4x4:tor:5/6/7/12`
  with 4 threads, where Pascal reuses its engines). `PARC_TORENC=c|pas` forces one of them.
  `src/parc_torglue.patch` caps the optimal parser's repdist match at bufend while reads are
  pending (FreeArc's encoder can write archives that fail `t`, see above) and leaves FreeArc's
  decoder out. `tests/run_tornado_tests.sh` checks that both encoders produce FreeArc's stream
  byte for byte (oracle `tor64`) and fuzzes the options through the C++ one.
  128 MB of TILIN, one thread, compress CPU (41af3bc → now, FreeArc `-mt1`): `tor:10`
  98.0 → 81.6 s (88.2), `tor:15` 70.7 → 32.9 s (34.7).
- **LZMA encoder (`normal`/`max`)**: the bt tree walk and the literal coder are x86-64
  assembler (Pascal fallback), the bt4/ht4 match finders prefetch two or three positions ahead
  (hash head, first tree node, its children), and the optimal parser drops two SDK 18+ speed
  shortcuts that cost ratio (it always prices the literal, tries the short rep like SDK 9.x) and
  refreshes prices every 32 matches. `normal` and `max` are now smaller than FreeArc's.
- **LZMA multi-thread match finder** (port of LzFindMt, `normal`/`max` only). bt4 and (since
  2026-11-23) the own ht4: same output as one thread (ht4: 2 threads, the BT thread searches the
  rows). Threads: `TLzmaEncParams.NumThreads` = 1 (one thread), 2 (compressing thread
  + a BT thread that also hashes) or 3 (+ a separate hash thread, like the SDK; the hash
  thread is light); 0 = automatic: the per-thread grant `LzmaEncThreadGrant` if a caller set
  one, otherwise this block's share of the global thread budget (`ThreadShare`, at least 2),
  and one thread inside 4x4 or with a one-thread budget. The match-finder threads take tokens
  from the global budget while they work, so PARC_THREADS is never exceeded.
  `LzmaEncMaxThreads(P)` tells how many threads a stream can use (3 for bt4, 2 for ht4, else
  1) and `LzmaEncThreadsFor(P)` how many it would take now. `tests/lzma_threads.sh` checks
  the thread peak under `PARC_THREADS`.
- **4x4 and nearly random blocks**: see "Own `4x4` replacing FreeArc's (2026-11-23)" below (noise
  cells stored apart in mixed records).
- **Solid blocks like FreeArc**: without `-s` there is no size cap (only the cuts that `dict`/
  `grzip`/`lzp`/`tta`/`mm` need and the file groups). The old automatic cap (64 MB for
  `-m1`…`-m3`, 32 MB above) predates 4x4/LZMA threads inside a block and cut the repeats between
  files: document set `-m6` 43.8 -> 36.6 MB (FreeArc 36.6 MB), exe set `-m6`…`-m9` -1.9 %,
  `-m1` -1 to -15 %.
- **GRZip adaptive LZP**: BWT blocks of 4 MB or more use `l64/h22` (fewer, longer matches); small blocks keep the fast LZP parameters. The choice is stored in each block's mode, so old decoders remain compatible. This makes `-m4` 1.2–1.4% smaller on text and many small files.
- **Even 4x4 blocks** (`Balance4x4` in `parc_encoders`, applied with the dictionary limit):
  with 2+ threads, a 4x4 of LZMA without its own `:b` whose `J = ceil(S/B)` jobs are fewer
  than the threads and whose last block is nearly full (equal blocks at most 1/8 smaller)
  splits the solid block into J equal blocks (`4x4:b<kb>` in the stored method). REP shrinks
  the stream before 4x4: the document set's 66 MB binary block became 24+23 MB, two jobs on
  four threads (9.9 s at `-m4`); now 22+22+3, 5.3 s. With J >= N, or a small last block,
  nothing changes: smaller blocks only cost ratio there (executables +0.05..0.7 %).
- **Presets by thread count** (then `src/parc_presets_data.inc`; since 2026-11-24 the preset table of `src/parc_presets.pas`): like
  FreeArc's `-mtN`, the `(a|b)` alternatives follow `PARC_THREADS`: one thread uses
  single-stream methods, 2+ threads the 4x4 ones. Binaries (FreeArc's method in brackets):
  `-m1` `rep+tor:4:h4m` [`tor:4`] / `rep+4x4:tor:3` [same]; `-m2` `rep+exe+delta+tor:6`
  [no delta] / `4x4:tor:5`; `-m3` `lzma:96m:fast:mc6:lc4` [`mc4`] /
  `4x4:lzma:16mb:normal:16:mc4:lc4` [`4x4:lzma:96mb:fast:mc4`, one block on 100 MB]; `-m4`
  `lzma:96m:normal:16:mc8:lc4` / `4x4:lzma:24mb:normal:20:mc6:lc5:pb1`; `-m5`
  `lzma:96m:normal:32:bt4:mc8:lc4` [ht4 `mc32`] / `4x4:lzma:24mb:normal:32:bt4:mc8:lc4`. Files
  of the `$compressed` group (by extension at `-m1`) are no longer stored at `-m1`: they go
  with the rest (with threads, 4x4 stores the random pieces).
  `-m6`…`-m9` keep FreeArc's methods, and `-mx` is `-m9` again, as in FreeArc (its own
  `x$text`/`x$binary` with PPMd 20/1 GB and a 64 MB REP window were larger: document set
  +0.05 %). Text: GRZip with adaptive blocks (`:a`, FreeArc's reads end up cutting its
  blocks too) at `-m2`/`-m3`/`-m4` with threads, `dict+lzp:32+grzip:m3:a` at `-m3`, PPMd
  8/192 MB at `-m4`, 13/192 MB at `-m5`, 12/192 MB (`4x4`) at `-m5` with threads, and
  `dict:m800:s250:75%`, 90% LZP and PPMd 18/512 MB for `-m6`+. `*.pak` left the
  `$compressed` group (FreeArc's `find_type` sends them to `$precomp`, i.e. compressed).
  Measurements and the remaining losses: TODO.md, "Presets retune".
- **Context mixing (`cm`)**: (since 2026-11-23 PArc's own CM, see "Own context mixing" below;
  what follows is the history of the lpaq1 port it replaced) lpaq1-style model ported to Pascal and used by `-mxx` on text and
  binaries (`-mxx` text: 1.81 MB vs 2.16 MB for FreeArc on the 20 MB corpus; binaries: 5.45 MB
  vs 5.93 MB). It stores incompressible blocks raw, and `-O3` plus hot-loop optimisations
  brought 20 MB text from ~31 s to ~22 s. Independent data blocks are compressed in
  parallel at every level (mixed corpus `-m9`: ~8.8 s -> ~6.3 s; `-m5`: ~7.1 s -> ~4.3 s;
  `-mxx`: ~46 s serial -> ~32 s). `-mx` uses PPMd/LZMA instead, so it compresses and
  decompresses much faster.
- **Verification (`t`)** verifies independent blocks in parallel: mixed corpus ~3.5 s ->
  ~2.5 s at `-m6`, and ~48.5 s -> ~32.6 s at `-mxx`.
- **Extraction (`x`/`e`)** decodes independent blocks in parallel and each worker writes its
  files directly (no temp files, no 2 GB limit): random 2 GB 17–21 s -> 3.5–4 s, 2.2 GB of
  already-compressed files 19 s -> 6.2–6.6 s (FreeArc 8.8 s), 35k small files 3.2 s -> 1.5 s.
  `-mx` verifies/extracts in ~2.5 s on the mixed corpus.
- **Container I/O**: parallel compression writes each block once (the block in turn goes
  straight to the archive, the rest wait in a bounded memory budget); solid-block planning,
  the update merge and the directory index are no longer quadratic (35k files `-m1`: 20 s ->
  12 s with 1 thread, 11 s -> 4 s with 4); file enumeration does one `lstat` per entry on
  Unix; CRC-32 uses PCLMULQDQ on x86-64 (~18 GB/s, tables ~2 GB/s).
- **Global thread budget** (`parc_parallel`): `PARC_THREADS=N` (default: cores, at most 64)
  is the maximum number of threads *working* at the same time in the whole process. There are
  N tokens; the main thread starts with one, pool threads take one per job, the LZMA match
  finder threads hold one while they run. A thread that blocks on another thread (a job, a
  match-finder semaphore, LZMA input) gives its token back while it waits and gets it back
  with priority over new jobs; a job nobody has started yet is run inline by the thread that
  waits for it, so nested pools (blocks -> 4x4/grzip/REP hashing -> LZMA MT) cannot deadlock
  and degrade to fewer threads. Pools are sized from the caller's share (`ThreadShare`:
  the whole budget at the top, `N div workers` inside a block job) and 4x4/grzip grow while
  tokens are free (`TJobPool.CanGrow`), so tokens go to the inner pools of one huge block or
  to the block level when there are many blocks. Verify/extract/compress main threads only
  collect results and hold no token while they wait. `tests/thread_budget.py` samples
  `/proc/<pid>/task/*/stat`: p99 of threads in R <= N and CPU/wall <= N + 0.3.
  The preset alternatives `(a|b)` are picked by N too (like FreeArc's `-mtN`).
  LZMA joins the budget through `LzmaEncThreadsFor` (see the multi-thread match finder
  above): 4x4 jobs set `LzmaSingleThreadHere` (one thread per block), the MT threads take a
  token with `BudgetEnter`/`BudgetLeave` and the semaphore waits give it back with
  `BudgetWaitBegin`/`End` (also the 2-thread mode's inline hash, run by the BT thread).
- **Deterministic output**: the same binary, input and `PARC_THREADS` always write the same
  archive (`tests/determinism.sh`). Different N may differ only through the preset
  alternatives `(a|b||c)` (N=1, 2, ≥3) and the 4x4 block size
  for fast inner methods (see block scheduling below); otherwise, with the same method string,
  every codec gives the same stream for any N.
- **Block scheduling under the budget** (branch perf3/sched):
  - Planning: grouping the sorted runs by method was quadratic (an insertion sort that split
    both method strings on every comparison: thousands of runs with many small files); now the
    few distinct methods are sorted and the runs bucketed. File-type detection (`GroupType`,
    which opens and samples files) runs per extension run in the thread pool. Same archives.
  - Solid blocks go into the archive **largest first** (LPT): the threads start with what takes
    longest and the run ends with small blocks; `t`/`x` submit blocks in archive order, so they
    get the same order. Only block order (and listing order) changes; not on updates that copy
    or re-read old blocks. The sort is a stable merge sort of indexes with one permutation of
    the groups (`SortGroupsBySize`, O(G log G): with `-s-` there is one group per file);
    `tests/block_order.sh` checks the order, its stability and the round trip.
  - `4x4` with a fast inner method (`tor`, `lz4`, `lzma:fast`) and no explicit `b<size>`:
    if everything being compressed (`Enc4x4TotalHint`) gives fewer than 3 blocks per thread,
    blocks shrink to that (whole MB, down to a quarter, at least 1 MB); and near the end of
    each solid block (less than two blocks of input left, from `Enc4x4BlockHint`) each new
    4x4 block is a quarter of what is left, down to a quarter block, so a solid block ends with
    several small pieces instead of one or two big ones. Both depend only on the data and on
    `PARC_THREADS` (and are off with 1 thread): **archive bytes depend on N** (they already did
    through the `(a|b)` presets) but are identical across runs with the same N.
  - LZMA `bt4` (same output with any number of threads) always uses its 3 threads when the
    budget has 3 or more, even if the block's share is smaller: the threads hold tokens only
    while they work, so the last block picks up the tokens the others leave.
  - Tried and dropped: a pipe stage that runs a decoder in its own thread (ppmd | lzp,
    lzma | delta+exe+rep): no gain, lzp and dict decode whole blocks (lzp reads its match
    lengths from the end of the block) and lzma's consumers are cheap; letting the 4x4 writer
    queue grow while its oldest block runs (instead of waiting for it): no measurable gain.
- **Directory**: mtime in ns is stored losslessly as zigzag VInt deltas (tag 7) or, when it
  is smaller, as the sub-second part only on top of the `Time` column (tag 8): 6–10 % smaller
  directories with random nanoseconds.
- Recovery is Reed-Solomon only; the `.arc` XOR scheme is gone.

## Own `dict` replacing FreeArc's Dict (rounds 4–5, 2026-11-27 / 2026-12-17)

`parc_dictenc.pas` (the port of FreeArc's Dict encoder) is deleted and `parc_dict.pas` is
rewritten: PArc's own dictionary preprocessor, written from the method strings, the presets and
the black-box output of the old filter (its dictionaries and coded text were dumped and studied;
its code was not read). Stream v3 in [FORMATO-PARC.md §6.14](formato/FORMATO-PARC.md); old `dict`
blocks no longer decode. Rounds 1–3 (branch `worktree-agent-a9000da7ce283bc54`, a token/substring
design) are not used; their decoder layout (codes, prefixes, escape, front-coded entries) was
kept as the starting point of the format.

What it does (details in §6.14): the block is cut into blank and non-blank runs; the candidate
entries are prefixes of the distinct runs and, after greedy longest-match re-parsing rounds, the
strings that start where the parse left literals; one-byte codes go to entries by count × min(length
− cost, cap) (frequency counts more than length), two-byte codes by count × (length − 3); codes
come from unused byte values and then rare ones (escaped), both entries and codes in byte order.
The parameters depend on the codec that follows dict in the chain (`SetTail`, like `orep`'s):

| profile (back end) | two-byte groups | one-byte cap | rare values | rounds | space joins word | capitals |
|---|---:|---:|---:|---:|---|---|
| `lzma` (also inside `4x4`) | 128 | 3 bytes | ≤ Len/120000 | 2 | no | no |
| `plz`, `lz4` | 32 | 2.5 bytes (code cost 1.5) | ≤ Len/60000 | 1 | yes | no |
| `ppmd` | 4 | 4 bytes | ≤ Len/26000 | 1 | no | yes |
| `cm` | 4 | 4 bytes | ≤ Len/60000 | 1 | no | no |
| `bwt` | 16 | 4 bytes | ≤ Len/26000 | 1 | no | no |

When fewer than 32 code bytes come out of that (a block that uses nearly every byte value), all
profiles but `plz`/`lz4` also take the rarest values up to Len/800. Candidate prefixes come all
at once only from runs seen 4 times or more; at most 1 M candidates.
Blocks over 32 MB choose their dictionary from 32 one-megabyte chunks spread over the block (the
whole block is coded). The `N%` of the method string is kept (N + 15 % for ppmd, cm and bwt, whose
lighter dictionaries replace less).

How it was tuned: on the presets' own dict blocks (`textblock.sh`/`mkcells.sh` rebuild, from an
archive made by the old build, the exact files of the solid block that dict sees, in archive
order, and its canonical chain), each cell's dict + back end in memory, old vs new; the earlier
per-type tars and in-memory directory tars were misleading (other block composition; BWT's 8 MB
blocks make a few KB of difference move the result by ±3 %).

Baseline first (main `a05b8a6`, same sets, presets as they are): the old dict against the same
presets with dict removed from every text chain (a build with `dict…+` cut out of
`parc_presets.pas`; nothing committed). Dropping dict costs little on the mixed text set at the
ppmd/cm/lzma-max presets (it even gains there: −0.27 … −0.64 % at -m5, -m9, -m9x, -mxx) but a lot
on prose and with the LZ chains: prose +3.6 % (-m3), +4.3 % (-m3x), +10.5 % (-m4x), +7.0 % (-m5d),
+2.5 % (-m9x), +2.0 % (-m4), +1.2 % (-m5), +0.7 % (-m9), +1.0 % (-mxx); text +2.4 % (-m4x),
+0.5 % (-m3, -m4), +0.3 % (-m3x), +0.2 % (-m5d). Removing dict outright is therefore not a
tenths-of-a-percent option for prose (`logs/ab_base.csv`).

Each preset's dict block alone (the exact block and canonical chain of the old archive; dict +
its back end in memory; bytes of that block; `scripts/cells.sh` in the work folder; measured
before the last change of the lzma profile, whose cells are in the preset table below):

| block | preset (T) | chain after dict | old | new | Δ |
|---|---|---|---:|---:|---:|
| prose 16.4 MB | -m3 (1) | `bwt:8mb:m1` | 3,399,178 | 3,489,496 | **+2.66 %** |
| prose | -m3x (1, 4) | `plz:5` | 3,296,472 | 3,296,391 | −0.00 % |
| prose | -m4 (1) | `lzp+ppmd:8` | 2,839,144 | 2,831,505 | −0.27 % |
| prose | -m4x (1) | `lzma:normal:16` | 3,070,052 | 3,024,297 | −1.49 % |
| prose | -m4x (4) | `4x4:lzma` | 3,073,767 | 3,026,306 | −1.54 % |
| prose | -m5 (1) | `lzp+ppmd:13` | 2,830,087 | 2,822,163 | −0.28 % |
| prose | -m5 (4) | `lzp+4x4:ppmd:12` | 2,831,764 | 2,820,239 | −0.41 % |
| prose | -m5d (1) | `orep+delta+lzma` | 3,009,117 | 2,991,521 | −0.58 % |
| prose | -m5d (4) | `orep+delta+4x4:lzma` | 3,010,201 | 2,992,814 | −0.58 % |
| prose | -m9 (1, 4) | `lzp+ppmd:18` | 2,829,739 | 2,820,467 | −0.33 % |
| prose | -m9x (1, 4) | `lzma:bt4:128` | 2,984,976 | 2,983,868 | −0.04 % |
| prose 16.3 MB | -mxx (1, 4) | `lzp+cm` | 2,456,606 | 2,454,707 | −0.08 % |
| text 33.4 MB | -m3 (1) | `bwt:8mb:m1` | 5,129,008 | 5,143,221 | **+0.28 %** |
| text 53.1 MB | -m3x (1, 4) | `plz:5` | 8,912,315 | 8,890,576 | −0.24 % |
| text 53.1 MB | -m4 (1) | `lzp+ppmd:8` | 8,110,108 | 8,069,070 | −0.51 % |
| text 53.1 MB | -m4x (1) | `lzma:normal:16` | 7,899,470 | 7,771,404 | −1.62 % |
| text 53.1 MB | -m4x (4) | `4x4:lzma` | 7,892,852 | 7,771,936 | −1.53 % |
| text 53.1 MB | -m5 (1) | `lzp+ppmd:13` | 8,006,913 | 7,910,234 | −1.21 % |
| text 53.1 MB | -m5 (4) | `lzp+4x4:ppmd:12` | 7,967,409 | 7,915,888 | −0.65 % |
| text 53.1 MB | -m5d (1) | `orep+delta+lzma` | 7,701,253 | 7,538,713 | −2.11 % |
| text 53.1 MB | -m5d (4) | `orep+delta+4x4:lzma` | 7,730,280 | 7,573,613 | −2.03 % |
| text 43.6 MB | -m9 (1, 4) | `lzp+ppmd:18` | 6,652,406 | 6,626,099 | −0.40 % |
| text 43.6 MB | -m9x (1, 4) | `lzma:bt4:128` | 6,322,396 | 6,265,393 | −0.90 % |
| text 42.3 MB | -mxx (1, 4) | `lzp+cm` | 4,874,288 | 4,836,682 | −0.77 % |
| document 15.9 MB | -m5 (4) | `lzp+4x4:ppmd:12` | 5,095,183 | 5,115,478 | **+0.40 %** |

(-m3 and -m4 at T4 use the `exNt` chains, without dict.)

Presets through `parc` (text 99 MB / 3,261 files, prose 18 MB, document 69 MB as directories;
old = main `a05b8a6`, new = this branch; best of 3, 2 jobs at a time on 4-core slots, `parc t`
for decompression; RSS = peak of the process; "no dict Δ" = the baseline build without dict):

| set | preset | T | old size | new size | Δ | no dict Δ | comp old / new (s) | dec old / new (s) | comp RSS old / new (MB) | dec RSS old / new (MB) |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| text | -m3 | 1 | 15,168,022 | 15,197,373 | +0.19 % | +0.47 % | 6.92 / 7.40 | 2.98 / 3.06 | 109 / 110 | 85 / 85 |
| text | -m3 | 4 | 14,578,554 | 14,578,554 | +0.00 % | +0.00 % | 3.34 / 3.25 | 0.73 / 0.69 | 154 / 156 | 95 / 95 |
| text | -m4 | 1 | 14,764,446 | 14,723,408 | -0.28 % | +0.51 % | 11.40 / 11.72 | 4.94 / 5.29 | 318 / 335 | 340 / 318 |
| text | -m4 | 4 | 14,379,655 | 14,379,655 | +0.00 % | +0.00 % | 5.22 / 5.28 | 1.04 / 1.04 | 169 / 169 | 84 / 86 |
| text | -m5 | 1 | 14,387,186 | 14,290,507 | -0.67 % | -0.54 % | 15.94 / 16.17 | 5.57 / 5.94 | 369 / 369 | 365 / 344 |
| text | -m5 | 4 | 14,361,677 | 14,310,156 | -0.36 % | -0.41 % | 7.73 / 7.68 | 3.21 / 2.92 | 669 / 682 | 319 / 358 |
| text | -m9 | 1 | 14,095,114 | 14,068,807 | -0.19 % | -0.38 % | 26.97 / 25.31 | 5.36 / 5.04 | 678 / 690 | 698 / 677 |
| text | -m9 | 4 | 14,095,114 | 14,068,807 | -0.19 % | -0.38 % | 12.04 / 11.98 | 4.73 / 5.00 | 1042 / 1053 | 699 / 678 |
| text | -m3x | 1 | 16,338,044 | 16,316,305 | -0.13 % | +0.32 % | 6.15 / 6.00 | 0.87 / 0.81 | 189 / 153 | 119 / 94 |
| text | -m3x | 4 | 15,600,047 | 15,578,308 | -0.14 % | +0.33 % | 3.77 / 3.90 | 0.48 / 0.48 | 296 / 273 | 170 / 144 |
| text | -m4x | 1 | 14,550,394 | 14,469,545 | -0.56 % | +2.35 % | 12.74 / 13.66 | 1.23 / 1.21 | 165 / 131 | 139 / 108 |
| text | -m4x | 4 | 14,454,974 | 14,363,683 | -0.63 % | +2.03 % | 6.83 / 7.19 | 0.87 / 0.68 | 273 / 284 | 127 / 102 |
| text | -m9x | 1 | 13,755,452 | 13,717,255 | -0.28 % | -0.27 % | 30.10 / 30.27 | 1.23 / 1.17 | 480 / 479 | 122 / 98 |
| text | -m9x | 4 | 13,755,452 | 13,717,255 | -0.28 % | -0.27 % | 12.07 / 12.49 | 0.70 / 0.65 | 790 / 831 | 169 / 146 |
| text | -m5d | 1 | 14,081,462 | 13,955,288 | -0.90 % | +0.18 % | 19.16 / 19.91 | 1.32 / 1.26 | 370 / 389 | 175 / 148 |
| text | -m5d | 4 | 14,124,501 | 14,021,158 | -0.73 % | +0.73 % | 9.40 / 10.09 | 0.83 / 0.77 | 710 / 665 | 155 / 178 |
| text | -mxx | 1 | 12,523,674 | 12,486,068 | -0.30 % | -0.64 % | 54.99 / 59.02 | 35.46 / 38.17 | 445 / 445 | 203 / 199 |
| text | -mxx | 4 | 12,523,674 | 12,486,068 | -0.30 % | -0.64 % | 33.18 / 36.54 | 32.56 / 36.02 | 896 / 915 | 465 / 469 |
| text | -mex5 | 1 | 14,361,677 | 14,310,156 | -0.36 % |  | 15.74 / 15.81 | 5.22 / 5.45 | 338 / 338 | 225 / 229 |
| text | -mex5 | 4 | 14,361,677 | 14,310,156 | -0.36 % |  | 7.58 / 7.47 | 3.10 / 2.89 | 662 / 682 | 317 / 359 |
| prose | -m3 | 1 | 3,443,839 | 3,534,157 | +2.62 % | +3.59 % | 1.84 / 1.89 | 1.11 / 1.15 | 51 / 42 | 34 / 30 |
| prose | -m3 | 4 | 3,671,378 | 3,671,378 | +0.00 % | +0.00 % | 0.44 / 0.42 | 0.31 / 0.33 | 48 / 50 | 29 / 31 |
| prose | -m4 | 1 | 2,881,999 | 2,874,360 | -0.27 % | +2.00 % | 2.14 / 2.22 | 1.64 / 1.75 | 153 / 153 | 159 / 165 |
| prose | -m4 | 4 | 3,565,703 | 3,565,703 | +0.00 % | +0.00 % | 0.72 / 0.72 | 0.48 / 0.47 | 42 / 42 | 28 / 27 |
| prose | -m5 | 1 | 2,871,830 | 2,863,906 | -0.28 % | +1.17 % | 2.46 / 2.48 | 1.95 / 1.98 | 217 / 227 | 224 / 223 |
| prose | -m5 | 4 | 2,873,681 | 2,862,156 | -0.40 % | +1.04 % | 1.99 / 2.06 | 1.64 / 1.60 | 232 / 224 | 159 / 149 |
| prose | -m9 | 1 | 2,870,417 | 2,861,145 | -0.32 % | +0.69 % | 2.24 / 2.30 | 1.78 / 1.90 | 284 / 291 | 291 / 288 |
| prose | -m9 | 4 | 2,870,417 | 2,861,145 | -0.32 % | +0.69 % | 2.33 / 2.43 | 1.93 / 2.10 | 290 / 296 | 293 / 289 |
| prose | -m3x | 1 | 3,343,106 | 3,343,025 | -0.00 % | +4.25 % | 1.04 / 1.06 | 0.15 / 0.13 | 70 / 59 | 47 / 42 |
| prose | -m3x | 4 | 3,342,011 | 3,341,930 | -0.00 % | +4.25 % | 0.98 / 1.06 | 0.16 / 0.14 | 76 / 65 | 49 / 44 |
| prose | -m4x | 1 | 3,114,627 | 3,090,734 | -0.77 % | +10.54 % | 2.47 / 2.43 | 0.30 / 0.25 | 59 / 52 | 45 / 36 |
| prose | -m4x | 4 | 3,118,496 | 3,092,454 | -0.84 % | +10.38 % | 2.22 / 2.50 | 0.28 / 0.29 | 51 / 58 | 40 / 31 |
| prose | -m9x | 1 | 3,025,709 | 3,019,653 | -0.20 % | +2.47 % | 3.03 / 3.33 | 0.27 / 0.25 | 140 / 131 | 45 / 36 |
| prose | -m9x | 4 | 3,025,709 | 3,019,653 | -0.20 % | +2.47 % | 2.22 / 2.58 | 0.27 / 0.24 | 159 / 162 | 47 / 38 |
| prose | -m5d | 1 | 3,050,831 | 3,037,862 | -0.43 % | +7.01 % | 2.63 / 2.91 | 0.29 / 0.27 | 127 / 126 | 61 / 51 |
| prose | -m5d | 4 | 3,052,080 | 3,040,777 | -0.37 % | +6.99 % | 2.63 / 2.89 | 0.29 / 0.28 | 120 / 118 | 53 / 44 |
| prose | -mxx | 1 | 2,532,258 | 2,530,359 | -0.07 % | +0.96 % | 12.51 / 12.73 | 12.39 / 12.22 | 290 / 293 | 181 / 181 |
| prose | -mxx | 4 | 2,532,258 | 2,530,359 | -0.07 % | +0.96 % | 11.59 / 11.65 | 11.67 / 11.55 | 295 / 299 | 258 / 258 |
| prose | -mex5 | 1 | 2,873,681 | 2,862,156 | -0.40 % |  | 2.29 / 2.39 | 1.87 / 1.80 | 223 / 217 | 154 / 143 |
| prose | -mex5 | 4 | 2,873,681 | 2,862,156 | -0.40 % |  | 2.09 / 2.35 | 1.68 / 1.91 | 232 / 224 | 159 / 149 |
| document | -m3 | 1 | 34,139,742 | 34,144,717 | +0.01 % | -0.01 % | 3.72 / 3.94 | 1.75 / 1.83 | 89 / 89 | 73 / 73 |
| document | -m3 | 4 | 34,047,004 | 34,047,004 | +0.00 % | +0.00 % | 2.60 / 2.61 | 0.53 / 0.53 | 154 / 160 | 94 / 89 |
| document | -m4 | 1 | 33,863,064 | 33,854,813 | -0.02 % | +0.02 % | 8.06 / 7.91 | 3.46 / 3.24 | 192 / 197 | 182 / 172 |
| document | -m4 | 4 | 33,807,135 | 33,807,135 | +0.00 % | +0.00 % | 4.50 / 4.48 | 0.64 / 0.65 | 168 / 164 | 102 / 102 |
| document | -m5 | 1 | 33,714,100 | 33,689,975 | -0.07 % | -0.06 % | 12.16 / 12.03 | 3.89 / 3.97 | 479 / 479 | 238 / 225 |
| document | -m5 | 4 | 33,622,715 | 33,643,010 | +0.06 % | +0.11 % | 4.91 / 4.91 | 2.70 / 2.63 | 633 / 666 | 240 / 245 |
| document | -m9 | 1 | 33,379,320 | 33,374,027 | -0.02 % | -0.00 % | 18.90 / 17.96 | 3.07 / 3.07 | 538 / 538 | 194 / 168 |
| document | -m9 | 4 | 33,379,320 | 33,374,027 | -0.02 % | -0.00 % | 10.63 / 10.54 | 1.56 / 1.58 | 622 / 621 | 305 / 288 |
| document | -m3x | 1 | 34,715,623 | 34,670,321 | -0.13 % | -0.13 % | 3.41 / 3.10 | 0.68 / 0.61 | 76 / 71 | 49 / 44 |
| document | -m3x | 4 | 34,612,547 | 34,567,243 | -0.13 % | -0.13 % | 2.31 / 2.25 | 0.32 / 0.33 | 190 / 180 | 114 / 105 |
| document | -m4x | 1 | 33,999,651 | 33,916,648 | -0.24 % | -0.00 % | 7.59 / 7.70 | 0.78 / 0.87 | 75 / 75 | 44 / 44 |
| document | -m4x | 4 | 34,680,764 | 34,593,178 | -0.25 % | -0.00 % | 3.78 / 3.86 | 0.45 / 0.46 | 192 / 200 | 105 / 100 |
| document | -m9x | 1 | 33,467,669 | 33,487,259 | +0.06 % | +0.03 % | 19.20 / 18.87 | 1.59 / 1.58 | 609 / 608 | 75 / 74 |
| document | -m9x | 4 | 33,467,669 | 33,487,259 | +0.06 % | +0.03 % | 10.71 / 10.99 | 1.58 / 1.57 | 693 / 692 | 98 / 89 |
| document | -m5d | 1 | 33,671,465 | 33,694,035 | +0.07 % | -0.03 % | 13.77 / 13.51 | 1.72 / 1.71 | 479 / 479 | 118 / 118 |
| document | -m5d | 4 | 33,639,303 | 33,661,534 | +0.07 % | -0.04 % | 5.09 / 5.17 | 1.16 / 1.21 | 717 / 673 | 132 / 122 |
| document | -mxx | 1 | 33,134,097 | 32,942,504 | -0.58 % | -0.00 % | 28.16 / 29.60 | 16.99 / 16.99 | 507 / 506 | 181 / 180 |
| document | -mxx | 4 | 33,134,097 | 32,942,504 | -0.58 % | -0.00 % | 9.91 / 9.90 | 9.52 / 9.58 | 964 / 955 | 475 / 474 |
| document | -mex5 | 1 | 33,622,715 | 33,643,010 | +0.06 % |  | 12.62 / 11.82 | 4.29 / 3.91 | 346 / 346 | 160 / 159 |
| document | -mex5 | 4 | 33,622,715 | 33,643,010 | +0.06 % |  | 5.18 / 5.09 | 3.00 / 2.95 | 633 / 654 | 232 / 238 |

Status (what this branch does and does not achieve):

- **Size**: every cell ties or wins except **-m3 at T1** (dict + `bwt:8mb`): text +0.19 %, prose
  +2.6 % (the dict block alone: +0.28 % and +2.66 %). No profile tried beats the old filter there
  (light, heavy, LZ-like, PPMd-like, with or without capitals or spaces joined): BWT's 8 MB blocks
  make the result move by ±1.5 % when the input shifts by a few KB (the old filter's own result
  on that block ranges 3.38–3.46 MB when 1–500 KB are cut from the front; the new one 3.46–3.49
  MB), and on average the old one is still about 1.7 % smaller there. At T4, -m3 and -m4 use
  the `exNt` chains without dict (tie). Document set: the dict block at -m5/-mex5 (15.9 MB of
  .COM/.HLP/.DOC files in the text group, every byte value used) is +0.40 % (archive +0.1 %).
- **Compression time**: dict alone is about as fast as the old one on 50 MB blocks and up to
  ~15 % slower on 16 MB prose blocks (the whole block is analysed below 32 MB; the lzma profile
  does two re-parsing rounds). Through the presets most cells are within ±5 % (the machine's
  noise is about that); over +10 %: prose -m4x T4 (+13 %), -m9x (+10 %, +16 % at T4), -m5d T1
  (+11 %), -mex5 T4 (+12 %), text -mxx T4 (+10 %).
- **Decompression time**: the dict decoder is as fast or faster (streaming); where the new
  dictionary is lighter the back end decodes more symbols: text -mxx +8…11 %, -m4/-m5 T1 +6…7 %
  (but -m5 T4 −9 %), prose -m9 +7…9 %. Elsewhere equal or faster.
- **Memory**: the encoder keeps no second copy of the block (coded text in 1 MB chunks, then
  copied into the input buffer and emitted in one write); its tables are bounded by the 32 MB
  sample. Compression RSS through the presets is within ±5 % of the old one (up to +41 MB of
  790 MB at text -m9x T4; −35 MB at text -m3x/-m4x T1). Decompression RSS is lower almost
  everywhere (64 KB input buffer instead of the whole coded block).
- **Fresh data** (not used for tuning: 2,500 other files of the corpus `text` folder, 59 MB, and
  600 html/txt/xml/rtf/tex files of its `document` folder, 9 MB; T1, one run): text2 wins or
  ties except -m3 (+0.18 %), -m3x (+0.12 %) and -m4x (+0.11 %); the HTML-heavy prose2 loses at
  the LZ presets (-m3x +2.1 % (stored), -m4x +1.5 %, -m5d +1.4 %, -m9x +1.4 %) and -m3 (+0.8 %),
  -m4 (+0.2 %), ties -m5/-m9 and wins -mxx (−0.2 %). The profiles are fitted to the three sets
  above and do not generalise fully: markup-heavy text is where the old filter is still better.

Tests (2026-11-27, linux64, `PARC_THREADS=4`): the whole suite (`tests/*.sh` but `fixes.sh`)
passes; `bench_vs_freearc.sh` needs `ARC_EXE` (not run). `tests/dict.sh` 169 ok (it found a bug
fixed on the way: after a capital-converted block the stage could overrun the next block);
`filters_cross.sh` 180 ok (dict bytes identical on linux64/-noasm, linux32, linuxarm64, win64,
win32); `determinism.sh` 67 ok; `thread_budget.py` 83 ok, 1 failure (`srep -s-` at N=3), which
main `a05b8a6` also fails on this machine (2–3 failures there: that one and `-m3 -s-`).

Round 5 (2026-12-17, short round before the merge):

- **The -m3 loss was bwt's, not dict's.** With `a`, bwt cut every piece of a block that its
  segmenter had cut into quarters of the block size; on the prose set that cost 15–19 %
  (dict + bwt block 3,527,088 → 2,888,466 bytes without the quarters) and it moved by ±1.5 % with a
  few KB of shift, which is what made the round-4 tuning look hopeless. The quarters are gone
  (text, documents, tables and images also gain 0.1–0.4 %, time equal or lower, memory about
  the same). With whole pieces, dict's -m3 cell was +0.39 % (prose) / +0.28 % (text).
- **Small blocks.** Round 4 tuned on 16–53 MB blocks; on 3.3 MB blocks of prose, text and HTML
  (and the 4.7 MB prose2 set) every profile lost 1–6 % to the old filter. Blocks under 12 MB now
  take fewer two-byte groups and give fewer rare byte values away (lzma: 8 groups, Len/50000;
  ppmd: 1, Len/200000; cm: 2, Len/200000; plz: 8, Len/50000, one-byte code cost 2). The bwt
  profile takes 2 groups and Len/200000 at any size; the lzma profile Len/200000 on large blocks.
  Under 2 MB the ppmd, cm and bwt profiles take no two-byte entries and lzma/plz one group
  (`tests/cm.sh`, 20 copies of USO.md, 700 KB: round 4 had -m9 14,241 / -mxx 13,508 bytes against
  main's 11,320 / 10,877; now about 11,700 / 11,500).
- Dict blocks alone (two steps, the same new back end for both; 97 cells: the presets' blocks of
  text, prose, document, text2, prose2, and 7.8 MB / 3.3 MB / 1 MB cuts of prose, text and HTML,
  and the 700 KB USO.md×20 file): every large text block wins (−0.03…−2.96 %), prose at every
  size wins or ties except a few LZ/cm cells (+0.15…0.75 %); larger in 47 of 97 cells, mostly
  HTML/XML with the LZ chains (+1.5…2.9 %), HTML with the others (+0.2…0.95 %), 1–3.3 MB text
  with the LZ chains and cm (+0.05…0.74 %), the document block at -m5 T4 (+0.40 %) and the
  degenerate USO.md×20 (+1.6…7.8 %: the old filter's dictionary fits 20 identical copies better).
- Presets through `parc` (main `0298cf3` vs this branch, one run each, sets as above plus text2
  and prose2): size wins or ties in 53 of 60 cells; prose -m3 −16.1 % (T1) / −19.4 % (T4), text
  −0.06…−1.62 %, text2 −0.07…−0.81 %; losses: prose2 -m4 +0.37 %, -mxx +0.42 %, -m9x +0.31 %,
  -m4x +0.12 %, -m5d +0.08 %; document -m5 T4 / -m9x / -m5d +0.06…0.07 %. Compression time is
  within noise except the lzma chains on text (-m4x/-m9x/-m5d T1 +8…13 %, as in round 4) and
  -mxx (+8 %); decompression equal except text -mxx (+11 %, lighter dictionary, more CM work).

Tests (2026-12-18, linux64, `PARC_THREADS=4`): the whole suite (`tests/*.sh` but `fixes.sh` and
`bench_vs_freearc.sh`) passes; after the last change cm, dict, smoke, policy, solid, bwt,
`filters_cross.sh` (180 ok: same bytes on linux64/-noasm, linux32, linuxarm64, win64, win32) and
`determinism.sh` (67 ok) again. `thread_budget.py` 83 ok, 1 failure (`srep -s-` at N=3, as on main).

What is left: markup (HTML/XML) with the LZ chains, and the dictionary selection time on the
lzma profile.

Work files: `/mnt/IA_LAB/agentes/PArc/dict4/` (round 4) and `/mnt/IA_LAB/agentes/PArc/dict5/`
(round 5: `cells2.sh` two-step cells, `mkcells.sh`, `ab.sh`, `table.py`, `logs/ab_r5.csv`).

## Own container format and recovery record (2026-11-26)

The last structural FreeArc piece outside the codecs is gone: `.parc` now has its own container
(format 2) and its own recovery record (`parc-rr1`), designed from first principles; spec in
[FORMATO-PARC.md §1-§5](formato/FORMATO-PARC.md). Clean room: the old reader/writer were read
only for their *interface* and for PArc's own logic (encryption, update planning, SFX, volumes);
FreeArc's sources and format documents and the writer/-rr parser of the old `parc_recovery` were
not read. No backward compatibility: archives of PArc 0.0.5 and earlier are rejected with
*old PArc format*.

What replaced what:

| before (FreeArc structure) | now (own) |
|---|---|
| `HEADER` block + local descriptors (`ArC`/`PAr\x01`, VInt, CStr, CRC) | 16-byte head (magic `PArc\r\n\x1a\n`, version, CRC); data blocks have no header at all |
| `DIR_BLOCK` columns + optional tagged fields at the end | index = header (magic, own position, lengths, method, 3 CRCs) + payload of typed sections with a skippable/mandatory bit: `ARCHIVE`, `BLOCKS` (runs, method table, per-block columns), `NAMES` (front-coded directory table, NUL-terminated base names, directory number absolute or delta by trial), `KINDS` (only for entries without data), `SIZES` and `MTIME` (fixed-width big-endian or LEB128/ns-delta, chosen by compressing a sample), `CRCS` (not for empty files), `UNIXMODE`, `WINATTR`, `LINKS`, `COMMENT`, `RECOVERY` |
| `FOOTER` block (+ "provisional footer" before the record) listing every control block | 24-byte end locator (index position, archive length, CRC); with a damaged or cut tail the index is found by scanning backwards for its header |
| block positions relative to the directory, every block listed | blocks in runs: one start position per run, positions from the stored sizes |
| directories in a first data block of 0 bytes | entries without data come first and belong to no block |
| VInt (FreeArc's `ByteStream.hs`) and CStr | LEB128 `Uv`, zigzag `Sv`, `UBE(w)`, `Str`, `ZStr` (`parc_bytes`); VInt/CStr removed |
| recovery = two storing `RECOVERY_BLOCK`s (sectors; addinfo + 32-bit CRC per sector), found through the footer | `parc-rr1`: descriptor at both ends of the record, stripe CRC table twice, 16-bit check per sector, parity on `parc_rs` (unchanged RS code); found from the end of the file without the index, so it also repairs the index, locator and head, and repair rewrites the record too (byte-identical output) |
| updates always copy the whole archive into a temporary file | same, plus **append in place** when only files are added and the old index is small: new blocks + new index after the end; the old bytes are not read; cut back on failure |

Results are in the table below (`/mnt/IA_LAB/agentes/PArc/container`, cores 32-47, best of 2-3,
main `0fb00ff` = old vs this branch = new).

Sets (copies from the corpus): **many** = 10,000 files < 40 KB from text/document/image/font
(998 dirs, 87 MB), **tiny** = 100,000 synthetic files of 0–300 bytes in 1,000 dirs, **big** = 5
files of 21–40 MB (video/audio). Old = main `0fb00ff`, new = this branch. Times in seconds
(best of 2-3, `taskset` 36 for T1, 32-35 for T4), memory = max RSS.

**Archive size** (the data blocks are identical; the difference is the container):

| set | options | old bytes | new bytes | Δ |
|---|---|---|---|---|
| many | `-m0` | 87,577,378 | 87,574,832 | −2,546 (−1.9 % of the overhead) |
| many | `-m0 -s-` | 87,602,652 | 87,591,199 | −11,453 (−7 %) |
| many | `-m2` | 37,311,291 | 37,307,995 | −3,296 |
| many (fresh ns mtimes) | `-m5` | overhead 125,149 | 122,242 | −2.3 % |
| tiny | `-m0` | 15,266,283 | 15,248,432 | −17,851 |
| tiny | `-m0 -s-` | 15,557,908 | 15,354,738 | −203,170 (−1.3 %) |
| tiny | `-m2` | 423,865 | 398,470 | −25,395 (−6 %) |
| big | `-m0` / `-m2` | overhead 371 / 432 | 289 / 341 | −80 / −91 |

**Speed and memory** (old → new; T1 and T4):

| set, options | add | list | extract | test | update (+1 file) | max RSS (add / x) |
|---|---|---|---|---|---|---|
| many `-m0` T1 | 0.33 → 0.37 | 0.06 → 0.06 | 0.41 → 0.41 | 0.07 → 0.07 | 0.22 → **0.16** | 18.2/7.3 → 17.2/7.3 MB |
| many `-m0` T4 | 0.37 → 0.36 | 0.06 → 0.07 | 0.41 → 0.48 | 0.08 → 0.07 | 0.21 → 0.18 | 22.7/7.3 → 20.8/7.3 |
| many `-m0 -s-` T1 | 8.66 → 8.25 | 0.07 → 0.05 | 0.42 → 0.43 | 0.47 → 0.52 | 8.01 → **0.16** | 22.1/8.3 → 19.7/7.9 |
| many `-m0 -s-` T4 | 8.61 → 8.57 | 0.06 → 0.05 | 1.30 → 1.37 | 0.33 → 0.33 | 7.98 → **0.20** | 26.9/15.0 → 24.0/14.5 |
| many `-m2` T1 | 4.22 → 4.29 | 0.06 → 0.05 | 1.24 → 1.17 | 0.80 → 0.77 | 0.19 → 0.15 | 228/156 → 228/156 |
| many `-m2` T4 | 1.36 → 1.29 | 0.06 → 0.06 | 0.71 → 0.76 | 0.35 → 0.33 | 0.18 → 0.15 | 258/125 → 242/123 |
| tiny `-m0` T1 | 1.83 → 1.79 | 0.39 → 0.34 | 3.20 → 3.11 | 0.32 → 0.29 | 0.74 → 0.64 | 53/23 → 52/22 |
| tiny `-m0` T4 | 1.75 → 1.83 | 0.37 → 0.36 | 2.91 → 3.14 | 0.38 → 0.32 | 0.72 → 0.65 | 63/23 → 62/22 |
| tiny `-m0 -s-` T1 | 14.55 → 8.98 | 0.40 → 0.35 | 3.16 → 3.14 | 23.8 → 23.4 | 30.9 → 28.9 | 78/38 → 76/29 |
| tiny `-m0 -s-` T4 | 9.11 → 11.80 * | 0.42 → 0.36 | 24.0 → 25.2 * | 23.8 → 25.7 * | 32.2 → 35.2 * | 89/171 → 85/166 |
| tiny `-m2` T1 | 3.17 → 3.03 | 0.37 → 0.33 | 2.96 → 2.99 | 0.44 → 0.41 | 0.80 → 0.73 | 82/41 → 81/41 |
| tiny `-m2` T4 | 2.46 → 2.42 | 0.39 → 0.40 | 2.73 → 2.89 | 0.35 → 0.37 | 0.71 → 0.64 | 88/104 → 88/103 |
| big `-m0` T1 | 0.17 → 0.15 | 0.01 → 0.01 | 0.14 → 0.13 | 0.06 → 0.05 | 0.17 → **0.02** | 7.5/4.2 → 6.8/4.3 |
| big `-m2` T1 | 2.17 → 2.13 | 0.01 → 0.01 | 0.69 → 0.72 | 0.64 → 0.64 | 0.15 → **0.03** | 178/118 → 181/118 |
| big `-m2` T4 | 0.75 → 0.74 | 0.01 → 0.01 | 0.33 → 0.33 | 0.27 → 0.25 | 0.17 → **0.03** | 272/156 → 276/154 |

\* 100,000 one-file blocks with 4 threads are dominated by noise (scheduling, 100k small writes):
a re-run of `a` four times each gave old 9.67–11.36 s, new 9.18–11.43 s (best: new faster), and
`t` old 24.0–24.8, new 24.1–24.4. The other differences of ±0.07 s are within run-to-run noise;
the code path for data blocks is unchanged (only index building/parsing is new). The index is
built with up to six extra trial compressions of ≤ 32,768-entry samples (≈ +0.04 s on `many -m0`
T1).

**Update**: "update" adds one file. On `many`/`big` it is now an append in place (no copy of the
archive): 0.16 s instead of 8 s with `-s-`; the old index stays as dead bytes (+131 KB on the
87 MB `many`, 0.15 %). On `tiny` the index is 88 % of the archive, so PArc rewrites instead (no
growth). After an append the archive is 1 index bigger than a rewritten one; `ch` compacts it.

**Recovery record** (T1, `-m0` archives of big = 144 MB and many* = 232 MB; a damage of 3
sectors repaired; all repairs byte-identical):

| set | `-rr` | old record (parity) | new record (parity) | parity bytes per record byte | build s / MB | repair s / MB |
|---|---|---|---|---|---|---|
| big | 1% | 2,005,588 (840 × 2 KB) | 1,287,084 (558 × 2 KB) | 0.858 → 0.888 | 0.35/12.4 → 0.26/7.6 | 0.18/6.7 → 0.17/6.3 |
| big | 5% | 7,682,748 (12,705 × 512) | 7,103,090 (12,705 × 512) | 0.847 → 0.916 | 1.22/31.4 → 0.94/13.1 | 0.35/12.3 → 0.27/12.6 |
| many* | 1% | 3,223,171 (1,350 × 2 KB) | 2,066,583 (896 × 2 KB) | 0.858 → 0.888 | 0.72/20.5 → 0.59/18.0 | 0.36/9.9 → 0.39/7.5 |
| many* | 5% | 12,345,832 (20,416 × 512) | 11,413,965 (20,416 × 512) | 0.847 → 0.916 | 2.05/54.2 → 1.82/22.5 | 0.58/19.3 → 0.32/16.5 |

(*many* in this run was the sets directory with its fresh-ns copy: 232 MB.) At 5 % the new record
has exactly the same parity (same sectors, stripes and m: same tolerance to scattered and burst
damage) in 7.5–8 % fewer bytes. At 1 % the old record overshot to 1.39 % (m = 3); the new one
stays at 0.89 % (m = 2, the parity count nearest to the budget): less absolute protection for
`-rr1%`, but more per byte (+3.5 %); `-rr1.4%` gives the old protection in fewer bytes. The new
record also survives damage the old one could not: in its own descriptor, in the index or the
end locator (the old record was found through the footer), and in its check table.

Tests: `tests/container.sh` (round trips of every entry kind with ns times and modes, update,
delete, lock, comment, SFX stub, `-p`/`-hp`, volumes, determinism, append in place, damaged
tails/heads/indexes, 60 random flips, and an independent Python reader of the spec,
`tests/container_spec.py`, compared with `parc lt`), `tests/recovery.sh` (replaces
`rs_recovery.sh`: `-rr` syntax, scattered damage up to m per stripe and bursts up to S·m sectors
repaired byte-identical, damage in the index/locator/head/parity/checks/tables/descriptors, SFX,
volumes, 1-byte archive; beyond the budget exit 2), `tests/container_cross.sh` (`ch` with
`-rr`, comment, lock, `-mlzma`, `-s-` gives the same bytes and `lt`, and `r` the same repair, on
linux64, linux32, linuxarm64 (qemu), win64 and win32 (Wine)).

Remaining FreeArc-like traits are behaviour or generic technique only (GPL-AUDIT.md §3).

## SREP replaced by OSREP (2026-11-26)

FreeArc's SREP (GPL; `parc_srep.pas`, a port of SREP 3.93) is gone; the method `srep` is now
OSREP's long-range `-m6` (OSREP 0.0.16 by osrep, MIT), vendored unchanged in `src/osrep/`
(version, commit and sha256 in `src/osrep/VERSION`; `build.sh` compiles its four C files for
every target, the tarball's prebuilt objects are not used). Glue: `src/parc_osrep.pas`. Syntax
and block layout in [FORMATO-PARC.md §6.13](formato/FORMATO-PARC.md): `srep[:l<n>][:a<n>][:b<mem>]`
(defaults l512, a16, b8mb; `osrep` is an alias; FreeArc's `m3f` is ignored). Old `srep` blocks no
longer decode (FreeArc SREP blocks get a clear error).

Also fixed on the way: `TStreamSink` passed a >2 GB write to `TStream.WriteBuffer`, whose count
is a `Longint`, so the block was silently cut (a 5 GiB srep block lost 4 GiB); it now writes in
1 GB pieces, and the srep stage emits in 64 MB pieces. And main's SREP port could not decode its
own TILIN.tar archive (`t`: Access violation, a 1.8 GB block); OSREP has no 2/4 GiB limit
(`tests/srep.sh` with `SREP_BIG=5`: a 5 GiB block with repeats across 2^31 and 2^32, 161 s /
10.3 GB to compress, 46 s to extract).

Benchmark (2026-11-26, Linux x64, taskset 4 cores, median of 3; `L` = `lzma:96m:fast:32:mc6:lc4`;
old = main `a780ca9`, new = OSREP; RSS = peak of compression; decompression = `parc t`):

| data | method | T | old size | new size | Δ size | old comp | new comp | old dec | new dec | old RSS | new RSS |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| TILIN.tar 1.88 GB | `srep` | 1 | 1,371,759,563 | 1,051,079,276 | −23.4 % | 381 s | 29.4 s | fails | 3.2 s | 5.4 GB | 2.8 GB |
| TILIN.tar | `srep+L` | 1 | 1,060,373,693 | 775,069,737 | −26.9 % | 488 s | 133 s | fails | 36.9 s | 5.4 GB | 2.8 GB |
| TILIN.tar | `srep+L` | 4 | 1,060,373,693 | 775,069,737 | −26.9 % | 577 s | 134 s | fails | 37.7 s | 5.4 GB | 2.8 GB |
| TILIN.tar | `srep+plz:4` | 1 | 1,080,238,096 | 786,009,823 | −27.2 % | 369 s | 41.0 s | fails | 5.3 s | 5.6 GB | 2.9 GB |
| TILIN.tar | `srep+plz:4` | 4 | 1,080,238,096 | 786,009,823 | −27.2 % | 376 s | 41.1 s | fails | 5.5 s | 5.6 GB | 2.9 GB |
| mixed.tar 474 MB | `srep` | 1 | 391,125,465 | 388,850,363 | −0.58 % | 117 s | 8.2 s | 1.0 s | 1.1 s | 1.41 GB | 0.85 GB |
| mixed.tar | `srep+L` | 1 | 218,593,008 | 218,386,102 | −0.09 % | 153 s | 43.6 s | 11.6 s | 11.6 s | 1.41 GB | 0.85 GB |
| mixed.tar | `srep+L` | 4 | 218,593,008 | 218,386,102 | −0.09 % | 151 s | 42.9 s | 11.5 s | 11.6 s | 1.41 GB | 0.85 GB |
| mixed.tar | `srep+plz:4` | 1 | 226,802,363 | 226,634,063 | −0.07 % | 132 s | 19.9 s | 2.3 s | 2.4 s | 1.45 GB | 0.89 GB |
| mixed.tar | `srep+plz:4` | 4 | 226,802,363 | 226,634,063 | −0.07 % | 122 s | 19.3 s | 2.3 s | 2.4 s | 1.45 GB | 0.89 GB |
| text.tar 268 MB | `srep` | 1 | 233,877,667 | 232,362,007 | −0.65 % | 67.4 s | 4.2 s | 0.5 s | 0.6 s | 0.76 GB | 0.51 GB |
| text.tar | `srep+L` | 1 | 67,123,945 | 67,085,070 | −0.06 % | 84.3 s | 19.0 s | 4.0 s | 4.2 s | 0.76 GB | 0.51 GB |
| text.tar | `srep+L` | 4 | 67,123,945 | 67,085,070 | −0.06 % | 79.9 s | 18.2 s | 3.9 s | 4.0 s | 0.76 GB | 0.51 GB |
| text.tar | `srep+plz:4` | 1 | 69,638,637 | 69,599,490 | −0.06 % | 73.8 s | 7.9 s | 1.3 s | 1.5 s | 0.79 GB | 0.55 GB |
| text.tar | `srep+plz:4` | 4 | 69,638,637 | 69,599,490 | −0.06 % | 73.4 s | 8.7 s | 1.4 s | 1.5 s | 0.79 GB | 0.55 GB |

mixed.tar: 4,431 files copied from the sample corpus (document, executable, image, audio,
archive, font, poly, other, text); text.tar: 5,060 files of its `text` folder. OSREP's search is
one thread, so T1 and T4 differ only in lzma's match finder; the archive is the same.

`l64:a1` instead of the default `l512:a16` (T4, median of 3): behind lzma TILIN −0.11 %
(774,237,598) but 2.8 times slower (374 s) and decompression 58 s; mixed +0.16 %, text +0.03 %.
Behind plz: TILIN −0.17 % at 3.9 times the time, mixed −0.04 %, text +0.13 %. The default stays.

Presets (only measured; nothing changed), `PARC_THREADS=4`, one run:

| data | level | chain | size | comp | dec | RSS |
|---|---|---|---:|---:|---:|---:|
| TILIN.tar | `-m5` | `dict:64mb:80%:l8192:m400:s100+lzp:64mb:90%:65:h22:d1mb+4x4:b7mb:ppmd:12:192mb` (text) | 1,234,496,808 | 489 s | 191 s | 0.74 GB |
| TILIN.tar | `-m5` | `srep+` that chain | 775,062,131 (−37.2 %) | 320 s | 95 s | 2.89 GB |
| TILIN.tar | `-mx` | `dict:128mb:75%:l8192:m800:s250+lzp:160mb:90%:145:h23:d1mb+ppmd:18:512mb` (text) | 1,102,292,716 | 713 s | 684 s | 1.16 GB |
| TILIN.tar | `-mx` | `srep+` that chain | 781,649,863 (−29.1 %) | 519 s | 495 s | 2.90 GB |
| tilin_512m.tar | `-m5` | text chain as above | 257,343,898 | 115 s | 55 s | 0.79 GB |
| tilin_512m.tar | `-m5` | `srep+` that chain | 256,878,319 (−0.18 %) | 62 s | 40 s | 1.33 GB |
| tilin_512m.tar | `-mx` | `orep:518mb:l512+exe+delta+lzma:254mb:normal:bt4:128` | 246,664,974 | 111 s | 12.1 s | 3.38 GB |
| tilin_512m.tar | `-mx` | `srep+` that chain | 247,016,731 (+0.14 %) | 125 s | 13.5 s | 3.75 GB |
| tilin_512m.tar | `-mx` | `srep` instead of `orep` | 246,942,572 (+0.11 %) | 118 s | 12.8 s | 3.23 GB |
| mixed.tar | `-m5` | `orep:96mb:l512+exe+delta+4x4:lzma:24mb:normal:bt4:32:mc8:lc4` | 209,426,877 | 32.1 s | 3.0 s | 1.29 GB |
| mixed.tar | `-m5` | `srep+` that chain | 209,400,485 (−0.01 %) | 48.8 s | 3.8 s | 1.66 GB |
| mixed.tar | `-m5` | `srep` instead of `orep` | 209,422,221 (−0.002 %) | 44.7 s | 6.9 s | 1.54 GB |
| mixed.tar | `-mx` | `orep:457mb:l512+exe+delta+lzma:254mb:normal:bt4:128` | 207,038,453 | 94.6 s | 12.3 s | 3.32 GB |
| mixed.tar | `-mx` | `srep+` that chain | 207,007,371 (−0.02 %) | 119 s | 14.5 s | 3.62 GB |
| mixed.tar | `-mx` | `srep` instead of `orep` | 207,042,989 (+0.002 %) | 140 s | 13.7 s | 3.16 GB |

Reading: the whole TILIN.tar is detected as text at `-m5` and `-mx` (dict+lzp+ppmd, windows of
64–160 MB, no `orep`), and `srep` in front of that chain takes it from 1.23 GB to 775 MB at `-m5`
(−37 %) and from 1.10 GB to 782 MB at `-mx` (−29 %), and is faster (fewer bytes reach ppmd), at
about 2.9 GB of RSS instead of 0.7–1.2 GB. On the 512 MB slice of TILIN, and on the mixed set,
srep changes the size by −0.18 %…+0.14 % for up to +50 % of time and +0.4 GB of RSS: what it
adds is the matches farther than the text chain's windows; where the chain has `orep` with a
window of the block size, srep has nothing left to find. A preset change would be "srep in front
of the text chain when the block is much larger than its windows"; it is left open (no preset
was changed).

## REP replaced by OREP (2026-11-18)

FreeArc's REP (GPL) is gone; the long-range stage is now `orep`: OREP 0.0.10 (MIT), written for
PArc by osrep and vendored unchanged in `src/orep/` (version and commit in `src/orep/VERSION`;
`build.sh` compiles its C core for every target). Syntax in [USO.md](USO.md), stream in
[FORMATO-PARC.md §6.2](formato/FORMATO-PARC.md). `rep` blocks of older archives no longer decode
(the error says so); `-mrep` fails with a hint; `-mc-rep`/`-mcr-` remove `orep`.

Presets: `-m1` `orep:96m:l256:c2:r512`, `-m2` `orep:96m:l256:r512`, `-m3`…`-m5` `orep:96m:l512`, `-m6`…`-m9`
`orep:<window>:l512` (256m/512m/1024m/2040m); `-mxx` `orep:64m:l512:a1`. How they were chosen
(TILIN, a 128 MB mix and the broad-sweep sets, every option run at the same time as REP):

- `-m1`/`-m2` with 4 threads, totals over 13 inputs: `l256` −0.025 %/−0.021 % size, +29 %/+8 %
  wall; `l256:c1` −0.011 %/−0.030 %, +22 %/+8 % (worst single input +0.08 %); `l128:c1`
  −0.21 %/−0.06 % but +59 %/+13 %. `-m1` takes `c1` (time), `-m2` keeps `l256` (`c1` saved no
  time there). With OREP 0.0.9 (`r<n>`: a match that only covers a run of one byte value and is
  shorter than n stays literals, which plz/4x4 code almost for free), osrep moved them to
  `c2:r512` and `r512`: TILIN.tar `-m1` with 4 threads REP 5.71 s, OREP 0.0.8 6.05 s, 0.0.9
  5.71 s, with less CPU and fewer bytes.
- In front of lzma, OREP's default `l64` (and `l32`) lost 0.1–0.4 % on TILIN; `l512` won
  everywhere. `-m6`…`-m9`: `l512:s8:a4` lost 0.04 % on `text` (forced alignment), `s16` saved
  0.003 % with four times the anchor table.

Threads (OREP 0.0.6 and later): with at least two tokens for the block, OREP searches with up to 4 threads
of its own (a coordinator and helpers) while the writing thread hands the previous block to the
next stage. Its threads never wait for a token: `OnWorkerTryBusy` takes a free one or the thread
that already has one does the work, `OnWorkerIdle` gives it back after at most 200 us of
spinning, and the writing thread gives its own back while it waits for the search
(`OnCallerWaitBegin/End`). So `PARC_THREADS` is never exceeded (`tests/thread_budget.py`), there
is no deadlock (nobody waits for a token while holding one; without the hooks OREP is only used
with one thread), and the output is the same with any number of threads. History: with 0.0.5
(blocking `OnWorkerBusy`, 2 ms spins holding the token, the caller waiting with its token) the
threads were slower than inline (tilin_512m `-m1` 4 threads: inline 2.3 s, k=2 3.0 s, k=3
3.4 s); with 0.0.6: REP 2.0 s, inline 2.3 s, threads 2.1 s; TILIN.tar `-m1`: REP 5.8 s, inline
7.3 s, threads 7.1 s; with 0.0.7 (segment pipeline, helper tokens once per block): tilin_512m
2.11 s, TILIN.tar 6.65 s; with 0.0.8 (verify fused into select): tilin_512m 1.99 s, TILIN.tar
5.96 s (REP 2.01–2.07 / 5.75–5.93 s). `PARC_OREP_THREADS=1` keeps it inline.

Decoding: the stage reads the verified output in place (`OrepDecPeek`/`OrepDecSkip`, straight
into the reader's buffer) and reuses decoders across blocks (`OrepDecReset`, up to 8 with rings
of at most 64 MB, after a clean end). The `orep` stage alone decodes tilin_512m in 0.39–0.45 s,
REP 0.41–0.44 s. Encoders are not reused: the canonical window is clipped to each solid block,
so parameters rarely match. OREP 0.0.7's CRC-32C uses SSE4.2 when `cpuid` says so and a table
otherwise (checked under `qemu -cpu core2duo`: same bytes on linux64 and linux32).

A 4x4 scheduling quirk exposed by OREP's smaller output (the last blocks of a solid block ran
one after another when there were fewer jobs than the queue: exe `-m4` with 4 threads 10 s
instead of 6) was fixed in `T4x4EncStage.SubmitBlock`.

Decompression changes that help REP as much as OREP: the 4x4 decoder's read-ahead is also
bounded by bytes (`TParallelBlockStage.ReadAheadBytes`, 16 MB per thread, up to 256 blocks;
4x4 keeps the 1 MB pieces that repeat as separate blocks, and 8 jobs in flight were only 8 MB of
work with 4 threads), and the extraction copy buffer is 128 KB instead of 1 MB (fits L2). The
first version of the read-ahead could overwrite the oldest queued block when the pool then grew
by a thread (a block delivered out of turn: `t` of document `-m3` with 4 threads failed 1 time
in 3); fixed, with `tests/test_blockorder.lpr`.

Measured with OREP 0.0.10 against `main` 40ffce5 (REP) on the broad-sweep sets (≈100 MB each),
`tilin_512m.tar` and `TILIN.tar` (1.8 GB; with one thread only `-m1`…`-m5`), every level. Six
independent streams, each pinned (`taskset`) to its own 4 cores of an otherwise idle part of
the machine; in each stream one configuration at a time, REP and OREP alternating: compression
best of 2, `t` best of 3 (REP archives also with `main` plus the two decompression changes of
this branch). `-mx` is `-m9`.

Size, OREP vs REP, % (T1; negative = OREP smaller):

| set | `-m1` | `-m2` | `-m3` | `-m4` | `-m5` | `-m6` | `-m7` | `-m8` | `-m9` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| TILIN.tar | -0.010 | -0.009 | -0.012 | -0.012 | -0.010 | — | — | — | — |
| tilin_512m.tar | -0.009 | -0.026 | -0.010 | -0.006 | -0.034 | -0.012 | -0.040 | -0.097 | -0.094 |
| archive | -0.019 | -0.003 | -0.017 | -0.039 | -0.015 | -0.019 | -0.019 | -0.019 | -0.019 |
| audio | -0.017 | -0.001 | -0.025 | -0.011 | -0.008 | -0.011 | -0.004 | -0.004 | -0.004 |
| document | -0.026 | -0.017 | -0.040 | -0.020 | -0.011 | -0.017 | -0.018 | -0.018 | -0.018 |
| exe | -0.013 | -0.009 | -0.011 | -0.008 | -0.005 | -0.001 | +0.001 | -0.001 | -0.001 |
| font | -0.045 | -0.052 | -0.060 | -0.062 | -0.038 | -0.034 | -0.034 | -0.034 | -0.034 |
| image | -0.045 | — | -0.196 | -0.127 | -0.131 | -0.142 | -0.148 | -0.148 | -0.148 |
| large | -0.003 | +0.007 | -0.083 | -1.069 | -1.192 | -1.268 | -1.258 | -1.265 | -1.265 |
| small | +0.050 | +0.001 | -0.013 | -0.010 | -0.008 | -0.005 | -0.005 | -0.005 | -0.005 |
| text | -0.047 | +0.007 | -0.016 | -0.013 | +0.014 | +0.028 | +0.024 | +0.007 | +0.007 |
| video | -0.050 | -0.027 | -0.210 | -0.193 | -0.191 | -0.213 | -0.214 | -0.214 | -0.214 |

Size, OREP vs REP, % (T4; negative = OREP smaller):

| set | `-m1` | `-m2` | `-m3` | `-m4` | `-m5` | `-m6` | `-m7` | `-m8` | `-m9` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| TILIN.tar | -0.018 | -0.036 | -0.004 | +0.015 | +0.012 | -0.015 | -0.041 | -0.027 | -0.151 |
| tilin_512m.tar | -0.008 | -0.014 | -0.013 | -0.017 | -0.016 | -0.012 | -0.040 | -0.097 | -0.094 |
| archive | -0.008 | +0.004 | -0.011 | +0.051 | -0.026 | -0.019 | -0.019 | -0.019 | -0.019 |
| audio | +0.000 | +0.005 | -0.013 | -0.011 | -0.005 | -0.011 | -0.004 | -0.004 | -0.004 |
| document | -0.025 | -0.006 | -0.073 | -0.015 | -0.008 | -0.017 | -0.018 | -0.018 | -0.018 |
| exe | -0.035 | -0.017 | -0.008 | -0.008 | -0.022 | -0.001 | +0.001 | -0.001 | -0.001 |
| font | -0.031 | -0.076 | -0.066 | -0.047 | -0.048 | -0.034 | -0.034 | -0.034 | -0.034 |
| image | -0.040 | -0.006 | -0.125 | -0.107 | -0.133 | -0.142 | -0.148 | -0.148 | -0.148 |
| large | -0.004 | +0.029 | -0.613 | -0.631 | -1.030 | -1.268 | -1.258 | -1.265 | -1.265 |
| small | +0.101 | +0.014 | -0.008 | -0.009 | -0.005 | -0.005 | -0.005 | -0.005 | -0.005 |
| text | -0.035 | +0.004 | -0.015 | -0.055 | -0.052 | +0.028 | +0.024 | +0.007 | +0.007 |
| video | -0.074 | -0.167 | -0.160 | -0.067 | -0.200 | -0.213 | -0.214 | -0.214 | -0.214 |

Compression wall time, OREP vs REP, % (T1; best of 2, REP and OREP alternating):

| set | `-m1` | `-m2` | `-m3` | `-m4` | `-m5` | `-m6` | `-m7` | `-m8` | `-m9` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| TILIN.tar | -6 | -5 | -2 | +0 | +1 | — | — | — | — |
| tilin_512m.tar | -16 | -4 | -2 | -2 | -1 | -6 | -3 | +3 | +1 |
| archive | +14 | -4 | -5 | +0 | -1 | +0 | -1 | +9 | +5 |
| audio | -9 | -0 | -1 | +0 | -1 | -5 | -2 | +4 | +2 |
| document | +0 | +10 | -0 | -4 | +1 | +1 | +1 | -10 | -2 |
| exe | -21 | +5 | +3 | -0 | +1 | +0 | -5 | -2 | -2 |
| font | -4 | +1 | -4 | +1 | -0 | -2 | +2 | +2 | -1 |
| image | -2 | — | -0 | +4 | -2 | -2 | -1 | +3 | +1 |
| large | +4 | -2 | -2 | +0 | -0 | +2 | +2 | +9 | -2 |
| small | -1 | +0 | -0 | -1 | -1 | -2 | -1 | -1 | -6 |
| text | -4 | -0 | +1 | +2 | -4 | +1 | +6 | +0 | -0 |
| video | -11 | +1 | -0 | +1 | +3 | -1 | +1 | +1 | -3 |

Compression wall time, OREP vs REP, % (T4; best of 2, REP and OREP alternating):

| set | `-m1` | `-m2` | `-m3` | `-m4` | `-m5` | `-m6` | `-m7` | `-m8` | `-m9` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| TILIN.tar | -1 | -2 | +5 | +3 | +1 | +4 | +1 | +2 | -6 |
| tilin_512m.tar | -9 | -4 | +5 | +9 | +3 | +1 | +1 | -1 | -2 |
| archive | -12 | +8 | -23 | -32 | -5 | -2 | -1 | -5 | -1 |
| audio | -12 | +1 | -1 | -0 | -8 | -2 | -0 | -5 | -1 |
| document | -13 | -5 | -37 | -10 | -2 | +1 | -1 | +1 | -5 |
| exe | -9 | +4 | -9 | -3 | -6 | -2 | +0 | -2 | -2 |
| font | +5 | +18 | -1 | -1 | -1 | -1 | +0 | -1 | -2 |
| image | -9 | -2 | -1 | -6 | +0 | +1 | -3 | -1 | +20 |
| large | -11 | -17 | +0 | -5 | -0 | +10 | -1 | +8 | -2 |
| small | +2 | +1 | -4 | +3 | -1 | -1 | +4 | -0 | +0 |
| text | -9 | -1 | -7 | +0 | -28 | -2 | +2 | -4 | +1 |
| video | -18 | +10 | +2 | -4 | -16 | +0 | -4 | -1 | -2 |

Decompression (`t`) of the REP archives: `main` vs `main` with the two decompression changes (4x4 read-ahead by bytes, 128 KB copy buffer), wall seconds summed over all inputs (best of 3, alternating):

| T | level | main | main + changes | |
|---|---|---:|---:|---:|
| T1 | `-m1` | 10.8 s | 10.4 s | -3 % |
| T1 | `-m2` | 15.6 s | 15.3 s | -2 % |
| T1 | `-m3` | 84.4 s | 84.2 s | -0 % |
| T1 | `-m4` | 87.6 s | 87.6 s | -0 % |
| T1 | `-m5` | 95.7 s | 96.1 s | +0 % |
| T1 | `-m6` | 47.6 s | 47.5 s | -0 % |
| T1 | `-m7` | 48.5 s | 48.4 s | -0 % |
| T1 | `-m8` | 49.6 s | 49.5 s | -0 % |
| T1 | `-m9` | 49.0 s | 49.2 s | +0 % |
| T4 | `-m1` | 5.5 s | 5.1 s | -7 % |
| T4 | `-m2` | 7.5 s | 7.1 s | -5 % |
| T4 | `-m3` | 23.5 s | 22.3 s | -5 % |
| T4 | `-m4` | 25.0 s | 24.0 s | -4 % |
| T4 | `-m5` | 29.6 s | 29.7 s | +0 % |
| T4 | `-m6` | 79.6 s | 79.4 s | -0 % |
| T4 | `-m7` | 79.5 s | 79.1 s | -1 % |
| T4 | `-m8` | 77.1 s | 76.6 s | -1 % |
| T4 | `-m9` | 78.7 s | 80.3 s | +2 % |

Decompression (`t`) OREP vs REP with the same decompression changes (both on this branch's 4x4/copy code), wall seconds summed over all inputs (best of 3, alternating):

| T | level | REP (main + changes) | OREP | |
|---|---|---:|---:|---:|
| T1 | `-m1` | 10.4 s | 10.4 s | -0 % |
| T1 | `-m2` | 15.3 s | 15.2 s | -1 % |
| T1 | `-m3` | 84.2 s | 84.2 s | +0 % |
| T1 | `-m4` | 87.6 s | 87.8 s | +0 % |
| T1 | `-m5` | 96.1 s | 96.6 s | +1 % |
| T1 | `-m6` | 47.5 s | 47.9 s | +1 % |
| T1 | `-m7` | 48.4 s | 49.0 s | +1 % |
| T1 | `-m8` | 49.5 s | 50.0 s | +1 % |
| T1 | `-m9` | 49.2 s | 49.4 s | +1 % |
| T4 | `-m1` | 5.1 s | 5.2 s | +2 % |
| T4 | `-m2` | 7.1 s | 7.4 s | +4 % |
| T4 | `-m3` | 22.3 s | 22.4 s | +1 % |
| T4 | `-m4` | 24.0 s | 24.2 s | +1 % |
| T4 | `-m5` | 29.7 s | 28.6 s | -3 % |
| T4 | `-m6` | 79.4 s | 79.5 s | +0 % |
| T4 | `-m7` | 79.1 s | 79.6 s | +1 % |
| T4 | `-m8` | 76.6 s | 77.4 s | +1 % |
| T4 | `-m9` | 80.3 s | 78.6 s | -2 % |

Totals per level over all inputs (REP → OREP; size, compression wall and CPU, `t` wall, peak compression RSS of the largest input):

| T | level | size | comp wall | comp CPU | decomp wall | max RSS MB |
|---|---|---:|---|---|---|---|
| T1 | `-m1` | -0.014 % | 38 → 35 s (-7 %) | 37 → 35 s (-7 %) | 11 → 10 s (-4 %) | 229 → 174 |
| T1 | `-m2` | -0.011 % | 97 → 95 s (-3 %) | 96 → 94 s (-3 %) | 16 → 15 s (-3 %) | 364 → 377 |
| T1 | `-m3` | -0.029 % | 399 → 391 s (-2 %) | 399 → 391 s (-2 %) | 84 → 84 s (-0 %) | 363 → 371 |
| T1 | `-m4` | -0.064 % | 612 → 611 s (-0 %) | 607 → 609 s (+0 %) | 88 → 88 s (+0 %) | 330 → 353 |
| T1 | `-m5` | -0.069 % | 742 → 743 s (+0 %) | 738 → 741 s (+0 %) | 96 → 97 s (+1 %) | 1162 → 1186 |
| T1 | `-m6` | -0.155 % | 499 → 486 s (-3 %) | 499 → 484 s (-3 %) | 48 → 48 s (+1 %) | 674 → 682 |
| T1 | `-m7` | -0.163 % | 536 → 531 s (-1 %) | 535 → 530 s (-1 %) | 48 → 49 s (+1 %) | 1267 → 1269 |
| T1 | `-m8` | -0.184 % | 526 → 542 s (+3 %) | 526 → 540 s (+3 %) | 50 → 50 s (+1 %) | 1944 → 1941 |
| T1 | `-m9` | -0.183 % | 538 → 538 s (+0 %) | 537 → 537 s (+0 %) | 49 → 49 s (+1 %) | 3269 → 3268 |
| T4 | `-m1` | -0.019 % | 14 → 13 s (-7 %) | 41 → 39 s (-4 %) | 5 → 5 s (-6 %) | 338 → 376 |
| T4 | `-m2` | -0.028 % | 25 → 25 s (-1 %) | 82 → 81 s (-1 %) | 8 → 7 s (-2 %) | 515 → 525 |
| T4 | `-m3` | -0.040 % | 124 → 123 s (-1 %) | 377 → 389 s (+3 %) | 23 → 22 s (-4 %) | 461 → 494 |
| T4 | `-m4` | -0.024 % | 158 → 157 s (-1 %) | 450 → 460 s (+2 %) | 25 → 24 s (-3 %) | 612 → 627 |
| T4 | `-m5` | -0.049 % | 213 → 207 s (-3 %) | 657 → 662 s (+1 %) | 30 → 29 s (-3 %) | 1521 → 1544 |
| T4 | `-m6` | -0.078 % | 524 → 539 s (+3 %) | 1007 → 1028 s (+2 %) | 80 → 79 s (-0 %) | 739 → 753 |
| T4 | `-m7` | -0.097 % | 559 → 559 s (+0 %) | 1076 → 1075 s (-0 %) | 80 → 80 s (+0 %) | 1364 → 1385 |
| T4 | `-m8` | -0.103 % | 557 → 560 s (+1 %) | 1069 → 1075 s (+1 %) | 77 → 77 s (+0 %) | 2613 → 2635 |
| T4 | `-m9` | -0.166 % | 572 → 555 s (-3 %) | 1068 → 1051 s (-2 %) | 79 → 79 s (-0 %) | 4850 → 4816 |

Result (OREP 0.0.10): OREP wins or ties on size everywhere in total (−0.011…−0.184 % per
level; `large` −1.0…−1.3 % from `-m4`); the worst single inputs are +0.10 % (`small` `-m1`, 4
threads) and +0.05 % (`archive` `-m4`, 4 threads). Compression time per level is −7…+3 % (T1)
and −7…+3 % (T4); single cells of the ≈100 MB sets move ±10–30 % between runs, so only totals
count. Decompression with the same 4x4/copy code is −3…+4 % per level; the one consistent loss
is `TILIN.tar` `-m1`/`-m2` with 4 threads (2.06 → 2.18 s, 2.95 → 3.10 s, +5…6 %; the `orep`
stage alone decodes as fast as REP's, so the difference is in plz decoding a different stream).
Peak RSS is within ±60 MB of REP's. `image` `-m2` with one thread is missing: `t` fails with
CRC errors with REP and OREP alike (a `main` bug in `mm+plz`, e.g. `-mmm+plz:2` on
`image/bmp/cool.bmp`; `-mmm+lzma` and `-mplz:2` alone are fine).

## Compression memory limit (2026-11-17)

Before, PArc only limited dictionaries to the data size: win32 `a -m9` over TILIN (1.86 GB,
10k files) became `rep:1gb+exe+delta+lzma:192mb:bt4` (+ 4x4 and parallel blocks) and died with
"Out of memory". Now every block's chain is estimated (`EncodeMemEstimate`) and shrunk to fit
the compression limit (`FitEncodeMem`: largest consumer first, not below the next one), and
the blocks compressed in parallel are limited so that their sum fits. Limit: `-lc`, or 75 % of
the RAM; 32-bit also 2.25 GB and 9/16 of the address space (`-lc-` disables it).

**The 32-bit builds can therefore choose smaller dictionaries than x86-64 on huge inputs**
(`-m5` with 8 threads, `-m9`/`-mx` below): their archives can differ from x86-64 ones at
`-m5`…`-mx` on big data. The method only depends on (data, `PARC_THREADS`, limit, bitness):
linux32 and win32 give the same method (sizes differ by a few hundred bytes: Windows
attributes vs Unix modes). x86-64 with the same `-lc` can still choose differently, because the
32-bit lzma encoder is first capped at 2 GB (`-m9` on TILIN with `-lc2304m`: x86-64
`rep:597mb+lzma:112mb`, 785.5 MB; 32-bit `rep:965mb+lzma:104mb`, 753.0 MB).

TILIN.tar extracted (1,865,122,242 bytes), PArc win32 under Wine (4 GB large-address-aware),
linux32 native, linux64 without limit (`-lc-`) and FreeArc 0.67 32-bit (`Arc.exe -cfg- -mtN`,
under Wine). Size in bytes, real time in s, peak RSS (`/usr/bin/time %M`). Two runs at a time
on a 64-core Xeon (times are indicative); every PArc archive tested OK with linux64.

| N | level | PArc win32 | PArc linux32 | PArc linux64 `-lc-` | FreeArc 0.67 32-bit |
|---|---|---|---|---|---|
| 4 | `-m5` | 973,109,312 · 106 s · 1.48 GB | 973,108,868 · 99 s · 1.41 GB | 973,108,868 · 58 s · 1.49 GB | 980,442,171 · 64 s · 1.54 GB |
| 4 | `-m7` | 821,490,429 · 422 s · 1.44 GB | 821,489,910 · 466 s · 1.41 GB | 821,489,910 · 260 s · 1.67 GB | 821,606,890 · 348 s · 1.37 GB |
| 4 | `-m9` | 753,013,493 · 389 s · 2.42 GB | 753,012,979 · 383 s · 2.39 GB | 752,941,926 · 245 s · 6.26 GB | 753,215,338 · 345 s · 1.97 GB |
| 4 | `-mx` | 753,013,493 · 388 s · 2.42 GB | 753,012,979 · 385 s · 2.39 GB | 752,941,926 · 235 s · 6.26 GB | 753,215,338 · 350 s · 1.97 GB |
| 8 | `-m5` | 973,928,759 · 59 s · 1.72 GB | 973,928,232 · 52 s · 1.71 GB | 973,108,868 · 36 s · 2.37 GB | 980,442,171 · 60 s · 1.72 GB |
| 8 | `-m7` | 821,490,429 · 413 s · 1.44 GB | 821,489,910 · 420 s · 1.41 GB | 821,489,910 · 240 s · 1.67 GB | 821,606,890 · 331 s · 1.37 GB |
| 8 | `-m9` | 753,013,493 · 375 s · 2.42 GB | 753,012,979 · 366 s · 2.39 GB | 752,941,926 · 239 s · 6.26 GB | 753,215,338 · 340 s · 1.98 GB |
| 8 | `-mx` | 753,013,493 · 381 s · 2.42 GB | 753,012,979 · 359 s · 2.39 GB | 752,941,926 · 252 s · 6.26 GB | 753,215,338 · 349 s · 1.99 GB |

32-bit methods chosen: `-m5` N=4 as x86-64; N=8 `4x4:lzma:16mb` instead of 24mb; `-m9`/`-mx`
`rep:965mb+exe+delta+lzma:104mb` (x86-64: `rep:1787mb+…+lzma:254mb`). With a 1.5 GB limit
`-m9` was 834 MB (`rep:407mb+lzma:72mb`), with 2 GB 818 MB; 2.5 GB ran out of memory (before
rep stopped copying its window when growing). No run ran out of memory.

## plz: own LZ codec to replace Tornado (2026-11-17)

PArc is moving to the MIT license, so the FreeArc-derived code has to go; Tornado (`tor`, ~10k
lines plus FreeArc's C++ encoder) is the largest piece, and it is the engine of `-m1`…`-m4`
(alone, inside `4x4`, and for `$compressed` files). `plz` replaces it with PArc's own code,
written from public LZ77 literature without looking at Tornado's sources
(`src/parc_plz.pas`: format and decoder; `src/parc_plzenc.pas`: encoder;
`src/parc_plz_x64.inc`: one x86-64 loop; format in `formato/FORMATO-PARC.md` §6.3).

**Design.**

- *Match finder.* Levels 1–2: a direct-mapped table whose 8-byte entries hold the position and
  the first 4 data bytes, so a non-matching candidate never touches the window (5/6-byte hash,
  1 MB / 8 MB table); the scan over positions without matches is a small assembler loop
  (identical output with `-dPARC_NOASM`). Levels 3–7: hash rows of 4–64 entries in recency
  order, each with an 8-bit tag; tags, row head and positions share a cache-line-aligned record
  and are compared 8 at a time (SWAR) before any data is read; rows of the next position are
  prefetched. The four repeated offsets are tried first at every position; matches are
  extended backwards over pending literals.
- *Parser.* Greedy with skip acceleration in incompressible stretches (1–2, inserting two
  positions per match), lazy with one step (3–4) or two (5–7) using an estimated gain
  `4·length − log2(offset)` (repeated offsets almost free); long matches insert only their first
  and last positions (4 at level 3, 16 at 4–5).
- *Entropy coding.* The input is parsed in blocks of 256 KB; each one is then coded whole or cut
  (after a sequence) into pieces of 16–128 KB, choosing the cut that minimises an integer
  entropy estimate of the pieces, so tables follow data that changes (many small files of
  different kinds one after another) and stay big on uniform data. Each coded block has its own
  canonical Huffman tables (≤ 11 bits, rebuilt from its histograms) for literals and for four
  sequence alphabets: a
  128-symbol token joining the literal and match lengths, overflow codes for long lengths, and
  an offset alphabet with the 4 repeated offsets and 60 log-slots with a mantissa bit. A table is
  reused from the previous block, literals are stored raw, or the whole block is stored, whenever
  that is cheaper. Literals are coded in four interleaved bit streams (decoded in parallel),
  sequences in a fifth one; extra bits are raw.
- *Decoder.* Literals first (4 streams, 11-bit lookup tables, 5 symbols per refill), then the
  sequences with 16-byte copies; every count, length, offset and bit-stream end is checked
  (damaged input gives `EArcCorrupt`, never an out-of-bounds access or a hang: 2,000 mutated
  streams per `tests/plz.sh` run, clean under valgrind). Streaming uses a ring of W + 1 MB that
  grows with the data (W from the stream, ≤ 1 GB); inside `4x4` each block is decoded memory
  to memory.
- *Determinism.* Each block is parsed only with the data up to its end and everything is integer
  arithmetic, so the output is the same in streaming and memory mode, for any write sizes, with or
  without assembler and on every platform (`tests/plz_cross.sh`: linux64, linux32, linuxarm64
  under QEMU, win64 and win32 under Wine, 450 identical outputs), and does not depend on the
  thread count (the encoder is single-threaded; `4x4` gives the parallelism, as with `tor`).

**Levels** (`plz:<1..7>[:<window>][:h<hash>]`, default 3):

| level | window | finder | parser | aimed at | memory to compress (streaming) |
|---|---|---|---|---|---|
| 1 | 8 MB | direct table 1 MB, 6-byte hash (+ 4-byte table 2^16 on binary blocks) | greedy | `tor:3:8mb` (4x4 `-m1`) | ~14 MB |
| 2 | 8 MB | direct table 8 MB, 6-byte hash (+ 4-byte 2^12) | greedy | `tor:4:8mb:h4m` (`-m1` one thread) | ~21 MB |
| 3 | 16 MB | rows of 4 (8 MB), 5-byte hash (+ 4-byte 2^12) | lazy 1 | `tor:5`, `tor:c3` (4x4 `-m2`, `$compressed`) | ~33 MB |
| 4 | 64 MB | rows of 8 (16 MB), 5-byte hash (+ 4-byte 2^16) | lazy 1 | `tor:6` (`-m2` one thread) | ~113 MB |
| 5–7 | 64 MB | rows of 16/32/64 | lazy 2 | slower, smaller (e.g. `3xt`'s `tor:7`) | 130–200 MB |

Decompression needs the window plus ~2 MB.

**Second round (2026-11-18): every cell against `tor`.** The owner asked for `plz` to beat
`tor` in size, compression time and decompression time on every set at every preset use before
the switch. Encoder changes (the stream format and the decoder are unchanged):

- *Short-match table.* Binary formats (fonts, images, audio, video) repeat 4-byte stretches that
  the 5/6-byte hashes miss. Each 256 KB block is classified by a cheap deterministic sample (more
  than 1/8 of bytes outside 9..13 and 32..126 = binary); in binary blocks a second direct table
  hashed on 4 bytes (`y<bits>`: 2^16 entries at levels 1 and 4, 2^12 at 2 and 3) is probed and
  updated besides the main one, and the longer (or equally long and closer) candidate wins. Text
  blocks skip it. Level 1 now hashes 6 bytes like level 2.
- *Assembler.* The whole greedy loop of levels 1–2 (scan, both tables, match length, backward
  extension, literal copy, sequence, reps, insertions) and the per-position evaluation of the
  lazy parser on direct tables are x86-64 assembler, byte-identical to the Pascal path
  (`-dPARC_NOASM`, checked by `tests/plz.sh` and `tests/plz_cross.sh`).
- *Cheaper entropy stage.* Sequences are stored raw (length, length, rep index or distance) and
  coded in one pass per block; the histograms built to decide block cuts are reused when
  writing; a new Huffman table is only built when reusing the previous one or storing literals
  raw is not already cheaper than an entropy estimate.
- *Memory.* Hash tables shrink with small windows (≈ 2 entries per window byte), and the
  streaming buffer keeps one window ahead (one copy per input byte instead of two).

Measured again (2026-11-18, same chains with `rep` in front as the presets, best of 2 runs,
`nice -n10`, each run pinned to the idlest physical cores of the shared 64-core machine;
bold = `plz` worse). Logs: `/mnt/IA_LAB/agentes/PArc/lz-new/logs/final2/`.

| data | cell | tor size | plz size | Δ size | comp CPU tor/plz | comp wall tor/plz | dec CPU tor/plz | dec wall tor/plz |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| tilin512 | T1 -m1 (`plz:2`) | 284,628,505 | 280,958,631 | -1.29 % | 7.38 / 5.55 | 7.40 / 5.56 | 4.02 / 1.83 | 4.03 / 1.84 |
| tilin512 | T1 -m2 (`plz:4`) | 270,565,702 | 265,138,547 | -2.01 % | 23.06 / 17.58 | 23.09 / 17.59 | 5.93 / 2.40 | 5.94 / 2.41 |
| tilin512 | T4 -m1 (`plz:1`) | 289,006,803 | 283,942,785 | -1.75 % | 7.49 / 6.38 | 2.26 / 1.94 | 4.99 / 2.18 | 1.45 / 0.69 |
| tilin512 | T4 -m2 (`plz:3`) | 274,584,657 | 269,163,817 | -1.97 % | 18.24 / 17.12 | 5.03 / 4.82 | 7.09 / 2.62 | 1.98 / 1.03 |
| tilin512 | T4 -m4 $compressed (`plz:3`) | 276,647,421 | 270,844,074 | -2.10 % | 16.07 / 15.98 | 4.74 / 4.72 | 4.84 / 2.22 | 1.43 / 0.72 |
| TILIN | T1 -m1 (`plz:2`) | 1,078,738,066 | 1,070,935,651 | -0.72 % | 22.92 / 14.95 | 22.94 / 14.95 | 13.74 / 4.13 | 13.77 / 4.14 |
| TILIN | T1 -m2 (`plz:4`) | 1,055,483,194 | 1,044,817,684 | -1.01 % | 69.99 / 50.53 | 70.12 / 51.14 | 20.64 / 5.38 | 20.68 / 5.38 |
| TILIN | T4 -m1 (`plz:1`) | 1,091,769,634 | 1,086,040,274 | -0.52 % | 19.78 / 17.07 | 5.84 / 4.81 | 9.35 / 5.33 | 3.30 / 2.27 |
| TILIN | T4 -m2 (`plz:3`) | 1,071,314,861 | 1,065,244,516 | -0.57 % | **36.67 / 36.74** | **10.23 / 10.47** | 13.68 / 6.51 | 4.76 / 3.35 |
| TILIN | T4 -m4 $compressed (`plz:3`) | 1,072,970,322 | 1,066,257,446 | -0.63 % | 38.21 / 35.19 | 10.25 / 9.52 | 10.51 / 5.67 | 3.56 / 2.35 |
| text | T1 -m1 (`plz:2`) | 32,081,028 | 31,132,657 | -2.96 % | 1.22 / 1.22 | 1.23 / 1.22 | 0.52 / 0.39 | 0.53 / 0.40 |
| text | T1 -m2 (`plz:4`) | 29,429,591 | 28,187,532 | -4.22 % | **3.64 / 4.86** | **3.65 / 4.93** | 0.86 / 0.60 | 0.86 / 0.60 |
| text | T4 -m1 (`plz:1`) | 32,211,864 | 31,048,863 | -3.61 % | **1.56 / 1.66** | **0.63 / 0.69** | 0.74 / 0.52 | 0.24 / 0.22 |
| text | T4 -m2 (`plz:3`) | 30,061,663 | 28,640,003 | -4.73 % | **2.85 / 3.91** | **1.00 / 1.33** | 0.98 / 0.62 | 0.38 / 0.32 |
| text | T4 -m4 $compressed (`plz:3`) | 30,277,365 | 28,709,005 | -5.18 % | **2.45 / 3.70** | **0.86 / 1.29** | 0.69 / 0.52 | 0.23 / 0.22 |
| exe | T1 -m1 (`plz:2`) | 80,573,341 | 79,859,654 | -0.89 % | 1.70 / 1.11 | 1.71 / 1.12 | 0.99 / 0.33 | 1.00 / 0.33 |
| exe | T1 -m2 (`plz:4`) | 79,057,427 | 78,089,151 | -1.22 % | 5.51 / 4.08 | 5.51 / 4.08 | 1.66 / 0.54 | 1.66 / 0.55 |
| exe | T4 -m1 (`plz:1`) | 81,460,328 | 80,797,862 | -0.81 % | 1.70 / 1.36 | 0.57 / 0.52 | 0.92 / 0.42 | 0.31 / 0.21 |
| exe | T4 -m2 (`plz:3`) | 79,479,124 | 79,128,399 | -0.44 % | 3.14 / 3.08 | 1.08 / 1.03 | 1.25 / 0.53 | 0.49 / 0.28 |
| exe | T4 -m4 $compressed (`plz:3`) | 79,917,714 | 79,477,905 | -0.55 % | **3.08 / 3.25** | **1.02 / 1.07** | 0.85 / 0.44 | 0.36 / 0.21 |
| small | T1 -m1 (`plz:2`) | 4,690,757 | 4,556,561 | -2.86 % | **0.56 / 0.57** | **0.56 / 0.58** | 0.14 / 0.11 | 0.14 / 0.12 |
| small | T1 -m2 (`plz:4`) | 4,299,569 | 4,230,099 | -1.62 % | **0.93 / 1.07** | **0.94 / 1.07** | 0.18 / 0.13 | 0.18 / 0.14 |
| small | T4 -m1 (`plz:1`) | 4,727,630 | 4,649,454 | -1.65 % | 0.71 / 0.66 | 0.48 / 0.47 | 0.19 / 0.14 | 0.10 / 0.09 |
| small | T4 -m2 (`plz:3`) | 4,396,415 | 4,334,506 | -1.41 % | **0.91 / 1.05** | **0.55 / 0.67** | 0.21 / 0.14 | 0.12 / 0.10 |
| small | T4 -m4 $compressed (`plz:3`) | 4,413,401 | 4,332,622 | -1.83 % | **0.85 / 1.11** | **0.53 / 0.68** | 0.18 / 0.13 | 0.11 / 0.09 |
| document | T1 -m1 (`plz:2`) | 41,794,289 | 40,992,605 | -1.92 % | **1.22 / 1.38** | **1.22 / 1.38** | 0.63 / 0.36 | 0.63 / 0.37 |
| document | T1 -m2 (`plz:4`) | 39,949,183 | 38,982,101 | -2.42 % | **3.83 / 4.09** | **3.84 / 4.13** | 1.01 / 0.52 | 1.02 / 0.52 |
| document | T4 -m1 (`plz:1`) | 42,624,097 | 41,534,157 | -2.56 % | 1.49 / 1.45 | 0.55 / 0.54 | 0.80 / 0.45 | 0.25 / 0.20 |
| document | T4 -m2 (`plz:3`) | 40,562,832 | 39,819,202 | -1.83 % | **3.17 / 3.40** | **1.06 / 1.20** | 1.13 / 0.51 | 0.39 / 0.26 |
| document | T4 -m4 $compressed (`plz:3`) | 40,668,877 | 39,665,698 | -2.47 % | **2.83 / 3.38** | **1.06 / 1.11** | 0.82 / 0.43 | 0.29 / 0.19 |
| large | T1 -m1 (`plz:2`) | 79,570,422 | 78,486,251 | -1.36 % | 2.04 / 1.53 | 2.05 / 1.54 | 1.13 / 0.59 | 1.13 / 0.59 |
| large | T1 -m2 (`plz:4`) | 75,655,717 | 74,144,171 | -2.00 % | 7.56 / 7.18 | 7.57 / 7.19 | 1.86 / 0.85 | 1.86 / 0.85 |
| large | T4 -m1 (`plz:1`) | 80,096,432 | 78,656,993 | -1.80 % | 2.30 / 1.80 | 0.75 / 0.68 | 1.41 / 0.74 | 0.47 / 0.26 |
| large | T4 -m2 (`plz:3`) | 76,716,241 | 76,678,508 | -0.05 % | 5.29 / 4.18 | 1.68 / 1.41 | 2.03 / 0.84 | 0.59 / 0.40 |
| large | T4 -m4 $compressed (`plz:3`) | 76,828,425 | 76,710,910 | -0.15 % | 5.09 / 4.18 | 1.56 / 1.34 | 1.40 / 0.74 | 0.45 / 0.27 |
| archive | T1 -m1 (`plz:2`) | 67,646,429 | 66,793,769 | -1.26 % | 1.75 / 1.28 | 1.76 / 1.28 | 0.95 / 0.38 | 0.96 / 0.39 |
| archive | T1 -m2 (`plz:4`) | 65,912,043 | 65,193,266 | -1.09 % | 5.03 / 3.99 | 5.03 / 3.99 | 1.47 / 0.57 | 1.47 / 0.58 |
| archive | T4 -m1 (`plz:1`) | 68,341,150 | 67,306,699 | -1.51 % | 1.86 / 1.46 | 0.65 / 0.50 | 1.03 / 0.51 | 0.41 / 0.20 |
| archive | T4 -m2 (`plz:3`) | 66,314,139 | 65,807,208 | -0.76 % | 3.62 / 3.35 | 1.31 / 1.08 | 1.44 / 0.56 | 0.51 / 0.27 |
| archive | T4 -m4 $compressed (`plz:3`) | 66,531,275 | 65,724,543 | -1.21 % | 3.87 / 3.33 | 1.23 / 1.11 | 1.07 / 0.52 | 0.38 / 0.23 |
| image | T1 -m1 (`plz:2`) | 58,746,853 | 58,492,680 | -0.43 % | 1.68 / 1.34 | 1.68 / 1.35 | 0.89 / 0.40 | 0.89 / 0.41 |
| image | T1 -m2 (`plz:4`) | 56,861,907 | 56,128,471 | -1.29 % | **5.28 / 5.36** | **5.29 / 5.36** | 1.34 / 0.61 | 1.35 / 0.62 |
| image | T4 -m1 (`plz:1`) | 59,545,860 | 58,890,014 | -1.10 % | 1.79 / 1.56 | 0.63 / 0.56 | 1.10 / 0.56 | 0.35 / 0.23 |
| image | T4 -m2 (`plz:3`) | 57,422,990 | 57,391,953 | -0.05 % | **3.99 / 4.19** | **1.23 / 1.33** | 1.34 / 0.61 | 0.42 / 0.26 |
| image | T4 -m4 $compressed (`plz:3`) | 57,249,674 | 56,924,299 | -0.57 % | 3.80 / 3.75 | 1.27 / 1.26 | 1.12 / 0.55 | 0.36 / 0.20 |
| audio | T1 -m1 (`plz:2`) | 83,827,418 | 83,791,609 | -0.04 % | 1.92 / 1.26 | 1.93 / 1.26 | 1.03 / 0.39 | 1.03 / 0.40 |
| audio | T1 -m2 (`plz:4`) | 82,524,997 | 81,757,047 | -0.93 % | 6.16 / 4.84 | 6.17 / 4.85 | 1.69 / 0.64 | 1.69 / 0.64 |
| audio | T4 -m1 (`plz:1`) | 84,173,578 | 83,928,132 | -0.29 % | 2.08 / 1.50 | 0.69 / 0.60 | 1.12 / 0.55 | 0.35 / 0.23 |
| audio | T4 -m2 (`plz:3`) | 82,868,979 | 83,044,680 | **+0.21 %** | 4.71 / 3.94 | 1.46 / 1.43 | 1.73 / 0.62 | 0.54 / 0.30 |
| audio | T4 -m4 $compressed (`plz:3`) | 83,042,167 | 83,032,508 | -0.01 % | 4.98 / 3.85 | 1.54 / 1.45 | 1.21 / 0.53 | 0.34 / 0.21 |
| video | T1 -m1 (`plz:2`) | 64,745,387 | 64,409,731 | -0.52 % | 1.79 / 1.55 | 1.79 / 1.56 | 0.95 / 0.44 | 0.96 / 0.45 |
| video | T1 -m2 (`plz:4`) | 62,640,174 | 61,788,517 | -1.36 % | **5.01 / 6.10** | **5.03 / 6.11** | 1.33 / 0.62 | 1.34 / 0.63 |
| video | T4 -m1 (`plz:1`) | 66,763,444 | 65,451,648 | -1.96 % | 1.87 / 1.76 | **0.62 / 0.66** | 1.16 / 0.62 | 0.35 / 0.23 |
| video | T4 -m2 (`plz:3`) | 63,257,329 | 62,837,475 | -0.66 % | **4.40 / 5.20** | **1.34 / 1.64** | 1.60 / 0.68 | 0.46 / 0.27 |
| video | T4 -m4 $compressed (`plz:3`) | 63,609,571 | 63,056,869 | -0.87 % | **4.26 / 5.27** | **1.20 / 1.56** | 1.13 / 0.60 | 0.35 / 0.19 |
| font | T1 -m1 (`plz:2`) | 7,672,347 | 7,577,104 | -1.24 % | 0.32 / 0.32 | 0.33 / 0.32 | 0.13 / 0.09 | 0.14 / 0.10 |
| font | T1 -m2 (`plz:4`) | 6,929,099 | 6,717,691 | -3.05 % | **0.75 / 0.91** | **0.76 / 0.92** | 0.19 / 0.11 | 0.19 / 0.12 |
| font | T4 -m1 (`plz:1`) | 7,745,276 | 7,672,837 | -0.94 % | **0.44 / 0.45** | **0.19 / 0.20** | 0.21 / 0.13 | 0.08 / 0.06 |
| font | T4 -m2 (`plz:3`) | 7,253,698 | 7,085,828 | -2.31 % | **0.86 / 1.05** | **0.34 / 0.39** | 0.27 / 0.14 | 0.11 / 0.07 |
| font | T4 -m4 $compressed (`plz:3`) | 7,289,331 | 7,082,817 | -2.83 % | **0.78 / 1.00** | **0.29 / 0.37** | 0.21 / 0.12 | 0.10 / 0.06 |


Result: **decompression wins every cell** (CPU and wall, typically 2–5× faster); **size wins
every cell but one** (`audio`, `-m2` 4 threads: +0.21 %); **compression time still loses 24 of
60 cells**, almost all at the lazy levels on text-like and small-file data: `plz:3` against
`tor:5`/`tor:c3` inside `4x4` (text ×1.37–1.51, small ×1.15–1.31, font ×1.22–1.28, video
×1.18–1.24, document ×1.07–1.19, image ×1.05, exe `$compressed` ×1.06, TILIN `-m2` ×1.00–1.02
wall) and `plz:4` against `tor:6` with one thread (text ×1.34, font/video ×1.21, small ×1.15,
document ×1.07, image ×1.02); greedy levels lose only on text 4 threads (×1.06–1.10), font 4
threads (×1.02–1.05), video wall (×1.06) and small/document 1 thread (×1.02–1.13). Where
`plz` is slower it is also 0.6–5 % smaller. The lazy parser is memory-latency bound on these
data (hash-row and candidate loads); the per-position evaluation in assembler gained only ~5 %.
Timing noise on the shared machine was ±10–50 % between runs even pinned, so cells within
~5 % are not significant.

**Third round (2026-11-18): compression time.** Same goal (every cell against `tor`); this round
went after the 24 compression-time cells and the `audio` size cell. Encoder changes only (the
stream format and the decoder are unchanged):

- *Engine cache in `4x4`.* The cache that hands each `4x4` block an engine with its tables
  already allocated never matched at the row levels (its short-table check still assumed only
  the one-way levels had one), so every block of `plz:3`/`plz:4` inside `4x4` allocated and
  zeroed fresh tables (8–16 MB) and ran on cold memory. Fixed; on top of that a table is only
  cleared between streams if the previous stream wrote it (a text-only block never touches the
  rows, a binary one never touches the text table). This alone took most of the `4x4` binary
  cells (video, image, font, small) from ×1.0–1.2 to ×0.75–0.97.
- *Text table at the row levels.* Text blocks (the round-2 classifier) of levels 3–4 no longer
  use the 4/8-way rows: they use a direct table of 2-entry buckets (6-byte hash; 2^18 buckets
  at level 3, 2^20 at level 4, scaled with the window like the rows) with the one-way lazy
  evaluation, and insert only part of each match (level 3: the first and last 3 positions,
  level 4: the last 2). Binary blocks keep the rows. Options `t<bits>`, `g<entries>`,
  `e<insertions>`.
- *Greedy levels.* On text blocks levels 1–2 hash into only 2^14 / 2^17 entries of their table
  (fresher and cache-resident: smaller output too), and they only try block splits on binary
  blocks (`q2`), where the split pays for its estimate. Level 4's short table is 2^12.
- *Assembler and parser.* The prefetch of the entry 8 positions ahead moved into
  `PlzEval1`/`PlzEvalRows`; the lazy parser calls them directly (no Pascal wrapper per
  position) and copies the rep offsets once per match instead of once per position.
- `v<n>` (shorter hash on binary blocks, off by default) now skips near-random blocks.
- Memory-to-memory (`4x4`) the window shrinks to the block (power of 2, ≥ 64 KB), so small
  blocks get small tables; `tests/plz.sh` checks that this equals streaming with that window.

Measured again (2026-11-18, all 60 cells): each cell is 3 interleaved rounds (`tor` then `plz`,
each run pinned with `taskset` to the idlest physical cores of the shared 64-core machine,
`nice -n10`), best of 3 per side; CPU = user + system (the decision criterion), wall shown too;
bold = `plz` worse. Logs: `/mnt/IA_LAB/agentes/PArc/lz-new/logs/final3/`.

| data | cell | tor size | plz size | Δ size | comp CPU tor/plz | comp wall tor/plz | dec CPU tor/plz | dec wall tor/plz |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| tilin512 | T1 -m1 (`plz:2`) | 284,628,505 | 281,361,777 | -1.15 % | 7.33 / 5.20 | 7.40 / 5.22 | 4.10 / 1.82 | 4.10 / 1.82 |
| tilin512 | T1 -m2 (`plz:4`) | 270,565,702 | 266,290,682 | -1.58 % | 23.02 / 16.77 | 23.03 / 16.78 | 5.79 / 2.23 | 5.80 / 2.23 |
| tilin512 | T4 -m1 (`plz:1`) | 289,006,803 | 285,199,896 | -1.32 % | 7.00 / 6.04 | 2.10 / 1.91 | 4.56 / 2.10 | 1.33 / 0.69 |
| tilin512 | T4 -m2 (`plz:3`) | 274,584,657 | 269,518,058 | -1.85 % | 17.53 / 13.65 | 4.87 / 3.95 | 6.71 / 2.55 | 1.90 / 0.97 |
| tilin512 | T4 -m4 $compressed (`plz:3`) | 276,647,421 | 271,192,397 | -1.97 % | 18.05 / 13.20 | 5.13 / 3.93 | 4.42 / 2.15 | 1.29 / 0.68 |
| TILIN | T1 -m1 (`plz:2`) | 1,078,738,066 | 1,071,462,943 | -0.67 % | 22.25 / 13.47 | 22.26 / 13.48 | 12.85 / 3.74 | 12.85 / 3.75 |
| TILIN | T1 -m2 (`plz:4`) | 1,055,483,194 | 1,046,650,199 | -0.84 % | 68.92 / 36.99 | 69.29 / 37.30 | 20.08 / 5.43 | 20.09 / 5.43 |
| TILIN | T4 -m1 (`plz:1`) | 1,091,769,634 | 1,087,588,940 | -0.38 % | 18.62 / 17.40 | 5.22 / 5.03 | 9.22 / 5.05 | 3.12 / 2.14 |
| TILIN | T4 -m2 (`plz:3`) | 1,071,314,861 | 1,065,878,213 | -0.51 % | 33.71 / 27.62 | 9.67 / 7.60 | 12.50 / 6.18 | 4.41 / 3.03 |
| TILIN | T4 -m4 $compressed (`plz:3`) | 1,072,970,322 | 1,066,969,400 | -0.56 % | 35.84 / 25.86 | 9.80 / 7.15 | 9.77 / 5.33 | 3.38 / 2.21 |
| text | T1 -m1 (`plz:2`) | 32,081,028 | 31,342,044 | -2.30 % | 1.19 / 1.14 | 1.20 / 1.16 | 0.53 / 0.35 | 0.54 / 0.36 |
| text | T1 -m2 (`plz:4`) | 29,429,591 | 28,750,178 | -2.31 % | 3.31 / 3.17 | 3.32 / 3.18 | 0.76 / 0.55 | 0.76 / 0.56 |
| text | T4 -m1 (`plz:1`) | 32,211,864 | 31,403,873 | -2.51 % | 1.51 / 1.35 | 0.62 / 0.57 | 0.72 / 0.45 | 0.24 / 0.19 |
| text | T4 -m2 (`plz:3`) | 30,061,663 | 28,583,701 | -4.92 % | **2.74 / 2.76** | 0.97 / 0.95 | 0.96 / 0.57 | 0.35 / 0.26 |
| text | T4 -m4 $compressed (`plz:3`) | 30,277,365 | 28,671,662 | -5.30 % | **2.46 / 2.61** | **0.89 / 0.95** | 0.62 / 0.46 | 0.23 / 0.20 |
| exe | T1 -m1 (`plz:2`) | 80,573,341 | 79,859,654 | -0.89 % | 1.65 / 1.28 | 1.66 / 1.28 | 0.94 / 0.33 | 0.95 / 0.34 |
| exe | T1 -m2 (`plz:4`) | 79,057,427 | 78,126,172 | -1.18 % | 5.88 / 3.50 | 5.89 / 3.51 | 1.55 / 0.50 | 1.56 / 0.51 |
| exe | T4 -m1 (`plz:1`) | 81,460,328 | 80,800,220 | -0.81 % | 1.66 / 1.38 | 0.56 / 0.52 | 0.86 / 0.41 | 0.28 / 0.20 |
| exe | T4 -m2 (`plz:3`) | 79,479,124 | 79,139,051 | -0.43 % | 3.16 / 2.36 | 1.10 / 0.83 | 1.11 / 0.50 | 0.45 / 0.27 |
| exe | T4 -m4 $compressed (`plz:3`) | 79,917,714 | 79,491,377 | -0.53 % | 2.91 / 2.38 | 0.98 / 0.84 | 0.80 / 0.43 | 0.33 / 0.20 |
| small | T1 -m1 (`plz:2`) | 4,690,757 | 4,567,954 | -2.62 % | 0.52 / 0.52 | 0.53 / 0.52 | 0.12 / 0.10 | 0.12 / 0.11 |
| small | T1 -m2 (`plz:4`) | 4,299,569 | 4,277,000 | -0.52 % | **0.78 / 0.82** | **0.79 / 0.83** | 0.17 / 0.12 | 0.18 / 0.13 |
| small | T4 -m1 (`plz:1`) | 4,727,630 | 4,671,896 | -1.18 % | 0.67 / 0.63 | 0.46 / 0.46 | 0.17 / 0.14 | 0.10 / 0.09 |
| small | T4 -m2 (`plz:3`) | 4,396,415 | 4,367,284 | -0.66 % | 0.90 / 0.86 | **0.58 / 0.61** | 0.21 / 0.14 | 0.12 / 0.10 |
| small | T4 -m4 $compressed (`plz:3`) | 4,413,401 | 4,366,223 | -1.07 % | 0.90 / 0.87 | **0.56 / 0.57** | 0.16 / 0.13 | 0.11 / 0.09 |
| document | T1 -m1 (`plz:2`) | 41,794,289 | 41,066,767 | -1.74 % | 1.30 / 1.08 | 1.31 / 1.09 | 0.62 / 0.30 | 0.62 / 0.32 |
| document | T1 -m2 (`plz:4`) | 39,949,183 | 39,096,238 | -2.14 % | 3.57 / 3.08 | 3.58 / 3.09 | 0.92 / 0.47 | 0.92 / 0.48 |
| document | T4 -m1 (`plz:1`) | 42,624,097 | 41,624,430 | -2.35 % | 1.43 / 1.37 | 0.56 / 0.52 | 0.76 / 0.44 | 0.25 / 0.19 |
| document | T4 -m2 (`plz:3`) | 40,562,832 | 39,825,904 | -1.82 % | 3.08 / 2.83 | 1.01 / 1.01 | 1.06 / 0.48 | 0.34 / 0.25 |
| document | T4 -m4 $compressed (`plz:3`) | 40,668,877 | 39,677,170 | -2.44 % | 2.69 / 2.54 | 0.90 / 0.88 | 0.79 / 0.44 | 0.27 / 0.20 |
| large | T1 -m1 (`plz:2`) | 79,570,422 | 78,645,219 | -1.16 % | 2.05 / 1.40 | 2.07 / 1.41 | 1.11 / 0.52 | 1.11 / 0.52 |
| large | T1 -m2 (`plz:4`) | 75,655,717 | 74,522,634 | -1.50 % | 7.50 / 4.82 | 7.51 / 4.83 | 1.74 / 0.88 | 1.75 / 0.89 |
| large | T4 -m1 (`plz:1`) | 80,096,432 | 79,073,471 | -1.28 % | 2.23 / 1.65 | 0.71 / 0.58 | 1.35 / 0.68 | 0.43 / 0.27 |
| large | T4 -m2 (`plz:3`) | 76,716,241 | 76,594,564 | -0.16 % | 5.36 / 3.28 | 1.66 / 1.09 | 1.94 / 0.79 | 0.57 / 0.34 |
| large | T4 -m4 $compressed (`plz:3`) | 76,828,425 | 76,624,711 | -0.27 % | 5.09 / 3.22 | 1.58 / 1.02 | 1.35 / 0.70 | 0.38 / 0.26 |
| archive | T1 -m1 (`plz:2`) | 67,646,429 | 66,818,361 | -1.22 % | 1.61 / 1.09 | 1.62 / 1.10 | 0.86 / 0.37 | 0.87 / 0.37 |
| archive | T1 -m2 (`plz:4`) | 65,912,043 | 65,317,774 | -0.90 % | 5.10 / 3.29 | 5.11 / 3.30 | 1.39 / 0.55 | 1.39 / 0.55 |
| archive | T4 -m1 (`plz:1`) | 68,341,150 | 67,341,675 | -1.46 % | 1.77 / 1.46 | 0.60 / 0.49 | 1.02 / 0.50 | 0.37 / 0.21 |
| archive | T4 -m2 (`plz:3`) | 66,314,139 | 65,825,846 | -0.74 % | 3.81 / 2.64 | 1.23 / 0.83 | 1.40 / 0.57 | 0.50 / 0.30 |
| archive | T4 -m4 $compressed (`plz:3`) | 66,531,275 | 65,761,537 | -1.16 % | 3.62 / 2.97 | 1.19 / 0.98 | 1.04 / 0.51 | 0.35 / 0.20 |
| image | T1 -m1 (`plz:2`) | 58,746,853 | 58,492,680 | -0.43 % | 1.55 / 1.23 | 1.56 / 1.24 | 0.80 / 0.38 | 0.80 / 0.39 |
| image | T1 -m2 (`plz:4`) | 56,861,907 | 56,353,441 | -0.89 % | 4.99 / 3.76 | 5.05 / 3.91 | 1.22 / 0.59 | 1.23 / 0.59 |
| image | T4 -m1 (`plz:1`) | 59,545,860 | 58,890,108 | -1.10 % | 1.70 / 1.53 | 0.61 / 0.53 | 0.96 / 0.52 | 0.32 / 0.19 |
| image | T4 -m2 (`plz:3`) | 57,422,990 | 57,392,168 | -0.05 % | 3.97 / 2.97 | 1.27 / 0.99 | 1.35 / 0.57 | 0.44 / 0.25 |
| image | T4 -m4 $compressed (`plz:3`) | 57,249,674 | 56,924,478 | -0.57 % | 3.98 / 3.13 | 1.32 / 1.00 | 0.99 / 0.55 | 0.32 / 0.21 |
| audio | T1 -m1 (`plz:2`) | 83,827,418 | 83,791,609 | -0.04 % | 1.97 / 1.16 | 2.02 / 1.16 | 1.05 / 0.37 | 1.05 / 0.38 |
| audio | T1 -m2 (`plz:4`) | 82,524,997 | 81,816,431 | -0.86 % | 6.56 / 4.15 | 6.73 / 4.16 | 1.68 / 0.59 | 1.69 / 0.60 |
| audio | T4 -m1 (`plz:1`) | 84,173,578 | 83,929,774 | -0.29 % | 2.10 / 1.50 | 0.72 / 0.54 | 1.09 / 0.55 | 0.35 / 0.21 |
| audio | T4 -m2 (`plz:3`) | 82,868,979 | 83,051,399 | **+0.22 %** | 4.52 / 2.89 | 1.37 / 1.07 | 1.65 / 0.63 | 0.48 / 0.28 |
| audio | T4 -m4 $compressed (`plz:3`) | 83,042,167 | 83,039,775 | -0.00 % | 4.62 / 2.76 | 1.41 / 1.02 | 1.13 / 0.53 | 0.36 / 0.20 |
| video | T1 -m1 (`plz:2`) | 64,745,387 | 64,409,731 | -0.52 % | 1.74 / 1.44 | 1.75 / 1.44 | 0.93 / 0.40 | 0.93 / 0.40 |
| video | T1 -m2 (`plz:4`) | 62,640,174 | 62,072,646 | -0.91 % | 5.83 / 4.67 | 5.83 / 4.68 | 1.37 / 0.65 | 1.38 / 0.65 |
| video | T4 -m1 (`plz:1`) | 66,763,444 | 65,453,930 | -1.96 % | 1.83 / 1.81 | **0.58 / 0.61** | 1.12 / 0.58 | 0.32 / 0.20 |
| video | T4 -m2 (`plz:3`) | 63,257,329 | 62,837,815 | -0.66 % | 4.15 / 4.14 | 1.27 / 1.22 | 1.63 / 0.64 | 0.48 / 0.25 |
| video | T4 -m4 $compressed (`plz:3`) | 63,609,571 | 63,070,779 | -0.85 % | 4.78 / 4.20 | 1.39 / 1.32 | 1.17 / 0.62 | 0.33 / 0.20 |
| font | T1 -m1 (`plz:2`) | 7,672,347 | 7,591,492 | -1.05 % | 0.32 / 0.29 | 0.33 / 0.29 | 0.14 / 0.09 | 0.14 / 0.10 |
| font | T1 -m2 (`plz:4`) | 6,929,099 | 6,736,068 | -2.79 % | 0.79 / 0.76 | 0.79 / 0.76 | 0.20 / 0.11 | 0.20 / 0.12 |
| font | T4 -m1 (`plz:1`) | 7,745,276 | 7,712,329 | -0.43 % | **0.44 / 0.45** | 0.19 / 0.19 | 0.21 / 0.13 | 0.09 / 0.06 |
| font | T4 -m2 (`plz:3`) | 7,253,698 | 7,112,475 | -1.95 % | 0.85 / 0.77 | 0.33 / 0.33 | 0.24 / 0.15 | 0.10 / 0.08 |
| font | T4 -m4 $compressed (`plz:3`) | 7,289,331 | 7,115,927 | -2.38 % | 0.75 / 0.73 | **0.28 / 0.30** | 0.19 / 0.13 | 0.07 / 0.06 |

Result: **decompression wins every cell** (CPU, 1.2–3.7× faster). **Size wins 59 of 60**:
`audio` `-m2` 4 threads is still +0.22 % (`-m4 $compressed` on the same data is −0.00 %).
**Compression CPU wins 56 of 60** (was 36): the remaining losses are `text` inside `4x4`
(`plz:3` against `tor:c3` ×1.06, against `tor:5` ×1.01; both 5 % smaller), `small` `-m2` one
thread (`plz:4` ×1.05) and `font` `-m1` 4 threads (`plz:1` ×1.02); the last two won in the
previous runs of this round (×0.95–0.97), so they are within the noise (±5 % on this shared
machine even pinned and interleaved). A few 4-thread cells lose on wall time only, within the
same noise.

What is left and why:

- *`audio` size.* Per file, `plz` loses on 16-bit PCM of low amplitude: on `example.wav` (16-bit
  stereo, samples near zero) `tor:3` is 5 % smaller than even `plz:7`, and its 16-bit symbol
  entropy is 15 % below its byte entropy; the sizes say `tor` gets 2-byte structure that `plz`
  cannot express (minimum match 3, one literal table per block). `v4` (4-byte hash on binary
  blocks) closes it to +0.00…+0.02 % but costs ×1.05–1.2 time on video/image/document, so it
  stays off. A real fix needs a format change (2-byte rep matches or literal contexts).
- *`text` inside `4x4`.* With one thread `plz:3` already beats `tor:c3` on the same chain
  (1.80 s against 1.96 s of CPU); with 4 threads `plz` grows more (+0.6 s against +0.3 s). The
  profile is the same at 1 and 4 threads (half the time in the evaluation loads of the text
  table and the window), so the extra cost is memory contention between the 4 workers, not
  code; a 2^17 table (`t17`) did not change it.

**Tornado removed (2026-11-20).** The presets switched to the round-3 cells (`1binary = plz:2`,
`2binary = plz:4`, `ex1binary = xplz:1`, `ex2binary = xplz:3`, `4$compressed = 4rep + eplz:3`,
`4x$compressed = eplz:3:8m`, `bmpfastest = mm:d1 + 1binary`, `3xt = dict:64m:80% + plz:5:96m`;
`xplz = 4x4:plz`, `eplz = (|x)plz`) and Tornado was deleted: encoder (Pascal and FreeArc's C++
with its bridge), decoder, `reference/.../Tornado`, the C++ steps of `build.sh` and the tor
tests (~16,900 lines). The build needs only FPC; Linux binaries link libc/libm, the `.exe`
only Windows system DLLs. `tor`/`xtor`/`etor` given with `-m` fail (exit 3, hint to use
`plz`); `tor` blocks of older archives fail with "extract this archive with PArc 0.0.5".

Sanity check of the whole presets, old `main` (8ab0ae4, `tor`) against the new build, with the
groups (`$compressed`, `$text`...) as in real use. Data: `mix` = the `small`, `font`, `document`
and `exe` sets (256 MB, 7,201 files) and `TILIN.tar`. Levels whose method changed, measured one
at a time on a quiet machine (load ~5), old/new interleaved, best of 3 (mix) or 2 (TILIN),
pinned to idle physical cores; CPU = user + system. Logs:
`/mnt/IA_LAB/agentes/PArc/notor/logs/bench2.csv`.

| data | cell | old size | new size | Δ | comp wall old/new | comp CPU old/new | dec wall old/new | dec CPU old/new |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| mix | T1 -m1 | 141,666,657 | 139,924,545 | -1.23 % | 4.12 / 3.31 | 4.12 / 3.28 | 2.02 / 0.82 | 2.02 / 0.81 |
| mix | T1 -m2 | 130,671,916 | 128,831,831 | -1.41 % | 8.94 / 8.13 | 8.88 / 7.97 | 3.03 / 1.63 | 3.01 / 1.62 |
| mix | T1 -m3 | 126,845,173 | 126,577,194 | -0.21 % | 18.52 / 18.34 | 18.48 / 18.29 | 5.25 / 4.68 | 5.23 / 4.67 |
| mix | T1 -m4 | 124,822,486 | 124,579,537 | -0.19 % | 31.05 / 30.30 | 31.02 / 30.22 | 5.40 / 4.49 | 5.38 / 4.49 |
| mix | T4 -m1 | 143,240,238 | 141,452,892 | -1.25 % | 1.36 / 1.22 | 3.78 / 3.32 | 0.58 / 0.42 | 1.82 / 0.99 |
| mix | T4 -m2 | 132,297,063 | 130,761,945 | -1.16 % | 2.63 / 2.56 | 7.86 / 7.30 | 0.83 / 0.55 | 2.74 / 1.81 |
| mix | T4 -m3 | 126,471,835 | 126,434,015 | -0.03 % | 7.94 / 8.02 | 25.67 / 25.80 | 1.43 / 1.39 | 4.44 / 4.34 |
| mix | T4 -m4 | 125,937,969 | **125,956,437** | **+0.01 %** | 10.59 / 10.72 | 29.13 / 29.17 | 1.77 / 1.79 | 5.03 / 4.87 |
| TILIN | T1 -m1 | 1,078,738,066 | 1,071,462,943 | -0.67 % | 22.13 / 13.77 | 22.09 / 13.49 | 13.23 / 3.81 | 13.20 / 3.80 |
| TILIN | T1 -m2 | 1,055,483,194 | 1,046,650,199 | -0.84 % | 69.37 / 37.60 | 69.21 / 37.53 | 21.05 / 5.29 | 21.01 / 5.27 |
| TILIN | T4 -m1 | 1,091,769,634 | 1,087,588,940 | -0.38 % | 5.55 / 5.05 | 19.49 / 16.65 | 3.32 / 2.28 | 9.58 / 5.29 |
| TILIN | T4 -m2 | 1,071,314,861 | 1,065,878,213 | -0.51 % | 10.07 / 8.10 | 36.00 / 28.42 | 4.43 / 3.14 | 13.27 / 6.24 |

`-m3`/`-m4` change only on `$compressed` files (`document` has some): the sizes there move by
±0.2 % and the times are within noise (mix T4 `-m4` is +18 KB, +0.01 %, from `4x4:plz:3`
against `4x4:tor:c3` on those files). `-m5`…`-m9` (and TILIN `-m3`…`-m9`, a single `.tar`
with no `$compressed` file) use exactly the same methods as before (`--print-config` differs
only in the lines above) and gave byte-identical sizes in a first, parallel run (mix T1/T4
`-m1`…`-m9`, TILIN T4 `-m1`…`-m9`; its times were too noisy to report: load ~30).

**Measurements** (2026-11-17, one `parc` binary containing both codecs; a 64-core Xeon
E5-2697A v4 shared with other jobs, `nice -n10`, best of 2 runs; CPU = user + system of the
process, so the 4-thread rows show total work; decompression = `parc t`). Data:
`tilin_512m.tar` (first 512 MB of TILIN), `TILIN.tar` (1.876 GB), and the broad-sweep sets
(directories of 17–150 MB). Methods are the chains the presets use today for `-m1`/`-m2` with
`PARC_THREADS=1` (`tor:4:8mb:h4m`, `tor:6`) and ≥ 2 (`4x4:tor:3:8mb`, `4x4:tor:5`) and the
`$compressed` chain of `-m4` (`4x4:tor:c3`), each against its `plz` level. Logs and CSV:
`/mnt/IA_LAB/agentes/PArc/lz-new/logs/final/`.

**Codec alone** (`tests/plz_bench.lpr`: the stage in memory, one thread, best of 2; CPU = process CPU; sizes in MB)

| file | tor | size | comp CPU | dec CPU | plz | size | Δ | comp CPU | dec CPU |
|---|---|---:|---:|---:|---|---:|---:|---:|---:|
| tilin_512m.tar | `tor:3:8mb` | 299.40 | 4.756 | 3.878 | `plz:1` | 288.83 | -3.53 % | 4.385 | 1.639 |
| tilin_512m.tar | `tor:4:8mb:h4m` | 290.26 | 6.556 | 4.171 | `plz:2` | 284.87 | -1.85 % | 4.695 | 1.753 |
| tilin_512m.tar | `tor:5` | 278.61 | 12.042 | 5.411 | `plz:3` | 272.70 | -2.12 % | 11.574 | 1.805 |
| tilin_512m.tar | `tor:c3` | 278.80 | 12.952 | 3.966 | `plz:3` | 272.70 | -2.19 % | 11.574 | 1.805 |
| tilin_512m.tar | `tor:6` | 273.77 | 19.330 | 5.592 | `plz:4` | 269.94 | -1.40 % | 11.808 | 1.643 |
| tilin_512m.tar | `tor:7:96m:h64m` | 269.16 | 53.103 | 5.025 | `plz:5:96m` | 267.52 | -0.61 % | 16.224 | 1.595 |
| set_exe.tar | `tor:3:8mb` | 84.94 | 1.205 | 0.936 | `plz:1` | 83.02 | -2.26 % | 0.807 | 0.275 |
| set_exe.tar | `tor:4:8mb:h4m` | 83.10 | 1.410 | 0.951 | `plz:2` | 82.22 | -1.06 % | 0.854 | 0.272 |
| set_exe.tar | `tor:5` | 81.89 | 3.021 | 1.390 | `plz:3` | 80.92 | -1.18 % | 1.872 | 0.290 |
| set_exe.tar | `tor:c3` | 81.92 | 3.058 | 0.915 | `plz:3` | 80.92 | -1.22 % | 1.872 | 0.290 |
| set_exe.tar | `tor:6` | 81.32 | 4.095 | 1.463 | `plz:4` | 80.11 | -1.49 % | 2.186 | 0.359 |
| set_exe.tar | `tor:7:96m:h64m` | 80.86 | 12.821 | 1.368 | `plz:5:96m` | 78.68 | -2.69 % | 2.858 | 0.370 |
| set_text.tar | `tor:3:8mb` | 32.45 | 0.659 | 0.476 | `plz:1` | 32.09 | -1.10 % | 0.877 | 0.314 |
| set_text.tar | `tor:4:8mb:h4m` | 32.25 | 0.785 | 0.454 | `plz:2` | 31.26 | -3.09 % | 0.885 | 0.296 |
| set_text.tar | `tor:5` | 30.13 | 1.603 | 0.601 | `plz:3` | 28.74 | -4.63 % | 2.382 | 0.307 |
| set_text.tar | `tor:c3` | 30.32 | 1.601 | 0.449 | `plz:3` | 28.74 | -5.21 % | 2.382 | 0.307 |
| set_text.tar | `tor:6` | 29.62 | 2.157 | 0.629 | `plz:4` | 28.41 | -4.11 % | 2.893 | 0.406 |
| set_text.tar | `tor:7:96m:h64m` | 28.62 | 6.117 | 0.554 | `plz:5:96m` | 27.82 | -2.81 % | 4.303 | 0.383 |
| set_document.tar | `tor:3:8mb` | 52.00 | 0.892 | 0.653 | `plz:1` | 49.57 | -4.68 % | 0.792 | 0.274 |
| set_document.tar | `tor:4:8mb:h4m` | 49.79 | 1.061 | 0.622 | `plz:2` | 49.00 | -1.59 % | 0.853 | 0.269 |
| set_document.tar | `tor:5` | 48.28 | 2.204 | 0.884 | `plz:3` | 47.28 | -2.07 % | 1.939 | 0.279 |
| set_document.tar | `tor:c3` | 48.48 | 2.069 | 0.590 | `plz:3` | 47.28 | -2.47 % | 1.939 | 0.279 |
| set_document.tar | `tor:6` | 47.90 | 2.740 | 0.912 | `plz:4` | 47.06 | -1.77 % | 2.544 | 0.390 |
| set_document.tar | `tor:7:96m:h64m` | 47.32 | 8.177 | 0.854 | `plz:5:96m` | 46.82 | -1.05 % | 2.879 | 0.340 |
| set_small.tar | `tor:3:8mb` | 4.82 | 0.133 | 0.073 | `plz:1` | 4.75 | -1.44 % | 0.165 | 0.068 |
| set_small.tar | `tor:4:8mb:h4m` | 4.76 | 0.180 | 0.083 | `plz:2` | 4.71 | -0.96 % | 0.192 | 0.075 |
| set_small.tar | `tor:5` | 4.43 | 0.306 | 0.105 | `plz:3` | 4.37 | -1.40 % | 0.390 | 0.073 |
| set_small.tar | `tor:c3` | 4.45 | 0.307 | 0.083 | `plz:3` | 4.37 | -1.77 % | 0.390 | 0.073 |
| set_small.tar | `tor:6` | 4.38 | 0.388 | 0.099 | `plz:4` | 4.33 | -1.19 % | 0.482 | 0.076 |
| set_small.tar | `tor:7:96m:h64m` | 4.29 | 0.990 | 0.101 | `plz:5:96m` | 4.28 | -0.09 % | 0.715 | 0.087 |
| set_large.tar | `tor:3:8mb` | 80.91 | 1.264 | 0.970 | `plz:1` | 79.99 | -1.15 % | 1.153 | 0.445 |
| set_large.tar | `tor:4:8mb:h4m` | 80.17 | 1.730 | 0.981 | `plz:2` | 78.60 | -1.96 % | 1.184 | 0.401 |
| set_large.tar | `tor:5` | 76.93 | 3.513 | 1.398 | `plz:3` | 76.61 | -0.42 % | 2.700 | 0.421 |
| set_large.tar | `tor:c3` | 76.97 | 3.911 | 1.072 | `plz:3` | 76.61 | -0.47 % | 2.700 | 0.421 |
| set_large.tar | `tor:6` | 76.16 | 4.962 | 1.406 | `plz:4` | 76.15 | -0.01 % | 3.320 | 0.526 |
| set_large.tar | `tor:7:96m:h64m` | 74.60 | 13.826 | 1.402 | `plz:5:96m` | 75.60 | +1.34 % | 5.277 | 0.530 |
| set_archive.tar | `tor:3:8mb` | 68.71 | 1.173 | 0.810 | `plz:1` | 67.52 | -1.73 % | 0.734 | 0.291 |
| set_archive.tar | `tor:4:8mb:h4m` | 67.74 | 1.223 | 0.767 | `plz:2` | 67.13 | -0.90 % | 0.805 | 0.288 |
| set_archive.tar | `tor:5` | 66.33 | 2.698 | 1.165 | `plz:3` | 65.80 | -0.79 % | 1.773 | 0.305 |
| set_archive.tar | `tor:c3` | 66.61 | 2.649 | 0.780 | `plz:3` | 65.80 | -1.21 % | 1.773 | 0.305 |
| set_archive.tar | `tor:6` | 66.15 | 3.282 | 1.182 | `plz:4` | 65.64 | -0.76 % | 2.208 | 0.394 |
| set_archive.tar | `tor:7:96m:h64m` | 65.78 | 10.823 | 1.171 | `plz:5:96m` | 65.53 | -0.38 % | 2.809 | 0.381 |
| set_image.tar | `tor:3:8mb` | 61.64 | 0.960 | 0.751 | `plz:1` | 59.28 | -3.84 % | 0.765 | 0.315 |
| set_image.tar | `tor:4:8mb:h4m` | 58.91 | 1.165 | 0.708 | `plz:2` | 59.12 | +0.35 % | 0.850 | 0.304 |
| set_image.tar | `tor:5` | 57.04 | 2.664 | 1.042 | `plz:3` | 57.08 | +0.07 % | 2.189 | 0.330 |
| set_image.tar | `tor:c3` | 57.33 | 2.587 | 0.724 | `plz:3` | 57.08 | -0.42 % | 2.189 | 0.330 |
| set_image.tar | `tor:6` | 56.84 | 3.178 | 1.049 | `plz:4` | 56.84 | +0.00 % | 2.862 | 0.438 |
| set_image.tar | `tor:7:96m:h64m` | 56.27 | 10.257 | 1.085 | `plz:5:96m` | 56.70 | +0.76 % | 3.615 | 0.422 |
| set_audio.tar | `tor:3:8mb` | 84.15 | 1.384 | 0.959 | `plz:1` | 83.97 | -0.21 % | 0.778 | 0.322 |
| set_audio.tar | `tor:4:8mb:h4m` | 83.88 | 1.716 | 0.974 | `plz:2` | 83.95 | +0.09 % | 0.909 | 0.330 |
| set_audio.tar | `tor:5` | 82.86 | 3.610 | 1.435 | `plz:3` | 82.89 | +0.04 % | 2.144 | 0.353 |
| set_audio.tar | `tor:c3` | 83.03 | 4.146 | 1.132 | `plz:3` | 82.89 | -0.17 % | 2.144 | 0.353 |
| set_audio.tar | `tor:6` | 82.74 | 4.789 | 1.572 | `plz:4` | 82.77 | +0.04 % | 2.535 | 0.415 |
| set_audio.tar | `tor:7:96m:h64m` | 82.39 | 13.032 | 1.417 | `plz:5:96m` | 82.64 | +0.30 % | 3.334 | 0.428 |
| set_font.tar | `tor:3:8mb` | 7.89 | 0.187 | 0.109 | `plz:1` | 7.93 | +0.56 % | 0.179 | 0.072 |
| set_font.tar | `tor:4:8mb:h4m` | 7.72 | 0.243 | 0.119 | `plz:2` | 7.80 | +0.97 % | 0.218 | 0.081 |
| set_font.tar | `tor:5` | 7.25 | 0.504 | 0.170 | `plz:3` | 7.29 | +0.54 % | 0.530 | 0.082 |
| set_font.tar | `tor:c3` | 7.31 | 0.410 | 0.111 | `plz:3` | 7.29 | -0.37 % | 0.530 | 0.082 |
| set_font.tar | `tor:6` | 7.17 | 0.664 | 0.168 | `plz:4` | 7.25 | +1.13 % | 0.634 | 0.093 |
| set_font.tar | `tor:7:96m:h64m` | 7.03 | 1.542 | 0.165 | `plz:5:96m` | 7.22 | +2.74 % | 0.865 | 0.089 |

Totals over the files:

| tor | size | comp CPU | dec CPU | plz | size | Δ | comp CPU | dec CPU |
|---|---:|---:|---:|---|---:|---:|---:|---:|
| `tor:3:8mb` | 776.91 | 12.61 | 9.61 | `plz:1` | 756.95 | -2.57 % | 10.64 | 4.01 |
| `tor:4:8mb:h4m` | 758.58 | 16.07 | 9.83 | `plz:2` | 748.66 | -1.31 % | 11.45 | 4.07 |
| `tor:5` | 733.75 | 32.16 | 13.60 | `plz:3` | 723.68 | -1.37 % | 27.49 | 4.24 |
| `tor:c3` | 735.21 | 33.69 | 9.82 | `plz:3` | 723.68 | -1.57 % | 27.49 | 4.24 |
| `tor:6` | 726.06 | 45.58 | 14.07 | `plz:4` | 718.51 | -1.04 % | 31.47 | 4.74 |
| `tor:7:96m:h64m` | 716.31 | 130.69 | 13.14 | `plz:5:96m` | 712.80 | -0.49 % | 42.88 | 4.62 |

**tilin_512m.tar through parc (best of 2 runs, nice -n10)**

| data | thr | tor method | size MB | comp wall/CPU s | dec wall/CPU s | plz method | size MB | Δ size | comp wall/CPU s | dec wall/CPU s |
|---|---:|---|---:|---:|---:|---|---:|---:|---:|---:|
| tilin512 | 1 | `rep:96m:256:c256+tor:4:8mb:h4m` | 284.63 | 6.91 / 6.75 | 4.04 / 4.04 | `rep:96m:256:c256+plz:2` | 282.24 | -0.84 % | 5.05 / 5.04 | 1.66 / 1.66 |
| tilin512 | 1 | `rep:96m:256:c256+exe+delta+tor:6` | 270.57 | 19.52 / 19.52 | 5.77 / 5.77 | `rep:96m:256:c256+exe+delta+plz:4` | 265.84 | -1.75 % | 14.79 / 14.76 | 2.20 / 2.20 |
| tilin512 | 4 | `rep:96m:256:c256+4x4:tor:3:8mb` | 289.01 | 1.97 / 7.36 | 1.17 / 4.52 | `rep:96m:256:c256+4x4:plz:1` | 285.73 | -1.13 % | 1.78 / 6.58 | 0.68 / 2.21 |
| tilin512 | 4 | `rep:96m:256:c256+exe+4x4:tor:5` | 274.58 | 4.14 / 15.46 | 1.74 / 6.60 | `rep:96m:256:c256+exe+4x4:plz:3` | 270.30 | -1.56 % | 3.57 / 12.69 | 1.00 / 2.53 |
| tilin512 | 4 | `rep:96m+4x4:tor:c3` | 276.65 | 3.98 / 14.73 | 1.25 / 4.54 | `rep:96m+4x4:plz:3` | 272.00 | -1.68 % | 3.34 / 11.96 | 0.65 / 2.15 |
| tilin512 | 1 | `tor:4:8mb:h4m` | 290.26 | 5.34 / 5.33 | 3.60 / 3.58 | `plz:2` | 284.87 | -1.85 % | 3.73 / 3.70 | 1.50 / 1.50 |
| tilin512 | 1 | `tor:6` | 273.77 | 14.89 / 14.85 | 5.10 / 5.07 | `plz:4` | 269.94 | -1.40 % | 10.28 / 10.28 | 1.59 / 1.58 |
| tilin512 | 4 | `4x4:tor:3:8mb` | 299.07 | 1.60 / 6.14 | 1.20 / 4.65 | `4x4:plz:1` | 292.86 | -2.08 % | 1.22 / 4.61 | 0.56 / 2.18 |
| tilin512 | 4 | `4x4:tor:5` | 280.53 | 3.76 / 13.90 | 1.63 / 6.17 | `4x4:plz:3` | 275.44 | -1.82 % | 3.07 / 10.76 | 0.55 / 2.05 |

**TILIN.tar through parc**

| data | thr | tor method | size MB | comp wall/CPU s | dec wall/CPU s | plz method | size MB | Δ size | comp wall/CPU s | dec wall/CPU s |
|---|---:|---|---:|---:|---:|---|---:|---:|---:|---:|
| TILIN | 1 | `rep:96m:256:c256+tor:4:8mb:h4m` | 1,078.74 | 20.76 / 20.75 | 12.51 / 12.50 | `rep:96m:256:c256+plz:2` | 1,073.91 | -0.45 % | 13.18 / 13.18 | 3.62 / 3.61 |
| TILIN | 1 | `rep:96m:256:c256+exe+delta+tor:6` | 1,055.48 | 57.15 / 57.11 | 21.39 / 21.14 | `rep:96m:256:c256+exe+delta+plz:4` | 1,046.57 | -0.84 % | 37.62 / 37.62 | 5.26 / 5.25 |
| TILIN | 4 | `rep:96m:256:c256+4x4:tor:3:8mb` | 1,091.77 | 5.66 / 21.73 | 3.08 / 9.64 | `rep:96m:256:c256+4x4:plz:1` | 1,089.33 | -0.22 % | 4.87 / 18.45 | 2.06 / 5.03 |
| TILIN | 4 | `rep:96m:256:c256+exe+4x4:tor:5` | 1,071.31 | 8.73 / 32.72 | 4.34 / 13.39 | `rep:96m:256:c256+exe+4x4:plz:3` | 1,067.24 | -0.38 % | 8.24 / 31.11 | 3.02 / 6.23 |
| TILIN | 4 | `rep:96m+4x4:tor:c3` | 1,072.97 | 9.38 / 35.78 | 3.42 / 10.89 | `rep:96m+4x4:plz:3` | 1,068.44 | -0.42 % | 7.82 / 30.10 | 2.18 / 5.32 |
| TILIN | 1 | `tor:4:8mb:h4m` | 1,384.77 | 22.26 / 21.64 | 14.25 / 14.25 | `plz:2` | 1,310.80 | -5.34 % | 10.66 / 10.36 | 3.95 / 3.95 |
| TILIN | 1 | `tor:6` | 1,257.31 | 55.28 / 55.04 | 20.98 / 20.99 | `plz:4` | 1,223.63 | -2.68 % | 28.40 / 28.39 | 3.97 / 3.97 |
| TILIN | 4 | `4x4:tor:3:8mb` | 1,493.71 | 5.28 / 20.61 | 4.10 / 13.33 | `4x4:plz:1` | 1,456.85 | -2.47 % | 3.99 / 15.49 | 2.05 / 5.70 |
| TILIN | 4 | `4x4:tor:5` | 1,419.31 | 10.60 / 40.46 | 5.54 / 17.73 | `4x4:plz:3` | 1,411.97 | -0.52 % | 7.68 / 29.18 | 2.10 / 5.76 |

**Sets through parc (preset chains)**

| data | thr | tor method | size MB | comp wall/CPU s | dec wall/CPU s | plz method | size MB | Δ size | comp wall/CPU s | dec wall/CPU s |
|---|---:|---|---:|---:|---:|---|---:|---:|---:|---:|
| text | 1 | `rep:96m:256:c256+tor:4:8mb:h4m` | 32.08 | 1.19 / 1.17 | 0.55 / 0.54 | `rep:96m:256:c256+plz:2` | 31.15 | -2.89 % | 1.32 / 1.31 | 0.41 / 0.38 |
| text | 1 | `rep:96m:256:c256+exe+delta+tor:6` | 29.43 | 3.16 / 3.16 | 0.80 / 0.76 | `rep:96m:256:c256+exe+delta+plz:4` | 28.18 | -4.24 % | 4.09 / 4.08 | 0.57 / 0.56 |
| text | 4 | `rep:96m:256:c256+4x4:tor:3:8mb` | 32.21 | 0.58 / 1.53 | 0.23 / 0.74 | `rep:96m:256:c256+4x4:plz:1` | 31.90 | -0.96 % | 0.60 / 1.60 | 0.21 / 0.55 |
| text | 4 | `rep:96m:256:c256+exe+4x4:tor:5` | 30.06 | 0.87 / 2.48 | 0.32 / 0.93 | `rep:96m:256:c256+exe+4x4:plz:3` | 28.67 | -4.63 % | 1.07 / 3.21 | 0.27 / 0.60 |
| text | 4 | `rep:96m+4x4:tor:c3` | 30.28 | 0.78 / 2.26 | 0.21 / 0.60 | `rep:96m+4x4:plz:3` | 28.73 | -5.11 % | 1.04 / 3.05 | 0.20 / 0.49 |
| exe | 1 | `rep:96m:256:c256+tor:4:8mb:h4m` | 80.57 | 1.55 / 1.55 | 1.00 / 0.98 | `rep:96m:256:c256+plz:2` | 80.13 | -0.55 % | 1.03 / 1.02 | 0.32 / 0.31 |
| exe | 1 | `rep:96m:256:c256+exe+delta+tor:6` | 79.06 | 4.14 / 4.14 | 1.50 / 1.50 | `rep:96m:256:c256+exe+delta+plz:4` | 78.23 | -1.04 % | 2.69 / 2.68 | 0.49 / 0.48 |
| exe | 4 | `rep:96m:256:c256+4x4:tor:3:8mb` | 81.46 | 0.52 / 1.70 | 0.29 / 0.89 | `rep:96m:256:c256+4x4:plz:1` | 80.94 | -0.64 % | 0.50 / 1.46 | 0.20 / 0.42 |
| exe | 4 | `rep:96m:256:c256+exe+4x4:tor:5` | 79.48 | 1.03 / 3.11 | 0.46 / 1.26 | `rep:96m:256:c256+exe+4x4:plz:3` | 79.25 | -0.29 % | 0.81 / 2.44 | 0.27 / 0.54 |
| exe | 4 | `rep:96m+4x4:tor:c3` | 79.92 | 1.00 / 2.80 | 0.32 / 0.82 | `rep:96m+4x4:plz:3` | 79.61 | -0.39 % | 0.72 / 2.35 | 0.19 / 0.48 |
| small | 1 | `rep:96m:256:c256+tor:4:8mb:h4m` | 4.69 | 0.53 / 0.52 | 0.14 / 0.13 | `rep:96m:256:c256+plz:2` | 4.66 | -0.60 % | 0.52 / 0.51 | 0.14 / 0.12 |
| small | 1 | `rep:96m:256:c256+exe+delta+tor:6` | 4.30 | 0.75 / 0.75 | 0.19 / 0.18 | `rep:96m:256:c256+exe+delta+plz:4` | 4.26 | -0.87 % | 0.83 / 0.83 | 0.15 / 0.15 |
| small | 4 | `rep:96m:256:c256+4x4:tor:3:8mb` | 4.73 | 0.44 / 0.65 | 0.10 / 0.19 | `rep:96m:256:c256+4x4:plz:1` | 4.70 | -0.63 % | 0.44 / 0.63 | 0.10 / 0.15 |
| small | 4 | `rep:96m:256:c256+exe+4x4:tor:5` | 4.40 | 0.59 / 0.97 | 0.12 / 0.21 | `rep:96m:256:c256+exe+4x4:plz:3` | 4.37 | -0.61 % | 0.58 / 0.96 | 0.11 / 0.19 |
| small | 4 | `rep:96m+4x4:tor:c3` | 4.41 | 0.52 / 0.84 | 0.10 / 0.17 | `rep:96m+4x4:plz:3` | 4.37 | -1.03 % | 0.58 / 0.91 | 0.10 / 0.15 |
| document | 1 | `rep:96m:256:c256+tor:4:8mb:h4m` | 41.79 | 1.21 / 1.17 | 0.67 / 0.67 | `rep:96m:256:c256+plz:2` | 41.14 | -1.57 % | 1.06 / 1.05 | 0.33 / 0.31 |
| document | 1 | `rep:96m:256:c256+exe+delta+tor:6` | 39.95 | 3.01 / 3.00 | 0.99 / 0.99 | `rep:96m:256:c256+exe+delta+plz:4` | 39.11 | -2.11 % | 3.12 / 3.11 | 0.48 / 0.47 |
| document | 4 | `rep:96m:256:c256+4x4:tor:3:8mb` | 42.62 | 0.49 / 1.43 | 0.25 / 0.80 | `rep:96m:256:c256+4x4:plz:1` | 41.83 | -1.86 % | 0.49 / 1.47 | 0.20 / 0.46 |
| document | 4 | `rep:96m:256:c256+exe+4x4:tor:5` | 40.56 | 0.92 / 2.93 | 0.35 / 1.10 | `rep:96m:256:c256+exe+4x4:plz:3` | 39.89 | -1.66 % | 0.88 / 2.76 | 0.24 / 0.51 |
| document | 4 | `rep:96m+4x4:tor:c3` | 40.67 | 0.87 / 2.53 | 0.27 / 0.82 | `rep:96m+4x4:plz:3` | 39.74 | -2.29 % | 0.82 / 2.54 | 0.18 / 0.46 |
| large | 1 | `rep:96m:256:c256+tor:4:8mb:h4m` | 79.57 | 1.84 / 1.83 | 0.99 / 0.99 | `rep:96m:256:c256+plz:2` | 78.50 | -1.34 % | 1.39 / 1.38 | 0.46 / 0.46 |
| large | 1 | `rep:96m:256:c256+exe+delta+tor:6` | 75.66 | 6.26 / 6.25 | 1.58 / 1.58 | `rep:96m:256:c256+exe+delta+plz:4` | 74.14 | -2.01 % | 5.07 / 5.06 | 0.75 / 0.75 |
| large | 4 | `rep:96m:256:c256+4x4:tor:3:8mb` | 80.10 | 0.71 / 2.30 | 0.39 / 1.36 | `rep:96m:256:c256+4x4:plz:1` | 79.74 | -0.45 % | 0.63 / 1.93 | 0.25 / 0.76 |
| large | 4 | `rep:96m:256:c256+exe+4x4:tor:5` | 76.72 | 1.55 / 5.13 | 0.56 / 1.93 | `rep:96m:256:c256+exe+4x4:plz:3` | 76.65 | -0.08 % | 1.15 / 3.51 | 0.33 / 0.83 |
| large | 4 | `rep:96m+4x4:tor:c3` | 76.83 | 1.34 / 4.43 | 0.40 / 1.39 | `rep:96m+4x4:plz:3` | 76.69 | -0.18 % | 1.09 / 3.39 | 0.24 / 0.71 |
| archive | 1 | `rep:96m:256:c256+tor:4:8mb:h4m` | 67.65 | 1.68 / 1.67 | 0.88 / 0.87 | `rep:96m:256:c256+plz:2` | 67.13 | -0.76 % | 1.13 / 1.12 | 0.35 / 0.33 |
| archive | 1 | `rep:96m:256:c256+exe+delta+tor:6` | 65.91 | 4.14 / 4.13 | 1.35 / 1.34 | `rep:96m:256:c256+exe+delta+plz:4` | 65.36 | -0.83 % | 2.96 / 2.96 | 0.51 / 0.51 |
| archive | 4 | `rep:96m:256:c256+4x4:tor:3:8mb` | 68.34 | 0.59 / 1.87 | 0.36 / 0.99 | `rep:96m:256:c256+4x4:plz:1` | 67.68 | -0.97 % | 0.47 / 1.43 | 0.20 / 0.50 |
| archive | 4 | `rep:96m:256:c256+exe+4x4:tor:5` | 66.31 | 1.08 / 3.53 | 0.53 / 1.47 | `rep:96m:256:c256+exe+4x4:plz:3` | 65.93 | -0.58 % | 0.82 / 2.62 | 0.25 / 0.58 |
| archive | 4 | `rep:96m+4x4:tor:c3` | 66.53 | 1.10 / 3.54 | 0.36 / 1.11 | `rep:96m+4x4:plz:3` | 65.84 | -1.03 % | 0.86 / 2.62 | 0.20 / 0.53 |
| image | 1 | `rep:96m:256:c256+tor:4:8mb:h4m` | 58.75 | 1.51 / 1.50 | 0.83 / 0.82 | `rep:96m:256:c256+plz:2` | 59.02 | +0.47 % | 1.14 / 1.13 | 0.39 / 0.39 |
| image | 1 | `rep:96m:256:c256+exe+delta+tor:6` | 56.86 | 4.49 / 4.48 | 1.23 / 1.23 | `rep:96m:256:c256+exe+delta+plz:4` | 56.44 | -0.75 % | 3.80 / 3.80 | 0.57 / 0.56 |
| image | 4 | `rep:96m:256:c256+4x4:tor:3:8mb` | 59.55 | 0.58 / 1.84 | 0.31 / 1.01 | `rep:96m:256:c256+4x4:plz:1` | 59.60 | +0.09 % | 0.50 / 1.41 | 0.22 / 0.55 |
| image | 4 | `rep:96m:256:c256+exe+4x4:tor:5` | 57.42 | 1.12 / 3.61 | 0.40 / 1.36 | `rep:96m:256:c256+exe+4x4:plz:3` | 57.50 | +0.14 % | 0.97 / 3.04 | 0.28 / 0.60 |
| image | 4 | `rep:96m+4x4:tor:c3` | 57.25 | 1.11 / 3.54 | 0.34 / 1.07 | `rep:96m+4x4:plz:3` | 57.06 | -0.33 % | 0.90 / 3.03 | 0.19 / 0.55 |
| audio | 1 | `rep:96m:256:c256+tor:4:8mb:h4m` | 83.83 | 2.02 / 2.01 | 1.17 / 1.16 | `rep:96m:256:c256+plz:2` | 83.96 | +0.15 % | 1.21 / 1.19 | 0.38 / 0.38 |
| audio | 1 | `rep:96m:256:c256+exe+delta+tor:6` | 82.52 | 5.51 / 5.50 | 1.66 / 1.65 | `rep:96m:256:c256+exe+delta+plz:4` | 81.78 | -0.90 % | 3.85 / 3.85 | 0.61 / 0.61 |
| audio | 4 | `rep:96m:256:c256+4x4:tor:3:8mb` | 84.17 | 0.66 / 2.07 | 0.35 / 1.17 | `rep:96m:256:c256+4x4:plz:1` | 84.18 | +0.01 % | 0.52 / 1.53 | 0.20 / 0.54 |
| audio | 4 | `rep:96m:256:c256+exe+4x4:tor:5` | 82.87 | 1.29 / 4.29 | 0.45 / 1.60 | `rep:96m:256:c256+exe+4x4:plz:3` | 83.04 | +0.20 % | 0.98 / 2.78 | 0.27 / 0.62 |
| audio | 4 | `rep:96m+4x4:tor:c3` | 83.04 | 1.13 / 4.01 | 0.34 / 1.22 | `rep:96m+4x4:plz:3` | 83.02 | -0.03 % | 1.01 / 2.80 | 0.20 / 0.55 |
| video | 1 | `rep:96m:256:c256+tor:4:8mb:h4m` | 64.75 | 1.66 / 1.61 | 0.88 / 0.86 | `rep:96m:256:c256+plz:2` | 64.85 | +0.17 % | 1.35 / 1.35 | 0.43 / 0.43 |
| video | 1 | `rep:96m:256:c256+exe+delta+tor:6` | 62.64 | 4.82 / 4.78 | 1.40 / 1.40 | `rep:96m:256:c256+exe+delta+plz:4` | 62.22 | -0.66 % | 4.65 / 4.65 | 0.64 / 0.60 |
| video | 4 | `rep:96m:256:c256+4x4:tor:3:8mb` | 66.76 | 0.56 / 1.84 | 0.33 / 1.14 | `rep:96m:256:c256+4x4:plz:1` | 66.38 | -0.58 % | 0.50 / 1.50 | 0.18 / 0.59 |
| video | 4 | `rep:96m:256:c256+exe+4x4:tor:5` | 63.26 | 1.13 / 3.99 | 0.47 / 1.59 | `rep:96m:256:c256+exe+4x4:plz:3` | 63.04 | -0.34 % | 1.19 / 3.92 | 0.24 / 0.64 |
| video | 4 | `rep:96m+4x4:tor:c3` | 63.61 | 1.09 / 3.76 | 0.30 / 1.08 | `rep:96m+4x4:plz:3` | 63.26 | -0.54 % | 1.13 / 3.81 | 0.18 / 0.59 |
| font | 1 | `rep:96m:256:c256+tor:4:8mb:h4m` | 7.67 | 0.33 / 0.32 | 0.15 / 0.14 | `rep:96m:256:c256+plz:2` | 7.76 | +1.19 % | 0.31 / 0.30 | 0.11 / 0.11 |
| font | 1 | `rep:96m:256:c256+exe+delta+tor:6` | 6.93 | 0.77 / 0.76 | 0.21 / 0.21 | `rep:96m:256:c256+exe+delta+plz:4` | 6.75 | -2.53 % | 0.77 / 0.74 | 0.11 / 0.10 |
| font | 4 | `rep:96m:256:c256+4x4:tor:3:8mb` | 7.75 | 0.19 / 0.45 | 0.07 / 0.20 | `rep:96m:256:c256+4x4:plz:1` | 7.87 | +1.61 % | 0.17 / 0.40 | 0.05 / 0.14 |
| font | 4 | `rep:96m:256:c256+exe+4x4:tor:5` | 7.25 | 0.30 / 0.73 | 0.10 / 0.24 | `rep:96m:256:c256+exe+4x4:plz:3` | 7.30 | +0.58 % | 0.30 / 0.81 | 0.06 / 0.12 |
| font | 4 | `rep:96m+4x4:tor:c3` | 7.29 | 0.27 / 0.72 | 0.10 / 0.21 | `rep:96m+4x4:plz:3` | 7.30 | +0.10 % | 0.31 / 0.79 | 0.06 / 0.12 |

**Whole presets -m1..-m4** (`tor` = today's presets; `plz` = proposed mapping)

| data | thr | level | tor size MB | comp wall/CPU | dec wall/CPU | plz size MB | Δ | comp wall/CPU | dec wall/CPU |
|---|---:|---|---:|---:|---:|---:|---:|---:|---:|
| tilin512 | 1 | -m1 | 284.63 | 6.48 / 6.45 | 3.99 / 3.99 | 282.24 | -0.84 % | 5.03 / 5.03 | 1.62 / 1.62 |
| tilin512 | 1 | -m2 | 270.57 | 18.67 / 18.66 | 5.59 / 5.58 | 265.84 | -1.75 % | 14.85 / 14.60 | 2.19 / 2.19 |
| tilin512 | 4 | -m1 | 289.01 | 1.94 / 7.22 | 1.24 / 4.77 | 285.73 | -1.13 % | 1.76 / 6.46 | 0.66 / 2.15 |
| tilin512 | 4 | -m2 | 274.58 | 4.20 / 15.31 | 1.79 / 6.69 | 270.30 | -1.56 % | 3.62 / 12.77 | 0.94 / 2.54 |
| TILIN | 1 | -m1 | 1,078.74 | 20.14 / 20.14 | 12.33 / 12.33 | 1,073.91 | -0.45 % | 13.22 / 13.22 | 3.66 / 3.63 |
| TILIN | 1 | -m2 | 1,055.48 | 59.66 / 59.47 | 20.33 / 20.29 | 1,046.57 | -0.84 % | 37.81 / 37.79 | 5.32 / 5.32 |
| TILIN | 4 | -m1 | 1,091.77 | 5.54 / 21.16 | 3.10 / 9.73 | 1,089.33 | -0.22 % | 5.30 / 20.17 | 2.09 / 5.08 |
| TILIN | 4 | -m2 | 1,071.31 | 8.96 / 33.44 | 4.33 / 13.14 | 1,067.24 | -0.38 % | 8.21 / 30.19 | 2.90 / 5.89 |
| text | 1 | -m1 | 32.08 | 1.21 / 1.20 | 0.56 / 0.55 | 31.15 | -2.89 % | 1.33 / 1.33 | 0.41 / 0.40 |
| text | 1 | -m2 | 28.84 | 3.94 / 3.94 | 1.58 / 1.53 | 27.78 | -3.67 % | 4.63 / 4.60 | 1.40 / 1.39 |
| text | 1 | -m3 | 27.39 | 7.52 / 7.52 | 2.77 / 2.76 | 27.42 | +0.09 % | 7.56 / 7.53 | 3.32 / 3.23 |
| text | 1 | -m4 | 25.56 | 14.51 / 14.35 | 3.21 / 3.13 | 25.60 | +0.15 % | 14.32 / 14.31 | 2.93 / 2.93 |
| text | 4 | -m1 | 32.21 | 0.58 / 1.51 | 0.24 / 0.75 | 31.90 | -0.96 % | 0.62 / 1.69 | 0.22 / 0.58 |
| text | 4 | -m2 | 29.37 | 1.19 / 3.78 | 0.57 / 1.94 | 28.20 | -3.98 % | 1.29 / 4.38 | 0.50 / 1.61 |
| text | 4 | -m3 | 25.96 | 5.83 / 14.58 | 0.77 / 2.52 | 25.96 | +0.00 % | 5.44 / 14.12 | 0.82 / 2.57 |
| text | 4 | -m4 | 25.57 | 7.90 / 15.95 | 0.97 / 3.23 | 25.57 | -0.00 % | 8.24 / 15.80 | 0.99 / 3.14 |
| exe | 1 | -m1 | 80.57 | 1.62 / 1.57 | 1.05 / 0.98 | 80.13 | -0.55 % | 1.05 / 1.03 | 0.31 / 0.30 |
| exe | 1 | -m2 | 79.00 | 3.02 / 3.02 | 1.25 / 1.25 | 78.26 | -0.94 % | 2.34 / 2.33 | 0.42 / 0.42 |
| exe | 1 | -m3 | 77.59 | 7.04 / 7.04 | 2.10 / 2.07 | 77.40 | -0.26 % | 5.96 / 5.95 | 1.72 / 1.70 |
| exe | 1 | -m4 | 77.12 | 10.38 / 10.37 | 1.95 / 1.95 | 76.93 | -0.26 % | 9.79 / 9.79 | 1.71 / 1.71 |
| exe | 4 | -m1 | 81.46 | 0.52 / 1.70 | 0.26 / 0.83 | 80.94 | -0.64 % | 0.47 / 1.43 | 0.19 / 0.42 |
| exe | 4 | -m2 | 79.54 | 0.91 / 2.56 | 0.29 / 0.91 | 79.38 | -0.19 % | 0.95 / 2.51 | 0.19 / 0.48 |
| exe | 4 | -m3 | 77.82 | 3.56 / 9.16 | 0.99 / 1.83 | 77.82 | +0.00 % | 3.58 / 9.28 | 0.98 / 1.82 |
| exe | 4 | -m4 | 77.40 | 5.72 / 10.10 | 0.87 / 1.80 | 77.41 | +0.02 % | 5.26 / 9.97 | 0.94 / 1.92 |
| small | 1 | -m1 | 4.69 | 0.50 / 0.48 | 0.14 / 0.12 | 4.66 | -0.60 % | 0.49 / 0.48 | 0.12 / 0.11 |
| small | 1 | -m2 | 4.35 | 1.40 / 1.39 | 0.43 / 0.43 | 4.33 | -0.42 % | 1.65 / 1.65 | 0.39 / 0.39 |
| small | 1 | -m3 | 4.06 | 1.99 / 1.95 | 0.77 / 0.76 | 4.06 | -0.01 % | 1.97 / 1.97 | 0.83 / 0.83 |
| small | 1 | -m4 | 3.88 | 2.53 / 2.51 | 0.76 / 0.74 | 3.88 | +0.02 % | 2.53 / 2.51 | 0.75 / 0.73 |
| small | 4 | -m1 | 4.73 | 0.45 / 0.62 | 0.08 / 0.17 | 4.70 | -0.63 % | 0.46 / 0.61 | 0.07 / 0.12 |
| small | 4 | -m2 | 4.41 | 0.74 / 1.84 | 0.21 / 0.59 | 4.41 | -0.03 % | 0.77 / 1.83 | 0.19 / 0.55 |
| small | 4 | -m3 | 4.03 | 1.74 / 2.93 | 0.23 / 0.64 | 4.03 | -0.00 % | 1.69 / 2.88 | 0.23 / 0.63 |
| small | 4 | -m4 | 3.98 | 1.80 / 3.11 | 0.31 / 0.94 | 3.98 | +0.00 % | 1.73 / 3.07 | 0.32 / 0.96 |
| document | 1 | -m1 | 41.79 | 1.22 / 1.19 | 0.60 / 0.59 | 41.14 | -1.57 % | 1.07 / 1.07 | 0.34 / 0.33 |
| document | 1 | -m2 | 39.94 | 2.85 / 2.82 | 1.08 / 1.06 | 39.24 | -1.74 % | 3.07 / 3.06 | 0.72 / 0.71 |
| document | 1 | -m3 | 38.29 | 5.35 / 5.34 | 1.80 / 1.80 | 38.26 | -0.08 % | 5.26 / 5.26 | 1.64 / 1.63 |
| document | 1 | -m4 | 37.26 | 10.63 / 10.63 | 1.87 / 1.86 | 37.25 | -0.03 % | 10.28 / 10.27 | 1.70 / 1.69 |
| document | 4 | -m1 | 42.62 | 0.49 / 1.48 | 0.24 / 0.76 | 41.83 | -1.86 % | 0.50 / 1.38 | 0.20 / 0.46 |
| document | 4 | -m2 | 40.79 | 1.00 / 2.86 | 0.33 / 1.10 | 40.11 | -1.66 % | 1.10 / 3.07 | 0.27 / 0.83 |
| document | 4 | -m3 | 38.01 | 5.49 / 9.80 | 0.69 / 1.64 | 38.00 | -0.03 % | 5.40 / 9.79 | 0.74 / 1.61 |
| document | 4 | -m4 | 37.68 | 5.08 / 10.79 | 0.62 / 1.95 | 37.67 | -0.01 % | 5.01 / 10.79 | 0.62 / 1.86 |
| large | 1 | -m1 | 79.57 | 1.90 / 1.90 | 1.00 / 1.00 | 78.50 | -1.34 % | 1.37 / 1.37 | 0.46 / 0.46 |
| large | 1 | -m2 | 75.66 | 6.35 / 6.34 | 1.73 / 1.73 | 74.14 | -2.01 % | 5.38 / 5.37 | 0.83 / 0.82 |
| large | 1 | -m3 | 72.17 | 15.88 / 15.87 | 3.53 / 3.48 | 72.17 | +0.00 % | 15.89 / 15.88 | 3.44 / 3.43 |
| large | 1 | -m4 | 69.01 | 28.46 / 28.46 | 3.64 / 3.55 | 69.01 | +0.00 % | 28.19 / 28.18 | 3.87 / 3.76 |
| large | 4 | -m1 | 80.10 | 0.67 / 2.25 | 0.40 / 1.36 | 79.74 | -0.45 % | 0.59 / 1.77 | 0.25 / 0.73 |
| large | 4 | -m2 | 76.72 | 1.54 / 4.98 | 0.55 / 1.89 | 76.65 | -0.08 % | 1.20 / 3.71 | 0.35 / 0.84 |
| large | 4 | -m3 | 69.69 | 6.86 / 24.85 | 1.34 / 4.18 | 69.69 | +0.00 % | 6.96 / 25.16 | 1.29 / 4.14 |
| large | 4 | -m4 | 68.83 | 8.85 / 27.17 | 1.36 / 3.95 | 68.83 | +0.00 % | 9.76 / 27.74 | 1.38 / 3.96 |
| archive | 1 | -m1 | 67.65 | 1.68 / 1.66 | 0.87 / 0.83 | 67.13 | -0.76 % | 1.08 / 1.08 | 0.37 / 0.36 |
| archive | 1 | -m2 | 65.87 | 3.78 / 3.78 | 1.24 / 1.23 | 65.38 | -0.74 % | 3.16 / 3.15 | 0.59 / 0.59 |
| archive | 1 | -m3 | 64.00 | 8.02 / 8.01 | 2.51 / 2.49 | 63.91 | -0.14 % | 7.70 / 7.70 | 2.06 / 2.05 |
| archive | 1 | -m4 | 63.08 | 13.63 / 13.62 | 2.25 / 2.24 | 63.02 | -0.09 % | 12.43 / 12.42 | 2.03 / 2.03 |
| archive | 4 | -m1 | 68.34 | 0.57 / 1.78 | 0.37 / 1.01 | 67.68 | -0.97 % | 0.49 / 1.45 | 0.22 / 0.51 |
| archive | 4 | -m2 | 66.35 | 1.19 / 3.77 | 0.47 / 1.28 | 66.00 | -0.52 % | 1.03 / 3.37 | 0.24 / 0.76 |
| archive | 4 | -m3 | 63.40 | 4.81 / 11.67 | 1.07 / 2.35 | 63.40 | -0.00 % | 4.38 / 11.17 | 1.03 / 2.29 |
| archive | 4 | -m4 | 63.21 | 6.39 / 12.09 | 1.26 / 2.36 | 63.21 | -0.00 % | 6.55 / 12.06 | 1.10 / 2.34 |
| image | 1 | -m1 | 58.75 | 1.48 / 1.48 | 0.86 / 0.81 | 59.02 | +0.47 % | 1.16 / 1.15 | 0.38 / 0.36 |
| image | 1 | -m2 | 56.47 | 4.26 / 4.26 | 1.14 / 1.12 | 56.01 | -0.82 % | 4.41 / 4.40 | 0.72 / 0.72 |
| image | 1 | -m3 | 52.73 | 9.88 / 9.87 | 3.18 / 3.18 | 52.66 | -0.13 % | 9.53 / 9.53 | 2.97 / 2.97 |
| image | 1 | -m4 | 51.16 | 17.79 / 17.78 | 4.24 / 4.24 | 51.08 | -0.15 % | 17.17 / 17.15 | 4.17 / 4.18 |
| image | 4 | -m1 | 59.55 | 0.55 / 1.69 | 0.32 / 1.01 | 59.60 | +0.09 % | 0.50 / 1.47 | 0.18 / 0.52 |
| image | 4 | -m2 | 55.34 | 1.41 / 5.28 | 0.67 / 2.64 | 55.44 | +0.19 % | 1.36 / 5.14 | 0.56 / 2.16 |
| image | 4 | -m3 | 51.33 | 7.82 / 17.72 | 1.23 / 4.78 | 51.33 | +0.00 % | 7.67 / 17.38 | 1.20 / 4.77 |
| image | 4 | -m4 | 51.25 | 11.57 / 18.12 | 1.21 / 4.79 | 51.25 | +0.00 % | 11.83 / 18.30 | 1.21 / 4.72 |
| audio | 1 | -m1 | 83.83 | 1.85 / 1.85 | 1.10 / 1.07 | 83.96 | +0.15 % | 1.10 / 1.10 | 0.39 / 0.38 |
| audio | 1 | -m2 | 78.61 | 3.65 / 3.65 | 2.03 / 1.97 | 78.31 | -0.38 % | 3.02 / 3.01 | 1.24 / 1.24 |
| audio | 1 | -m3 | 77.12 | 6.27 / 6.27 | 3.94 / 3.94 | 76.91 | -0.27 % | 6.11 / 6.10 | 3.40 / 3.40 |
| audio | 1 | -m4 | 76.38 | 9.59 / 9.59 | 3.77 / 3.68 | 76.11 | -0.35 % | 8.48 / 8.48 | 3.31 / 3.31 |
| audio | 4 | -m1 | 84.17 | 0.67 / 2.13 | 0.37 / 1.15 | 84.18 | +0.01 % | 0.48 / 1.43 | 0.21 / 0.54 |
| audio | 4 | -m2 | 78.75 | 1.07 / 3.86 | 0.49 / 1.93 | 78.79 | +0.05 % | 0.88 / 3.22 | 0.38 / 1.48 |
| audio | 4 | -m3 | 76.36 | 5.61 / 8.74 | 0.98 / 3.83 | 76.35 | -0.01 % | 5.74 / 8.71 | 0.94 / 3.73 |
| audio | 4 | -m4 | 76.35 | 6.02 / 9.81 | 0.98 / 3.79 | 76.32 | -0.05 % | 5.62 / 9.43 | 0.98 / 3.77 |
| video | 1 | -m1 | 64.75 | 1.65 / 1.61 | 0.94 / 0.90 | 64.85 | +0.17 % | 1.39 / 1.37 | 0.42 / 0.41 |
| video | 1 | -m2 | 62.67 | 4.65 / 4.65 | 1.33 / 1.32 | 62.27 | -0.62 % | 4.83 / 4.71 | 0.67 / 0.66 |
| video | 1 | -m3 | 59.47 | 11.51 / 11.48 | 2.60 / 2.58 | 59.45 | -0.03 % | 12.37 / 12.08 | 2.53 / 2.53 |
| video | 1 | -m4 | 57.47 | 20.34 / 20.34 | 2.67 / 2.67 | 57.46 | -0.02 % | 20.41 / 20.40 | 2.52 / 2.51 |
| video | 4 | -m1 | 66.76 | 0.57 / 1.87 | 0.31 / 1.13 | 66.38 | -0.58 % | 0.49 / 1.51 | 0.19 / 0.60 |
| video | 4 | -m2 | 63.35 | 1.23 / 4.13 | 0.47 / 1.60 | 63.17 | -0.28 % | 1.21 / 4.10 | 0.24 / 0.71 |
| video | 4 | -m3 | 57.81 | 6.55 / 17.77 | 1.36 / 2.83 | 57.80 | -0.03 % | 6.50 / 17.51 | 1.16 / 2.83 |
| video | 4 | -m4 | 57.49 | 6.90 / 18.70 | 1.61 / 2.92 | 57.49 | +0.00 % | 6.99 / 18.90 | 1.57 / 2.76 |
| font | 1 | -m1 | 7.67 | 0.33 / 0.33 | 0.14 / 0.12 | 7.76 | +1.19 % | 0.30 / 0.28 | 0.09 / 0.08 |
| font | 1 | -m2 | 6.91 | 0.79 / 0.78 | 0.26 / 0.26 | 6.75 | -2.32 % | 0.92 / 0.89 | 0.18 / 0.18 |
| font | 1 | -m3 | 6.44 | 1.38 / 1.37 | 0.47 / 0.47 | 6.44 | -0.02 % | 1.40 / 1.35 | 0.42 / 0.41 |
| font | 1 | -m4 | 6.17 | 3.26 / 3.24 | 0.44 / 0.41 | 6.17 | -0.02 % | 2.85 / 2.84 | 0.45 / 0.45 |
| font | 4 | -m1 | 7.75 | 0.19 / 0.45 | 0.07 / 0.21 | 7.87 | +1.61 % | 0.17 / 0.39 | 0.05 / 0.14 |
| font | 4 | -m2 | 7.26 | 0.35 / 0.96 | 0.10 / 0.35 | 7.24 | -0.26 % | 0.40 / 1.10 | 0.08 / 0.24 |
| font | 4 | -m3 | 6.23 | 2.62 / 2.95 | 0.33 / 0.44 | 6.22 | -0.16 % | 2.50 / 2.81 | 0.37 / 0.48 |
| font | 4 | -m4 | 6.16 | 2.72 / 3.07 | 0.35 / 0.53 | 6.16 | +0.01 % | 2.77 / 3.11 | 0.31 / 0.48 |

**FreeArc 0.67 (Wine, private prefix), reference**

| data | level | threads | size MB | comp wall/CPU s | dec wall/CPU s |
|---|---|---|---:|---:|---:|
| tilin512 | `arc -m1` | mt1 | 285.44 | 14.28 / 14.77 | 5.86 / 5.84 |
| tilin512 | `arc -m1` | mt4 | 289.39 | 7.42 / 14.28 | 1.84 / 7.15 |
| tilin512 | `arc -m2` | mt1 | 271.55 | 45.52 / 46.38 | 8.56 / 8.49 |
| tilin512 | `arc -m2` | mt4 | 274.72 | 11.02 / 32.53 | 2.71 / 9.91 |
| tilin512 | `arc -m3` | mt1 | 258.90 | 91.13 / 91.63 | 21.92 / 21.89 |
| tilin512 | `arc -m3` | mt4 | 259.22 | 34.50 / 91.06 | 8.60 / 22.42 |
| tilin512 | `arc -m4` | mt1 | 253.47 | 131.54 / 131.88 | 21.65 / 21.60 |
| tilin512 | `arc -m4` | mt4 | 253.60 | 29.17 / 148.22 | 9.23 / 23.08 |
| TILIN | `arc -m1` | mt1 | 1,081.10 | 36.73 / 41.61 | 19.08 / 19.06 |
| TILIN | `arc -m1` | mt4 | 1,103.12 | 9.34 / 28.03 | 4.47 / 11.55 |
| TILIN | `arc -m2` | mt1 | 1,058.24 | 118.14 / 122.19 | 27.73 / 27.72 |
| TILIN | `arc -m2` | mt4 | 1,083.68 | 19.50 / 54.13 | 6.08 / 15.88 |
| TILIN | `arc -m3` | mt1 | 1,028.40 | 327.86 / 328.15 | 84.25 / 84.18 |
| TILIN | `arc -m3` | mt4 | 1,058.92 | 64.70 / 185.43 | 16.48 / 47.29 |
| TILIN | `arc -m4` | mt1 | 1,023.01 | 417.97 / 422.87 | 82.88 / 82.90 |
| TILIN | `arc -m4` | mt4 | 1,050.24 | 63.76 / 291.14 | 16.80 / 48.04 |

**Summary.** Against every `tor` use of the presets, on TILIN, tilin_512m and the
text/exe/small/document/large/archive/video sets, `plz` is smaller (−0.1 % to −5 %), uses less
compression CPU and decompresses in about half the time (one third to one fifth of the CPU
inside `4x4`). Where parity is **not** reached:

- **Size**, chains with `rep` in front: `font` (+1.2 % `-m1` 1 thread, +1.6 % `-m1` 4 threads,
  +0.6 % `-m2` 4 threads), `image` (+0.5 % `-m1` 1 thread, +0.1/+0.2 % 4 threads), `audio`
  (+0.15 % `-m1` 1 thread, +0.0–0.2 % 4 threads), `video` (+0.17 % `-m1` 1 thread). These are
  binary formats with short (3–4 byte) repeats where the 5/6-byte hashes of levels 1–3 miss
  matches (4-byte hashing fixes font but costs 20–35 % time on TILIN). In the presets `.wav`
  and `.bmp` go to `tta`/`mm` anyway.
- **Compression time**: level 1 is 10–33 % slower than `tor:3` on text (`set_text` codec
  alone 0.88 s vs 0.66 s; `-m1` on the text set 1.33 vs 1.20 s CPU), level 3 is ~50 % slower
  than `tor:5` on pure text (2.38 vs 1.60 s; the presets send text to grzip at that level), and
  `-m2` with one thread is 5–20 % slower than `tor:6` on the small/text/document/image/video
  sets (e.g. small 1.65 vs 1.39 s) while 25–40 % faster on TILIN and exe. Everything else is
  faster.

**Proposed preset mapping** (not applied; the `plz-presets` columns above use it):
`1binary = plz:2`, `2binary = plz:4`, `ex1binary = xplz:1` (`4x4:plz:1`, 8 MB blocks),
`ex2binary = xplz:3` (16 MB blocks), `4$compressed = 4rep + eplz:3`, `4x$compressed = eplz:3:8m`,
`bmpfastest = mm:d1 + plz:2`, `3xt = dict:64m:80% + plz:5:96m`, with `xplz = 4x4:plz` and
`eplz = (|x)plz`.


## Own filters replacing FreeArc's `delta` and `lzp` (2026-11-21/22)

Same method as `plz`: each filter is rewritten from the published idea of the algorithm, using
PArc's current code only for the interface (parameters, place in the chain, presets, memory
estimate, tests), then benchmarked against the old one until it is at least as good in size and
speed in every preset that uses it. `dict` stays FreeArc's for now: the own one (separate branch) is still behind it on
natural-language text. Work area and logs:
`/mnt/IA_LAB/agentes/PArc/filters/` (corpus copies in `data/`, scripts in `scripts/`, CSVs in
`logs/`; `base/parc_old` and `base/bench_old` are 40ffce5).

**`delta`** (done: `src/parc_delta.pas`, stream in `formato/FORMATO-PARC.md` §6.4; the old
`parc_deltaenc.pas` and the decoder in `parc_filters.pas` are gone). Per 8 MB block, in 512-byte
windows: a one-pass repeat-distance histogram (x86-64 assembler, Pascal fallback with the same
result) finds windows whose bytes repeat at a fixed distance (or change slowly byte to byte); the
stride is confirmed by the window's difference cost against unrelated control strides; the run
grows record by record while a moving average of the record cost stays below the midpoint of the
two levels, and runs of the same stride are joined across short gaps. For each run a field layout
is chosen on a sample (1/2/4-byte fields, both byte orders, every alignment, per-field on/off) by
order-0 column entropy in integer fixed point, counting raw bytes equal to the one a record back
as cheap repeats (that is what made it stop hurting LZ back ends on bitmaps with repeated
patterns). Output is aligned like the input (header padded to 8 bytes: plz and lzma use the
position modulo 2/4/8, and a 5-byte shift cost plz up to 6 % on some files). Decoding keeps the
running sums in registers for up to four differenced fields.

**`lzp`** (done: `src/parc_lzp.pas` rewritten, stream in `formato/FORMATO-PARC.md` §6.5). Bloom's
LZP on a 4-byte context with **two candidates per bucket** (the most recent and the one before;
the longer match beyond its minimum wins, one bit of the length says which). That was the step
that made it beat the old filter on documents in front of grzip (one candidate: +0.05 %; two:
−0.14 %); contexts of 5–6 bytes lost up to 0.7 % there. The escape is the block's least frequent
byte; lengths go to a separate stream after the literals. `d<barrier>`/`s<smallest>`: a repeat
that starts more than `d` back may be as short as `s` (close repeats are left to PPMd, which
predicts them well: the other way round cost 1 % with `ppmd:13`). Speed: the encoder computes
and prefetches table slots 8 positions ahead and rejects a candidate on its first 8 bytes; the
decoder writes literals 8 at a time with their 8 table slots computed together.


**`delta` in the presets** (binary pipelines; old = 40ffce5, new = own delta, both with REP; best of 2
runs, T1 on 2 and T4 on 4 of cores 0–15; `/mnt/IA_LAB/agentes/PArc/filters/logs/final_all.csv`). `-m2`
at T4 does not use delta. After the OREP merge the same comparison (main 78de427 vs the branch)
gave −0.02…−0.78 % in every binary cell (`logs/final_merged.csv`).

| set | preset | T | old size | new size | Δ | comp wall old/new | dec wall old/new |
|---|---|---|---:|---:|---:|---:|---:|
| TILIN | -m3 | 1 | 1,022,570,069 | 1,022,421,520 | -0.01 % | 237.49 / 233.07 | 44.74 / 46.80 |
| TILIN | -m5 | 1 | 1,006,574,156 | 1,006,338,179 | -0.02 % | 362.95 / 348.61 | 47.78 / 42.01 |
| TILIN | -m3 | 4 | 1,044,078,773 | 1,043,621,470 | -0.04 % | 42.48 / 43.99 | 9.65 / 9.59 |
| TILIN | -m5 | 4 | 1,037,925,682 | 1,037,439,496 | -0.05 % | 69.87 / 65.03 | 9.37 / 9.61 |
| exe | -m2 | 1 | 52,308,428 | 52,119,058 | -0.36 % | 3.06 / 2.85 | 0.46 / 0.47 |
| exe | -m3 | 1 | 51,123,480 | 51,092,421 | -0.06 % | 8.15 / 7.39 | 1.88 / 1.80 |
| exe | -m5 | 1 | 50,185,871 | 50,160,462 | -0.05 % | 19.23 / 20.17 | 2.54 / 2.54 |
| exe | -m9 | 1 | 50,096,051 | 50,052,547 | -0.09 % | 21.86 / 21.71 | 2.48 / 2.36 |
| exe | -m2 | 4 | 53,624,421 | 53,624,421 | +0.00 % | 0.85 / 0.83 | 0.22 / 0.20 |
| exe | -m3 | 4 | 51,558,814 | 51,512,785 | -0.09 % | 4.26 / 4.06 | 1.03 / 0.98 |
| exe | -m5 | 4 | 51,090,694 | 51,053,921 | -0.07 % | 11.52 / 11.43 | 1.51 / 1.48 |
| exe | -m9 | 4 | 50,096,051 | 50,052,547 | -0.09 % | 13.67 / 13.73 | 2.39 / 2.37 |
| table | -m2 | 1 | 152,512,559 | 150,370,428 | -1.40 % | 13.22 / 12.68 | Command / 3.49 |
| table | -m3 | 1 | 127,876,558 | 127,480,406 | -0.31 % | 41.44 / 40.28 | 19.76 / 19.83 |
| table | -m5 | 1 | 122,043,571 | 121,814,956 | -0.19 % | 70.00 / 68.45 | 33.48 / 33.68 |
| table | -m9 | 1 | 122,289,320 | 121,995,336 | -0.24 % | 75.24 / 82.20 | 33.71 / 32.75 |
| table | -m2 | 4 | 143,003,447 | 143,003,447 | +0.00 % | 6.38 / 6.33 | 4.22 / 4.08 |
| table | -m3 | 4 | 131,146,349 | 130,173,754 | -0.74 % | 16.28 / 15.62 | 8.54 / 8.45 |
| table | -m5 | 4 | 132,471,118 | 131,325,733 | -0.86 % | 18.85 / 19.29 | 9.19 / 8.34 |
| table | -m9 | 4 | 122,289,320 | 121,995,336 | -0.24 % | 28.50 / 29.69 | 9.25 / 9.25 |
| document | -m2 | 1 | 35,518,465 | 35,465,212 | -0.15 % | 2.75 / 2.88 | 1.00 / 1.01 |
| document | -m3 | 1 | 35,030,204 | 35,015,420 | -0.04 % | 5.14 / 5.28 | 2.39 / 2.35 |
| document | -m5 | 1 | 33,611,454 | 33,601,378 | -0.03 % | 14.55 / 15.45 | 3.23 / 3.78 |
| document | -m9 | 1 | 33,443,280 | 33,424,992 | -0.05 % | 19.98 / 19.42 | 3.49 / 3.48 |
| document | -m2 | 4 | 36,084,754 | 36,084,754 | +0.00 % | 0.99 / 1.01 | 0.51 / 0.53 |
| document | -m3 | 4 | 35,052,506 | 35,032,773 | -0.06 % | 3.03 / 3.07 | 0.55 / 0.55 |
| document | -m5 | 4 | 33,620,367 | 33,614,224 | -0.02 % | 6.33 / 6.28 | 1.81 / 2.08 |
| document | -m9 | 4 | 33,443,280 | 33,424,992 | -0.05 % | 11.28 / 10.93 | 2.30 / 2.16 |
| TILIN | -m3 | 1 | 1,022,444,338 | 1,022,287,502 | -0.02 % | 258.01 / 236.77 | 46.88 / 46.84 |
| TILIN | -m5 | 1 | 1,006,474,857 | 1,006,182,353 | -0.03 % | 397.17 / 368.87 | 48.42 / 48.30 |
| TILIN | -m3 | 4 | 1,044,040,024 | 1,043,543,307 | -0.05 % | 55.26 / 41.14 | 9.32 / 8.28 |
| TILIN | -m5 | 4 | 1,038,051,990 | 1,037,628,647 | -0.04 % | 78.08 / 62.02 | 8.34 / 8.35 |
| exe | -m3 | 1 | 51,107,676 | 51,070,356 | -0.07 % | 8.06 / 8.15 | 1.89 / 1.89 |
| exe | -m9 | 1 | 50,085,686 | 50,028,045 | -0.12 % | 20.15 / 20.29 | 2.41 / 2.41 |
| exe | -m3 | 4 | 51,538,484 | 51,489,178 | -0.10 % | 3.87 / 3.84 | 1.11 / 1.17 |
| exe | -m9 | 4 | 50,085,686 | 50,028,045 | -0.12 % | 14.21 / 13.94 | 2.46 / 2.47 |
| table | -m3 | 1 | 127,796,882 | 127,315,615 | -0.38 % | 44.59 / 41.31 | 21.30 / 21.59 |
| table | -m9 | 1 | 122,252,199 | 121,885,049 | -0.30 % | 80.91 / 81.63 | 39.11 / 34.86 |
| table | -m3 | 4 | 131,124,694 | 130,096,945 | -0.78 % | 16.09 / 16.13 | 9.79 / 9.33 |
| table | -m9 | 4 | 122,252,199 | 121,885,049 | -0.30 % | 29.02 / 29.76 | 9.26 / 9.50 |
| document | -m3 | 1 | 35,026,170 | 35,012,675 | -0.04 % | 5.32 / 5.57 | 2.49 / 2.41 |
| document | -m9 | 1 | 33,438,412 | 33,419,913 | -0.06 % | 19.84 / 28.30 | 3.52 / 3.78 |
| document | -m3 | 4 | 35,065,468 | 35,048,515 | -0.05 % | 3.13 / 3.13 | 0.60 / 0.62 |
| document | -m9 | 4 | 33,438,412 | 33,419,913 | -0.06 % | 11.00 / 11.01 | 2.32 / 2.35 |
| table | `delta` | 276,596,408 | 275,804,424 | -0.29 % | 5.601 / 4.741 | 0.438 / 0.501 |
| exe | `delta` | 90,177,852 | 90,096,736 | -0.09 % | 0.823 / 0.739 | 0.116 / 0.115 |
| document | `delta` | 70,580,428 | 70,518,152 | -0.09 % | 0.603 / 0.634 | 0.088 / 0.088 |
| table | `delta+lzma:96m:normal:32:bt4:mc8:lc4:pb1` | 129,076,876 | 126,805,049 | -1.76 % | 109.930 / 110.539 | 7.814 / 7.406 |
| exe | `delta+lzma:96m:normal:32:bt4:mc8:lc4:pb1` | 50,310,989 | 50,293,975 | -0.03 % | 21.177 / 21.390 | 2.314 / 2.333 |
| document | `delta+lzma:96m:normal:32:bt4:mc8:lc4:pb1` | 33,690,036 | 33,667,331 | -0.07 % | 17.822 / 17.172 | 1.628 / 1.664 |
| table | `delta+plz:4` | 160,749,548 | 149,530,401 | -6.98 % | 15.206 / 14.189 | 1.422 / 1.529 |
| exe | `delta+plz:4` | 54,222,235 | 54,052,898 | -0.31 % | 3.130 / 2.934 | 0.358 / 0.374 |
| document | `lzp:64m:32:h20:92%` | 50,929,712 | 50,627,665 | -0.59 % | 1.366 / 1.183 | 0.449 / 0.426 |
| document | `lzp:80m:105:d1m:s32:h22:92%` | 55,881,983 | 55,941,537 | +0.11 % | 2.600 / 2.071 | 1.226 / 0.794 |

**`lzp`**: with the presets' dict in front, the text chains are smaller than with the old lzp in
every case measured (3t grzip −0.14…−0.25 %, 4t ppmd:8 −0.07 %, 5t ppmd:13 −0.02 %, #t −0.03 %); `lzp`
alone encodes 5–25 % faster and decodes faster with h22/h23, 5–20 % slower with h20 on text
(0.47 vs 0.40 s for 93 MB), which is lost in the chains' seconds of PPMd/BWT.

Found on the way: `parc a -m2 -mt1` corrupted some images (mm + plz short reads), fixed in dc7aca9.

## Own x86/x86-64 filter replacing DisPack (2026-11-23)

`dispack` / `dispack070` / `exe2` are now PArc's own filter (`src/parc_dispack.pas` +
`src/parc_dispack_walk.inc`, MIT; stream in `formato/FORMATO-PARC.md` §6.6). Written from the
Intel/AMD opcode maps and the PE/ELF specifications, without reading DisPack's code (clean-room;
`tests/dispack_ref.cpp`, the C oracle, is gone). Old `dispack070` blocks no longer decode.

Design: code regions come from PE (i386/AMD64, not .NET) and ELF (i386/x86-64) headers found in
the data (sections/segments with their bitness and virtual address), or from a near-call density
test in 4 KB windows outside known executables. One walker, compiled twice (encoder/decoder),
parses every instruction (prefixes, REX, 0F/0F38/0F3A, VEX/EVEX, ModRM/SIB, 16-bit addressing)
and splits it into 8 streams: OP keeps the opcode **with** ModRM, SIB, disp8, imm8 and rel8;
D32, ADDR (absolute [disp32], moffs, RIP-relative converted to absolute), I16, I32, CALL and JMP
(rel32 → absolute) hold the 32-bit fields, big-endian; RAW the non-code bytes. Measured and
rejected (worse with lzma and plz): one stream per field (+2-7 %), MTF table of
call targets (+0.3..1.2 %), jump-table detection (+0.4..10 %), little-endian addresses,
routing push/mov imm32 to ADDR, big-endian disp32. The stage is streaming (8 MB blocks with a
64 KB look-ahead for headers that cross a block end) instead of buffering the whole input.

Measured (work area `/mnt/IA_LAB/agentes/PArc/xfilter/`: `data/` corpus copies, `scripts/`,
`final.txt`): five sets — pe32 (34 MB: 15 MSVC/Delphi/VB/mingw PE32 from the corpus), pe64 (56 MB:
corpus PE32+, wine x86_64 DLLs, zpaq x64), elf32 (18 MB: i386 libs), elf64 (41 MB: gcc, Go, Rust,
FPC binaries), mixed (40 MB: an installer with compressed payload, codebook data, a resource-heavy
DLL). `dispack+<back end>` with main (old) and this branch (new), `-mt1`/`-mt4` pinned
(`taskset`), best of 3 runs interleaved, compression and `t` times, max RSS:

| set | back end | T | size old → new | Δ | comp s old / new | dec s old / new | comp MB old / new | dec MB old / new |
|---|---|---|---|---|---|---|---|---|
| pe32 | filter only | T1 | 33,652,862 → 34,245,126 | +1.76% | 0.55 / 0.25 | 0.29 / 0.14 | 167 / 27 | 72 / 20 |
| pe32 | filter only | T4 | 33,652,862 → 34,245,126 | +1.76% | 0.56 / 0.27 | 0.30 / 0.16 | 167 / 27 | 72 / 20 |
| pe32 | plz:2 | T1 | 12,722,607 → 12,354,831 | -2.89% | 0.90 / 0.61 | 0.41 / 0.28 | 180 / 80 | 84 / 31 |
| pe32 | plz:2 | T4 | 12,722,607 → 12,354,831 | -2.89% | 0.90 / 0.58 | 0.41 / 0.27 | 180 / 78 | 82 / 30 |
| pe32 | plz:4 | T1 | 10,931,943 → 10,710,372 | -2.03% | 1.46 / 1.20 | 0.41 / 0.28 | 222 / 135 | 136 / 86 |
| pe32 | plz:4 | T4 | 10,931,943 → 10,710,372 | -2.03% | 1.45 / 1.21 | 0.43 / 0.29 | 223 / 136 | 134 / 86 |
| pe32 | lzma L5 | T1 | 9,411,541 → 9,159,066 | -2.68% | 7.98 / 8.53 | 0.76 / 0.70 | 458 / 384 | 105 / 53 |
| pe32 | lzma L5 | T4 | 9,411,541 → 9,159,066 | -2.68% | 6.41 / 6.36 | 0.86 / 0.75 | 490 / 440 | 106 / 53 |
| pe32 | lzma max | T1 | 9,286,378 → 9,032,873 | -2.73% | 11.99 / 10.64 | 0.89 / 0.65 | 458 / 385 | 105 / 53 |
| pe32 | lzma max | T4 | 9,286,378 → 9,032,873 | -2.73% | 7.75 / 8.04 | 0.88 / 0.73 | 491 / 442 | 105 / 53 |
| pe64 | filter only | T1 | 55,980,419 → 56,206,144 | +0.40% | 0.52 / 0.27 | 0.23 / 0.14 | 189 / 40 | 71 / 20 |
| pe64 | filter only | T4 | 55,980,419 → 56,206,144 | +0.40% | 0.52 / 0.28 | 0.22 / 0.13 | 189 / 41 | 71 / 20 |
| pe64 | plz:2 | T1 | 17,486,893 → 17,136,577 | -2.00% | 1.20 / 0.83 | 0.45 / 0.32 | 203 / 86 | 82 / 30 |
| pe64 | plz:2 | T4 | 17,486,893 → 17,136,577 | -2.00% | 1.11 / 0.83 | 0.42 / 0.35 | 203 / 88 | 81 / 30 |
| pe64 | plz:4 | T1 | 14,949,183 → 14,571,754 | -2.52% | 2.49 / 2.29 | 0.45 / 0.36 | 244 / 160 | 135 / 86 |
| pe64 | plz:4 | T4 | 14,949,183 → 14,571,754 | -2.52% | 2.45 / 2.17 | 0.45 / 0.36 | 244 / 159 | 134 / 86 |
| pe64 | lzma L5 | T1 | 12,584,020 → 12,198,607 | -3.06% | 17.52 / 18.98 | 1.05 / 0.94 | 672 / 583 | 126 / 75 |
| pe64 | lzma L5 | T4 | 12,584,020 → 12,198,607 | -3.06% | 12.66 / 11.51 | 1.17 / 0.90 | 700 / 629 | 126 / 75 |
| pe64 | lzma max | T1 | 12,285,702 → 11,895,607 | -3.18% | 24.54 / 27.91 | 1.00 / 0.92 | 671 / 584 | 126 / 75 |
| pe64 | lzma max | T4 | 12,285,702 → 11,895,607 | -3.18% | 15.96 / 15.35 | 1.03 / 0.88 | 692 / 628 | 126 / 75 |
| elf32 | filter only | T1 | 17,466,219 → 17,786,778 | +1.84% | 0.29 / 0.15 | 0.14 / 0.08 | 88 / 30 | 41 / 20 |
| elf32 | filter only | T4 | 17,466,219 → 17,786,778 | +1.84% | 0.29 / 0.15 | 0.14 / 0.08 | 88 / 29 | 40 / 20 |
| elf32 | plz:2 | T1 | 6,287,426 → 6,209,548 | -1.24% | 0.55 / 0.37 | 0.23 / 0.16 | 113 / 86 | 51 / 30 |
| elf32 | plz:2 | T4 | 6,287,426 → 6,209,548 | -1.24% | 0.52 / 0.47 | 0.24 / 0.17 | 112 / 86 | 51 / 30 |
| elf32 | plz:4 | T1 | 5,648,620 → 5,536,572 | -1.98% | 1.36 / 1.03 | 0.33 / 0.22 | 119 / 93 | 70 / 54 |
| elf32 | plz:4 | T4 | 5,648,620 → 5,536,572 | -1.98% | 0.92 / 0.76 | 0.24 / 0.17 | 118 / 94 | 71 / 54 |
| elf32 | lzma L5 | T1 | 4,759,584 → 4,598,083 | -3.39% | 4.66 / 5.48 | 0.41 / 0.38 | 272 / 248 | 58 / 38 |
| elf32 | lzma L5 | T4 | 4,759,584 → 4,598,083 | -3.39% | 3.96 / 3.92 | 0.51 / 0.38 | 288 / 266 | 58 / 38 |
| elf32 | lzma max | T1 | 4,630,720 → 4,464,856 | -3.58% | 7.68 / 7.93 | 0.45 / 0.37 | 270 / 247 | 59 / 38 |
| elf32 | lzma max | T4 | 4,630,720 → 4,464,856 | -3.58% | 5.07 / 4.94 | 0.45 / 0.37 | 287 / 266 | 59 / 38 |
| elf64 | filter only | T1 | 39,959,976 → 40,766,286 | +2.02% | 0.71 / 0.32 | 0.36 / 0.20 | 172 / 35 | 77 / 20 |
| elf64 | filter only | T4 | 39,959,976 → 40,766,286 | +2.02% | 0.71 / 0.32 | 0.36 / 0.20 | 172 / 35 | 76 / 20 |
| elf64 | plz:2 | T1 | 14,871,974 → 14,547,590 | -2.18% | 1.20 / 0.76 | 0.51 / 0.35 | 187 / 85 | 87 / 30 |
| elf64 | plz:2 | T4 | 14,871,974 → 14,547,590 | -2.18% | 1.16 / 0.80 | 0.53 / 0.36 | 187 / 85 | 87 / 30 |
| elf64 | plz:4 | T1 | 13,361,075 → 12,963,686 | -2.97% | 2.28 / 1.90 | 0.55 / 0.40 | 229 / 140 | 136 / 87 |
| elf64 | plz:4 | T4 | 13,361,075 → 12,963,686 | -2.97% | 2.22 / 1.86 | 0.54 / 0.42 | 229 / 142 | 134 / 87 |
| elf64 | lzma L5 | T1 | 11,272,583 → 10,936,562 | -2.98% | 13.60 / 13.44 | 1.09 / 0.88 | 517 / 448 | 117 / 60 |
| elf64 | lzma L5 | T4 | 11,272,583 → 10,936,562 | -2.98% | 8.82 / 8.65 | 1.13 / 0.85 | 548 / 495 | 116 / 60 |
| elf64 | lzma max | T1 | 10,997,471 → 10,636,062 | -3.29% | 19.69 / 18.79 | 1.06 / 0.87 | 517 / 448 | 117 / 60 |
| elf64 | lzma max | T4 | 10,997,471 → 10,636,062 | -3.29% | 11.55 / 11.81 | 0.98 / 0.89 | 545 / 495 | 117 / 60 |
| mixed | filter only | T1 | 40,098,951 → 40,111,415 | +0.03% | 0.28 / 0.16 | 0.11 / 0.05 | 173 / 30 | 71 / 20 |
| mixed | filter only | T4 | 40,098,951 → 40,111,415 | +0.03% | 0.30 / 0.16 | 0.12 / 0.04 | 173 / 30 | 70 / 20 |
| mixed | plz:2 | T1 | 19,155,066 → 19,133,962 | -0.11% | 0.65 / 0.47 | 0.23 / 0.17 | 186 / 78 | 81 / 31 |
| mixed | plz:2 | T4 | 19,155,066 → 19,133,962 | -0.11% | 0.67 / 0.47 | 0.23 / 0.18 | 186 / 82 | 80 / 30 |
| mixed | plz:4 | T1 | 18,732,295 → 18,710,693 | -0.12% | 1.33 / 1.09 | 0.25 / 0.21 | 245 / 135 | 135 / 88 |
| mixed | plz:4 | T4 | 18,732,295 → 18,710,693 | -0.12% | 1.35 / 1.21 | 0.26 / 0.21 | 246 / 134 | 136 / 88 |
| mixed | lzma L5 | T1 | 18,173,859 → 18,158,235 | -0.09% | 8.19 / 7.44 | 1.04 / 0.93 | 518 / 432 | 109 / 59 |
| mixed | lzma L5 | T4 | 18,173,859 → 18,158,235 | -0.09% | 4.94 / 4.98 | 0.99 / 0.97 | 546 / 498 | 108 / 59 |
| mixed | lzma max | T1 | 18,095,812 → 18,077,226 | -0.10% | 11.83 / 10.82 | 1.06 / 0.91 | 518 / 432 | 112 / 59 |
| mixed | lzma max | T4 | 18,095,812 → 18,077,226 | -0.10% | 7.05 / 7.04 | 1.04 / 1.00 | 545 / 500 | 108 / 59 |


- Size: −1.2 … −3.6 % on code with every back end; −0.1 % on the mixed set. Against `bcj2`
  (experimental, not in presets) the new filter wins with every LZMA back end (pe32 L5 9.16 vs
  9.83 MB, elf64 10.94 vs 11.78 MB, …); with plz `bcj2` is smaller because it compresses its own
  streams with LZMA inside, at 10-25× the time (pe32 plz:4: 9.70 MB in 15 s vs 10.71 MB in 1.2 s).
- Lost cell, by design: the filter's output stored alone is 0.0-2.0 % *larger* than DisPack's
  (DisPack turns calls into 1-byte MTF indices; that costs 0.3-1.2 % after every back end, so it
  was rejected). Filter time is 2× faster both ways and memory 4-8× lower (27-40 MB vs 170-190 MB
  compressing, 20 MB vs 70 MB decompressing).
- LZMA compression time is the back end's and is a tie: cells where new looks slower in the table
  (pe32/elf32 L5 T1, pe64 max T1) were re-measured on an idle core, 3-4 alternating runs:
  pe64 max T1 best 26.72 s new vs 27.03 s old; elf32 L5 T1 5.29 vs 5.32 s; pe32 L5 T1 9.29 vs 9.64 s.
  The server had load ~30 during the matrix (±10 % per cell).
- Tests: `tests/dispack.sh` (84 checks), `tests/filters_cross.sh` (dispack identical on linux64,
  linux32, linuxarm64, win64, win32), full suite green.

## Own context mixing `cm` replacing the lpaq1 port (2026-11-23)

`cm` (used by `-mxx`: `xx$text = dict+lzp+cm`, `xx$binary`/`xx$obj = orep+exe+delta+cm`) was a
Pascal port of lpaq1 (GPL). It is now PArc's own model (`src/parc_cm.pas` + `src/cm/pcm_core.c`,
MIT, freestanding C built by `build.sh` like OREP's core), designed from the published
descriptions of bitwise context mixing; no lpaq/paq/FreeArc code was read. Old `cm` blocks no
longer decode (new stream with a version byte, [FORMATO-PARC.md §6.7](formato/FORMATO-PARC.md)).

Model, per bit: bit-history states (bounded (n0, n1, last bit) counters, one byte) for order 0
and 1 (direct tables) and orders 2, 3, 4, 6, word, word bigram, an indirect context (the two
bytes that last followed the previous byte) and sparse contexts (bytes 2–3 back; with
`cm:8`/`cm:9` also bytes 3–4 back) in a hash table of 64-byte buckets of four nibble slots;
adaptive state maps; a match model; six mixers of 16 inputs (16-bit weights; SSE2 on x86,
including the 32-bit builds with `-msse2`, NEON on aarch64, bit-exact portable C otherwise)
selected by the partial byte, match state, order × bit position, byte 2 back, byte 3 back and
byte classes; a second-layer mixer and two interpolated APMs. Blocks of 64 KB: near-random ones
(order-0 entropy > 7.92 bits/byte) are coded raw, text-like ones (≥ 50% printable, < 1/32
zeros) skip the sparse contexts. Streams up to 64 MB carry their size: the decoder decodes them
at once and frees the model before `lzp`/`dict` allocate theirs (like the old port, which always
decoded everything at once), so a chain never holds both. Memory per stream: level 6 ≈ 170 MB
(old: ≈ 200 MB plus 4× the data when compressing); blocks under 1 MB get smaller tables.

Measured on silesia files and corpus sets (`/mnt/IA_LAB/agentes/PArc/cm/data`: silesia
`dickens`, `xml`, `ooffice`, `sao`, `x-ray`, `reymont`, `osdb`, `mr`, the first 8–12 MB of
`samba`, `mozilla`, `webster`, `nci`; `exe.tar` = 16 Windows executables/DLLs of the corpus,
`mix.tar` = 82 files of every category), main (a93a44b, old) against this branch (new), Linux
x86-64, one core per job (cores 40–51 of a shared 64-thread Xeon E5-2697A v4; the machine was
loaded by other jobs, so times vary by ±5%; each figure is the best of two runs of old and new
alternating on the same core). Times are wall clock of `parc a` and `parc t`; memory is peak
RSS. Sizes include the archive.

`-mcm` alone, `PARC_THREADS=1`:

| data | old size | new size | size | comp old → new (s) | dec old → new (s) | mem comp old → new (MB) | mem dec old → new (MB) |
|---|---|---|---|---|---|---|---|
| dickens | 2193807 | 2177921 | -0.72% | 15.51 → 14.02 | 16.13 → 14.62 | 219 → 188 | 211 → 181 |
| exe.tar | 3572147 | 3338387 | -6.54% | 20.80 → 19.02 | 21.86 → 18.47 | 219 → 189 | 214 → 184 |
| mix.tar | 2532113 | 2435826 | -3.80% | 12.91 → 10.89 | 13.55 → 11.34 | 219 → 181 | 209 → 180 |
| moz12 | 5054473 | 5014123 | -0.80% | 22.03 → 14.92 | 23.75 → 15.20 | 223 → 188 | 215 → 183 |
| mr | 2207247 | 2183547 | -1.07% | 14.46 → 12.93 | 15.36 → 12.76 | 219 → 188 | 210 → 182 |
| nci6 | 298551 | 283548 | -5.03% | 7.04 → 6.16 | 7.32 → 6.34 | 204 → 181 | 204 → 178 |
| ooffice | 2257024 | 2099016 | -7.00% | 11.59 → 10.19 | 11.88 → 10.74 | 211 → 181 | 206 → 178 |
| osdb | 2335130 | 2264231 | -3.04% | 17.08 → 16.88 | 19.00 → 16.82 | 219 → 189 | 210 → 181 |
| reymont | 1047348 | 980171 | -6.41% | 9.34 → 8.27 | 9.51 → 8.50 | 214 → 181 | 206 → 178 |
| samba8 | 1993040 | 1973197 | -1.00% | 12.91 → 11.85 | 13.60 → 11.76 | 215 → 181 | 208 → 179 |
| sao | 4434518 | 4392730 | -0.94% | 15.59 → 14.33 | 16.42 → 14.71 | 223 → 180 | 209 → 179 |
| web8 | 1245098 | 1230933 | -1.14% | 11.17 → 10.26 | 11.80 → 10.59 | 215 → 181 | 207 → 180 |
| xml | 340471 | 322936 | -5.15% | 6.83 → 6.29 | 7.14 → 6.55 | 204 → 181 | 203 → 177 |
| x-ray | 3731554 | 3689429 | -1.13% | 14.96 → 13.20 | 15.43 → 13.63 | 219 → 188 | 210 → 180 |
| **total** | 33242521 | 32385995 | -2.58% | 192.22 → 169.21 | 202.75 → 172.03 | | |

`-mxx`, `PARC_THREADS=1`:

| data | old size | new size | size | comp old → new (s) | dec old → new (s) | mem comp old → new (MB) | mem dec old → new (MB) |
|---|---|---|---|---|---|---|---|
| dickens | 2161026 | 2146879 | -0.65% | 12.90 → 10.70 | 12.53 → 11.18 | 303 → 265 | 207 → 178 |
| exe.tar | 3445583 | 3248073 | -5.73% | 19.63 → 18.00 | 21.13 → 19.80 | 230 → 198 | 214 → 184 |
| mix.tar | 2525369 | 2453164 | -2.86% | 12.27 → 9.82 | 12.43 → 9.99 | 228 → 189 | 209 → 180 |
| moz12 | 4983787 | 4952018 | -0.64% | 20.17 → 14.38 | 21.17 → 14.12 | 234 → 198 | 216 → 184 |
| ooffice | 1905377 | 1784763 | -6.33% | 11.04 → 9.50 | 11.11 → 9.86 | 222 → 188 | 207 → 179 |
| osdb | 2338294 | 2268209 | -3.00% | 17.79 → 16.41 | 17.74 → 16.51 | 230 → 198 | 211 → 183 |
| reymont | 992136 | 955124 | -3.73% | 5.74 → 5.36 | 5.78 → 5.21 | 281 → 252 | 202 → 175 |
| samba8 | 1995155 | 1969468 | -1.29% | 12.11 → 10.19 | 12.19 → 11.01 | 224 → 190 | 209 → 180 |
| web8 | 1242542 | 1220390 | -1.78% | 8.40 → 8.13 | 8.54 → 7.27 | 290 → 258 | 204 → 176 |
| xml | 327866 | 314416 | -4.10% | 4.14 → 3.60 | 4.24 → 3.53 | 283 → 257 | 200 → 175 |
| **total** | 21917135 | 21312504 | -2.76% | 124.19 → 106.09 | 126.86 → 108.48 | | |

`PARC_THREADS=4` (`textdir` = dickens + xml + reymont + 8 MB of webster; `exe`, `mix` = the
folders of the tars above), `-mxx` and `-mcm`:

| data | old size | new size | size | comp old → new (s) | dec old → new (s) | mem comp old → new (MB) | mem dec old → new (MB) |
|---|---|---|---|---|---|---|---|
| exe | 3441037 | 3244252 | -5.72% | 20.37 → 19.81 | 21.01 → 20.31 | 231 → 198 | 214 → 184 |
| mix | 2526017 | 2442935 | -3.29% | 9.14 → 8.22 | 9.19 → 8.99 | 439 → 358 | 403 → 322 |
| textdir | 4773051 | 4642601 | -2.73% | 32.00 → 27.94 | 32.50 → 30.13 | 368 → 316 | 220 → 187 |
| **total** | 10740105 | 10329788 | -3.82% | 61.51 → 55.97 | 62.70 → 59.43 | | |

| data | old size | new size | size | comp old → new (s) | dec old → new (s) | mem comp old → new (MB) | mem dec old → new (MB) |
|---|---|---|---|---|---|---|---|
| exe | 3569331 | 3331427 | -6.67% | 20.83 → 18.62 | 21.67 → 19.72 | 224 → 188 | 214 → 183 |
| mix | 2527167 | 2434571 | -3.66% | 17.62 → 14.38 | 16.81 → 14.10 | 214 → 188 | 208 → 179 |
| textdir | 4805925 | 4682119 | -2.58% | 42.53 → 42.39 | 45.88 → 41.65 | 238 → 205 | 232 → 201 |
| **total** | 10902423 | 10448117 | -4.17% | 80.98 → 75.39 | 84.36 → 75.47 | | |

`-mcm`, `PARC_THREADS=1`, the linux32 builds (old: FPC i386 code; new: the SSE2 mixer, same bytes
as linux64):

| data | old size | new size | size | comp old → new (s) | dec old → new (s) | mem comp old → new (MB) | mem dec old → new (MB) |
|---|---|---|---|---|---|---|---|
| dickens | 2193807 | 2177921 | -0.72% | 30.57 → 19.07 | 28.71 → 19.88 | 216 → 188 | 210 → 181 |
| exe.tar | 3572147 | 3338387 | -6.54% | 39.72 → 27.16 | 39.63 → 28.07 | 217 → 188 | 213 → 183 |
| mix.tar | 2532113 | 2435826 | -3.80% | 32.05 → 21.84 | 32.84 → 21.82 | 217 → 179 | 208 → 179 |
| ooffice | 2257024 | 2099016 | -7.00% | 27.75 → 20.35 | 29.25 → 20.59 | 208 → 180 | 206 → 177 |
| web8 | 1245098 | 1230933 | -1.14% | 21.17 → 16.51 | 22.25 → 15.61 | 213 → 179 | 206 → 179 |
| xml | 340471 | 322936 | -5.15% | 11.85 → 8.19 | 12.18 → 8.53 | 204 → 180 | 202 → 176 |
| **total** | 12140660 | 11605019 | -4.41% | 163.11 → 113.12 | 164.86 → 114.50 | | |

The model is compute-bound (about 1,100 instructions per bit; a 1 MB table runs as fast as the
128 MB one), so speed comes from SSE2/NEON mixers, unrolled loops and leaving out contexts
where they do not pay (sparse ones in text blocks). `cm:8`/`cm:9` (second sparse context in
binary blocks) are about 2% smaller on binaries and 8% slower; level 6 is the default.
Tests: `tests/cm.sh` (stage round trips, write sizes, SSE2 == C, 900 damaged streams, PArc
round trips, `PARC_THREADS=1` == 4), `tests/cm_cross.sh` (same bytes on linux64 SSE2 and C,
linux32, linuxarm64 NEON, win64, win32).

## Own `tta` and `mm` replacing FreeArc's (2026-11-23)

Same method as `plz`, `delta` and `lzp`: written from published ideas, PArc's code used only for
the interface (method names and parameters, presets, file grouping, tests), then measured against
`main` until it is at least as good. Nothing from FreeArc's `Compression/MM` (or TTA, or Monkey's
Audio code) is left: `src/parc_mmenc.pas`, `src/parc_ttaenc.pas` and `tests/mm_tta` are gone and
`src/parc_tta.pas`, `src/parc_mm.pas`, `src/parc_mmdet.pas` are new. The hot loops are freestanding C
in `src/tta/mmtta_core.c` (SSE2 intrinsics on x86-64, plain C elsewhere with the same bytes),
built by `build.sh` for every target next to OREP's core. Streams: `formato/FORMATO-PARC.md`
§6.9 (`tta`) and §6.10 (`mm`); older `tta`/`mm` blocks no longer decode. Work area:
`/mnt/IA_LAB/agentes/PArc/mmtta/` (data copies in `data/`, scripts in `scripts/`, CSVs in `logs/`).

**`tta`** (lossless audio, `$wav` presets: `wav = tta`, `wavfast = tta:m1`). Per channel: fixed
first-order prediction, a short sign-sign adaptive stage over the channel's last four values and
the neighbouring channel (stereo goes through lossless mid/side first), a cascade of sign-sign
LMS filters on 16-bit history (16 taps at `m1`, 32 at `m2`, 256 + 16 from `m3`), and an adaptive
binary range coder for the residual: its bit length as a 3-level tree around the length the
running mean expects, then one or two modeled bits under the leading one and the rest raw. The
coder is branchless (data-dependent branches cost more than the arithmetic). Frames of 2^17
samples bound the coded bytes; a frame that does not compress is stored with the state rolled
back. The format comes from WAV/RIFX/AIFF/AIFC headers (the old one found only WAV) or sample
statistics. Levels: `m1` LMS 16, no short stage, raw mantissa; `m2` LMS 32 + short stage; `m3`..`m5`
LMS 256+16 + short stage, one modeled mantissa bit; `m6`.. two modeled bits; `m9` also a final
short stage. On the tuning set (16.65 MB for the old `tta`): `m1` 16.61, `m2` 16.33, `m3` 16.06 MB.

**`mm`** (filter before grzip/plz/lzma, `$bmp` presets and `ex1`). Layout from container headers
(WAV/AIFF, BMP and bare DIB, TGA, binary PGM/PPM, uncompressed TIFF: the header also gives the row
length) or statistics (plus the frame phase and, for 8-bit pixels, the row length searched as the
distance where the bytes repeat best: TIFFs whose directory is at the end). Images are predicted
from their neighbours (left, up, a+b−c, LOCO-I MED or the average) with the residuals of R and B
optionally minus G's; audio from one or two samples back. The predictor is the cheapest on a
128 KB sample; the filter is skipped when a fast LZ estimate says the raw sample compresses
better (synthetic and palette images: without that test some of them grew up to 77 % under
grzip). The old `mm` was a byte-oriented per-channel delta and left TGA/TIFF/PPM alone.

**Presets** (`img` = 92 uncompressed BMP/TGA/PPM/TIFF files, 194 MB; `wav` = WAV/AIFF from the
corpus plus WavPack/FLAC samples decoded to 8/16/24/32-bit, float and 6-channel WAV, 215 MB; one
job at a time, T1 on core 2 and T4 on cores 2-5, best of 2-3 runs with old and new alternating;
`logs/seq_*.csv`). Old = `main` 762a331 for the `bwt` chains (`img` -m2/-m3/-m5), `main` 21fab03 for
the rest (the plz/lzma/tta code is the same in both).

| set | preset | T | old size | new size | Δ | comp wall old/new (s) | dec wall old/new (s) | comp MB old/new | dec MB old/new |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| img | -m5 | 1 | 81,994,390 | 74,934,634 | -8.61 % | 26.41 / 23.29 | 17.35 / 15.71 | 286 / 286 | 70 / 70 |
| img | -m5 | 4 | 81,995,901 | 74,936,115 | -8.61 % | 7.71 / 6.95 | 5.05 / 4.62 | 463 / 462 | 109 / 148 |
| img | -m3 | 1 | 84,668,751 | 76,968,999 | -9.09 % | 11.70 / 8.84 | 8.04 / 7.96 | 77 / 77 | 35 / 35 |
| img | -m3 | 4 | 81,980,853 | 74,931,470 | -8.60 % | 6.84 / 6.14 | 4.84 / 4.42 | 194 / 265 | 101 / 130 |
| img | -m2 | 1 | 107,286,121 | 92,782,002 | -13.52 % | 4.09 / 3.42 | 1.21 / 1.20 | 77 / 79 | 32 / 32 |
| img | -m2 | 4 | 85,131,634 | 77,428,666 | -9.05 % | 3.03 / 2.57 | 2.40 / 2.37 | 207 / 214 | 109 / 131 |
| img | -m5x | 1 | 87,750,109 | 82,256,396 | -6.26 % | 71.09 / 79.83 | 4.83 / 4.81 | 359 / 359 | 40 / 40 |
| img | -m5x | 4 | 87,557,701 | 82,136,865 | -6.19 % | 19.46 / 20.14 | 1.50 / 1.37 | 1113 / 1084 | 219 / 215 |
| img | -m2x | 1 | 107,411,111 | 92,885,808 | -13.52 % | 4.10 / 3.62 | 1.15 / 1.13 | 68 / 69 | 30 / 30 |
| img | -m2x | 4 | 108,769,954 | 94,783,761 | -12.86 % | 2.57 / 2.18 | 0.64 / 0.55 | 327 / 276 | 162 / 149 |
| img | -mex1 | 1 | 108,754,043 | 94,883,994 | -12.75 % | 4.37 / 3.76 | 1.29 / 1.24 | 48 / 48 | 48 / 48 |
| img | -mex1 | 4 | 109,164,086 | 95,179,480 | -12.81 % | 1.31 / 1.20 | 0.37 / 0.38 | 305 / 292 | 151 / 145 |
| wav | -m5 | 1 | 149,045,339 | 140,758,528 | -5.56 % | 28.36 / 24.10 | 35.79 / 16.92 | 184 / 183 | 66 / 45 |
| wav | -m5 | 4 | 149,047,018 | 140,760,212 | -5.56 % | 13.35 / 10.40 | 9.19 / 6.26 | 400 / 343 | 70 / 55 |
| wav | -m2 | 1 | 151,246,198 | 143,906,486 | -4.85 % | 7.32 / 6.67 | 7.27 / 5.88 | 74 / 74 | 45 / 45 |
| wav | -m2 | 4 | 153,069,670 | 145,729,994 | -4.79 % | 2.10 / 1.81 | 1.98 / 1.65 | 144 / 148 | 62 / 50 |
| wav | -m5x | 1 | 150,115,891 | 142,705,121 | -4.94 % | 15.52 / 11.87 | 7.20 / 6.75 | 184 / 184 | 29 / 29 |
| wav | -m5x | 4 | 150,118,216 | 142,705,714 | -4.94 % | 10.42 / 8.82 | 3.89 / 2.76 | 350 / 348 | 58 / 41 |
| wav | -m2x | 1 | 151,448,440 | 143,904,721 | -4.98 % | 14.09 / 13.27 | 13.55 / 10.03 | 54 / 55 | 32 / 31 |
| wav | -m2x | 4 | 153,592,088 | 145,733,197 | -5.12 % | 3.79 / 3.20 | 3.50 / 2.62 | 144 / 147 | 52 / 36 |
| wav | -mex1 | 1 | 174,482,178 | 170,434,375 | -2.32 % | 4.03 / 3.99 | 1.66 / 1.50 | 57 / 57 | 52 / 52 |
| wav | -mex1 | 4 | 174,489,788 | 170,415,518 | -2.33 % | 1.32 / 1.36 | 0.50 / 0.48 | 318 / 313 | 155 / 161 |

Alone (T1, same data): `tta` 155.1 → 139.1 MB (−10.3 %), 14.9 → 14.1 s / 19.8 → 14.2 s, 18 → 10 MB;
`tta:m1` 155.7 → 141.3 MB, 7.5 → 6.6 s / 7.7 → 6.9 s. `mm` alone on `img`: 1.59 → 1.02 s to filter,
0.22 → 0.27 s to unfilter (the old one stored TGA/TIFF/PPM untouched; the new one filters them), 7 → 8 MB.

Gaps (measured on a loaded shared machine, so cells within ~3 % are noise): `-m5x` img T1/T4 compresses
3-12 % slower (lzma's match finder on the filtered images, for 6 % less); `-mex1` wav T4 +3 % to
compress (within noise; T1 is faster). Peak RSS at T4 on `img` with `bwt` is up to 35 % higher
(decoding -m3/-m5, compressing -m3): the mm stage itself holds under 1.5 MB, the rest is which `bwt`
blocks run together; not resolved. `mm` alone unfilters slower than the old one because the old one
left most of these files untouched.

## `bwt` replaces GRZip (2026-11-23)

GRZip (LGPL, FreeArc's `grzip`) is gone: `src/parc_grzip.pas`, `parc_grzipenc.pas` and
`tests/test_grzip.lpr` were removed without their bodies being read. The new codec is
`src/parc_bwt.pas` (stages, block format, segmentation; own code) plus a C core in `src/bwt/`
compiled per target by `build.sh` like OREP's, without the C library (`nm -u` of the object is
empty on linux64/32, arm64, win64/32): **libsais 2.12.2** unchanged (suffix sorting, forward and
inverse BWT) and the three **QLFC** coders of **libbsc 3.4.1** translated from C++ to C, both
Apache-2.0 (notices in `src/bwt/`, provenance in `src/bwt/VERSION`, `docs/LIBRERIAS.md`).
Stream: `formato/FORMATO-PARC.md` §6.8. `grzip:...` method strings are written as `bwt:...`;
archives with old `grzip` blocks are refused with exit code 3 ("extract with PArc 0.0.5").

Per block: **LZP** (the model of the own `lzp`, §6.5; the encoder runs in C with the same bytes,
checked by `tests/bwt.sh`) only where 128-byte repeats are common (estimated from content-defined
samples: it pays on collections of texts, loses on dictionaries and markup), at `m1`..`m3` a
second pass with 4 times the minimum when the LZP takes away more than half of the block; then
the transform and QLFC: at `m4` libbsc's **order-5 sort transform** (radix sort, translated to C
with a bounded inverse) on blocks of 1 MB or more and the **fast** coder; the BWT and the
**static** coder at `m2`/`m3`, **adaptive** (3 counters + mixer) at `m1`; blocks whose transform
output has few runs (under 1/8 of the bytes against the fast coder, under 30 % against the
static one) take the adaptive coder, which there costs little more and is 2–13 % smaller.
The encoder **cuts blocks where order-1 statistics change** (a 1-in-8 sample, integer costs,
a split must save 1/32 + 6 KB; −7 % on a solid block of many text formats), and with
`a` uses blocks of 3/4 of the block size at `m1` (half at `m2`..`m4`), which keeps the threads'
memory below GRZip's. (Until 2026-12-17 the pieces of a cut block were also cut into quarters
with `a`: that cost 15–19 % on prose collections and gained nowhere, so it was removed.) Blocks are coded and decoded in
parallel within the `PARC_THREADS` budget; the pieces of a cut block go to their jobs as slices
of the buffer (no copies), and the job queue grows past threads + 1 only while the input held by
the queued jobs stays within 3/2 of what the first queue holds with full blocks; the output does not depend on the threads or the platform
(`tests/filters_cross.sh`: same bytes on linux64, linux32, linuxarm64, win64, win32;
`tests/determinism.sh`).

Presets: same strings with `bwt` for `ex3t`, `ex4t`, `bmp`, `bmpfast`; `2t` and `ex2t` add `e1` (the
static coder instead of `m4`'s fast one: smaller on mixed text, still faster than GRZip); `3t`
(`-m3` text at one thread) is now `dict:p:64m:85% + bwt:m1:8m:32:h20:a` instead of
`dict + lzp:64m + grzip:m3:8m:l:a`: bwt's own LZP and the adaptive coder are smaller, faster and
use much less memory than the separate 64 MB `lzp` stage in front of the static coder.

**Measurements, round 2** (old = main 21fab03 with GRZip, new = this branch 5e29210; old and
new runs alternate, best of 3 for times, highest of 3 for memory; T1 pinned to one of cores
18/20/22, T4 to 28-31, three T1 cells and one T4 cell at a time on cores that were idle;
size in bytes, times in s (wall), memory = peak RSS in MB; `/mnt/IA_LAB/agentes/PArc/bwt/q5.txt`;
sets: `prose` = corpus `text/txt` (32 MB, 114 files), `small` = 3,247 files of 400 text formats
of the corpus (77 MB), `txtonly` = the 2,080 files of `small` that the presets send to the text
group (37 MB), `silesia` = dickens, webster, xml, samba, nci, reymont (114 MB), `enw` = enwik8,
`bmp` = 25 MB of corpus bitmaps; "preset -mN" = the real presets on all files of the set; at T4
`-m2` uses `ex2t` and `-m4` `ex4t` for the text group, at T1 `-m4` uses no bwt at all):

| set | method (old → new) | T | size old | size new | Δ | comp old/new | comp MB old/new | dec old/new | dec MB old/new |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| prose | preset -m2 | 4 | 7,427,239 | 6,927,474 | -6.73 % | 0.75 / 0.63 | 133 / 109 | 0.91 / 0.63 | 113 / 76 |
| prose | preset -m3 | 4 | 6,947,819 | 6,752,343 | -2.81 % | 1.68 / 0.69 | 127 / 105 | 1.05 / 0.40 | 133 / 78 |
| prose | preset -m4 | 4 | 6,750,182 | 6,603,176 | -2.18 % | 2.22 / 1.26 | 136 / 112 | 1.47 / 0.90 | 132 / 78 |
| prose | ex3t | 4 | 6,964,328 | 6,763,330 | -2.89 % | 1.03 / 0.62 | 167 / 110 | 0.90 / 0.38 | 127 / 70 |
| prose | alone m4 | 1 | 7,384,030 | 6,810,506 | -7.77 % | 1.89 / 1.59 | 64 / 53 | 2.37 / 1.92 | 52 / 41 |
| prose | alone m4 | 4 | 7,384,030 | 6,810,506 | -7.77 % | 0.55 / 0.50 | 195 / 181 | 0.72 / 0.62 | 169 / 134 |
| prose | 2t | 1 | 7,424,399 | 6,914,152 | -6.87 % | 1.94 / 1.73 | 62 / 33 | 2.32 / 1.94 | 51 / 25 |
| prose | ex2t | 1 | 7,415,418 | 6,911,356 | -6.80 % | 1.95 / 1.75 | 62 / 33 | 2.30 / 1.90 | 51 / 25 |
| prose | ex2t | 4 | 7,415,418 | 6,911,356 | -6.80 % | 0.64 / 0.54 | 131 / 116 | 0.71 / 0.61 | 130 / 72 |
| small | preset -m2 | 1 | 12,113,500 | 11,965,682 | -1.22 % | 3.21 / 3.19 | **135 / 136** | 1.54 / 1.08 | **84 / 85** |
| small | preset -m2 | 4 | 11,978,849 | 11,831,417 | -1.23 % | **0.99 / 1.00** | 165 / 159 | 0.55 / 0.39 | 96 / 92 |
| small | preset -m3 | 1 | 11,396,190 | 11,331,638 | -0.57 % | 5.83 / 5.58 | **108 / 111** | 2.77 / 1.94 | 95 / 87 |
| small | preset -m3 | 4 | 10,768,359 | 10,579,556 | -1.75 % | 5.62 / 5.61 | 162 / 156 | 0.57 / 0.53 | 106 / 94 |
| small | preset -m4 | 1 | 10,481,352 | 10,481,352 | +0.00 % | 10.04 / 9.84 | **258 / 259** | 3.26 / 3.04 | **273 / 274** |
| small | preset -m4 | 4 | 10,536,129 | 10,479,862 | -0.53 % | 5.25 / 5.24 | **188 / 192** | 0.88 / 0.75 | **103 / 105** |
| small | ex4t | 4 | 11,068,760 | 10,822,096 | -2.23 % | 2.33 / 1.69 | 75 / 63 | 1.63 / 1.04 | 41 / 37 |
| small | ex3t | 1 | 11,233,231 | 10,944,862 | -2.57 % | 5.86 / 3.98 | 30 / 22 | 3.11 / 2.20 | 21 / 16 |
| small | ex3t | 4 | 11,233,231 | 10,944,862 | -2.57 % | 1.97 / 1.36 | 76 / 66 | 0.97 / 0.73 | 42 / 37 |
| small | alone m3 | 1 | 11,392,942 | 11,043,577 | -3.07 % | 4.58 / 3.99 | 61 / 48 | 5.51 / 2.18 | 48 / 35 |
| small | alone m3 | 4 | 11,392,942 | 11,043,577 | -3.07 % | 1.37 / 1.28 | 221 / 94 | 1.49 / 0.71 | 150 / 48 |
| small | alone m4 | 1 | 11,582,418 | 11,392,853 | -1.64 % | 3.39 / 2.95 | 61 / 50 | 3.27 / 1.48 | 48 / 34 |
| small | alone m4 | 4 | 11,582,418 | 11,392,853 | -1.64 % | 1.05 / 1.03 | 212 / 100 | 0.93 / 0.61 | 160 / 53 |
| small | 2t | 1 | 10,888,183 | 10,981,101 | +0.85 % | 3.73 / 3.62 | 28 / 25 | 3.17 / 2.12 | 20 / 16 |
| small | ex2t | 1 | 10,887,211 | 10,981,102 | +0.86 % | 3.89 / 3.54 | 28 / 25 | 3.41 / 2.05 | 20 / 16 |
| small | ex2t | 4 | 10,887,211 | 10,981,102 | +0.86 % | 1.32 / 1.17 | 71 / 69 | 1.03 / 0.67 | 45 / 37 |
| txtonly | ex4t | 4 | 4,550,728 | 4,494,474 | -1.24 % | 1.06 / 0.98 | **49 / 59** | **0.67 / 0.71** | **30 / 38** |
| txtonly | 2t | 1 | 4,656,469 | 4,508,643 | -3.17 % | **1.46 / 1.50** | 27 / 23 | 1.28 / 0.86 | 18 / 13 |
| txtonly | 2t | 4 | 4,656,469 | 4,508,643 | -3.17 % | 0.55 / 0.51 | **41 / 47** | 0.43 / 0.31 | 27 / 25 |
| silesia | ex4t | 4 | 16,268,965 | 16,105,906 | -1.00 % | 4.48 / 2.24 | 294 / 173 | 3.01 / 1.42 | 186 / 103 |
| silesia | ex3t | 1 | 16,969,066 | 16,542,521 | -2.51 % | 9.95 / 6.30 | 77 / 33 | 6.60 / 3.30 | 56 / 30 |
| silesia | ex3t | 4 | 16,969,066 | 16,542,521 | -2.51 % | 2.90 / 1.93 | 260 / 138 | 2.38 / 0.97 | 166 / 77 |
| silesia | alone m3 | 4 | 17,922,811 | 15,935,585 | -11.09 % | 2.08 / 1.91 | 252 / 227 | 2.71 / 1.09 | 172 / 155 |
| silesia | alone m3:h20:a | 4 | 17,841,513 | 16,542,520 | -7.28 % | 2.12 / 1.76 | 234 / 135 | 2.85 / 0.89 | 124 / 73 |
| silesia | alone m4 | 1 | 18,459,621 | 17,719,011 | -4.01 % | 5.46 / 3.98 | 69 / 59 | 6.21 / 4.40 | 57 / 49 |
| silesia | alone m4 | 4 | 18,459,621 | 17,719,011 | -4.01 % | 1.63 / 1.16 | 252 / 222 | 1.88 / 1.48 | 188 / 137 |
| silesia | 2t | 1 | 18,367,833 | 17,704,284 | -3.61 % | 5.72 / 4.73 | 70 / 35 | 6.26 / 4.96 | 58 / 30 |
| silesia | ex2t | 1 | 18,364,964 | 17,703,420 | -3.60 % | 5.62 / 4.68 | 70 / 35 | 6.34 / 4.92 | 58 / 30 |
| silesia | ex2t | 4 | 18,364,964 | 17,703,420 | -3.60 % | 1.63 / 1.40 | 232 / 135 | 2.00 / 1.42 | 144 / 98 |
| enw | ex3t | 4 | 25,206,848 | 24,595,067 | -2.43 % | 3.72 / 1.85 | 209 / 115 | 2.62 / 1.09 | 203 / 97 |
| enw | alone m4 | 1 | 26,576,343 | 24,866,641 | -6.43 % | 6.54 / 4.63 | 68 / 59 | 8.45 / 6.93 | 58 / 49 |
| enw | alone m4 | 4 | 26,576,343 | 24,866,641 | -6.43 % | 1.75 / 1.32 | 240 / 231 | 2.23 / 2.01 | 217 / 188 |
| enw | 2t | 1 | 26,789,612 | 25,115,580 | -6.25 % | 6.83 / 5.52 | 68 / 36 | 8.48 / 6.60 | 59 / 28 |
| enw | ex2t | 1 | 26,783,816 | 25,115,551 | -6.23 % | 6.62 / 5.05 | 68 / 36 | 7.92 / 6.30 | 59 / 28 |
| enw | ex2t | 4 | 26,783,816 | 25,115,551 | -6.23 % | 2.31 / 1.65 | 176 / 129 | 2.33 / 1.99 | 186 / 96 |
| bmp | bmp | 1 | 5,626,207 | 5,527,607 | -1.75 % | 5.11 / 3.62 | 39 / 31 | 2.72 / 1.75 | **27 / 27** |
| bmp | bmp | 4 | 5,626,207 | 5,527,607 | -1.75 % | 1.33 / 0.98 | 116 / 69 | 0.69 / 0.46 | 51 / 40 |
| bmp | bmpfast | 1 | 6,018,795 | 5,764,718 | -4.22 % | 1.98 / 1.40 | 43 / 28 | 1.63 / 0.83 | 33 / 20 |
| bmp | bmpfast | 4 | 6,018,795 | 5,764,718 | -4.22 % | 0.55 / 0.44 | **65 / 65** | 0.46 / 0.24 | 58 / 52 |

Bold = new worse. Changes since round 1: `m4` uses the order-5 sort transform (blocks of 1 MB
or more) with the fast coder (about a third less compression time than the BWT); `2t`/`ex2t` use the static coder; blocks with few runs take the adaptive coder instead of
the static one below 30 % runs (−0.2..−0.3 % on small and Silesia for +2..4 % time); the pieces of a
cut block are slices of the buffer instead of copies; the encoder queue holds jobs by memory past
threads + 1 (`m2`..`m4`), so small pieces queue behind a slow block (ex2t Silesia T4 1.76 →
1.40 s, `2t` on `txtonly` T4 0.66 → 0.51 s); the LZP second pass also at `m2`/`m3`.

**Where it does not win (2026-11-23, round 2):**
- *`2t`/`ex2t` alone on all of `small`*: +0.85 % size (was +4.3 %). On the files that the presets
  actually send to `2t` (`txtonly`) it is −3.2 %, and the real `-m2` preset is −1.2 % on `small`.
  What is left is QLFC's static coder against GRZip's on very redundant structured files: the
  adaptive coder closes it (−0.6 %) but is 2× slower per byte; per-block choices by size, runs or
  estimated entropy were measured on the dumped blocks and none pays: its gain is spread evenly
  (1.5–2 % on every kind of block). LZP from 48 instead of 32 gives +0.16 % but slows `-m2` at T4
  by 3–5 %, so `ex2t` keeps 32.
- *Text-group memory at T4* (`ex4t` +20 % comp / +27 % dec, `2t` +15 % comp on `txtonly`, and
  with them `-m4` T4 +2 %): bwt's jobs hold more than GRZip's — the LZP output beside the input
  slice and 4 bytes per byte for the suffix array, about 6 bytes per byte of the piece at the
  same time. The time is 7–10 % better there. Capping the queue
  growth at `m1` (it does not extend its queue) took `-m4` T4 from 205 to 195 MB; giving the
  memory back further means fewer blocks in flight, which costs the time again.
- *`-m2`/`-m3` T1 memory on `small` (+0.7 % / +2.4 %)*: the binary group (identical code) sets the
  peak; bwt's text pass alone uses 10–25 % less than GRZip's (`2t` T1: 25 vs 28 MB); the 1–3 MB
  difference in the whole process was not tracked further.
  `-m4` T1 rows: no bwt block at all (identical archives), so the ±1 % there is run-to-run noise.
- *`txtonly` `2t` T1 time* (1.50 vs 1.46 s, within run-to-run spread: alternating runs gave
  1.44–1.51 vs 1.40–1.50) and `-m2` small T4 (1.00 vs 0.99; 6 alternating runs: 0.97–1.08
  vs 1.02–1.16).
- *Peak memory with two solid blocks at T4 is bimodal* in both (old `-m4` small: 157 MB at 6.3 s
  or 190 MB at 5.3 s depending on which block finishes first and lets `4x4` grow into its threads);
  new is always in the faster mode (5.2 s, 192–196 MB).

## Own `4x4` replacing FreeArc's (2026-11-23)

FreeArc's 4x4 (GPL; encoder in `parc_encoders`, decoder in `parc_methods`) is gone, removed
without reading its bodies. `src/parc_4x4.pas` is PArc's own stage (MIT): same method name and
parameters (`4x4[:b<mem>][:r<N>][:t][:i]:<inner>`), new stream (`formato/FORMATO-PARC.md` §6.12:
`"4X"` + version, stored / packed / mixed records, end record). **Old `4x4` blocks no longer
decode.** Encoder: one record per block, blocks compressed on a pool of the thread budget and
written in order (queue = threads; plz engines reused only for blocks <= 2 MB). With a slow inner
method (lzma, ppmd, chains; not plz/lz4) 64 KB cells with order-0 entropy >= r and an LZ+entropy
estimate (4-byte matches up to 1 MB back) saving < 0.2 % (< 4 % in a near-random block) are
noise; runs of >= 256 KB of noise are stored apart unless a content-defined repeat scan finds
them repeated in the block (a repeat touching a run's end is cut off the run), and the rest of the
block is packed as one stream (it keeps its context). Decoder: records decoded in parallel and
delivered in order; a packed part that does not decode gives zeros and a warning; read-ahead of
16 MB plus the stored bytes in flight. `tests/4x4.sh` (110 checks); `tests/cli.sh` and the full
suite pass.

Old (main e4e76fd) vs new, PARC_THREADS=4 unless T1, taskset 8 cores, best of 3 (sizes are
exact; times in s, memory peak RSS in MB, comp / dec). Sets copied from the corpus: `exe`
151 MB of executables/installers, `mixed` 152 MB of documents/other/poly/fonts, `noisy` 115 MB of
archives/video, `s20` one 18 MB near-random installer. At T1 the presets do not use 4x4 (same
bytes).

| set | method | T | size | comp s old/new | comp MB | dec s | dec MB |
|---|---|---|---|---|---|---|---|
| exe | -m1 | 4 | −0.23 % | 0.56 / 0.58 | 248 / 270 | 0.26 / 0.28 | 199 / 184 |
| exe | -m2 | 4 | −0.42 % | 0.83 / 0.85 | 386 / 372 | 0.22 / 0.23 | 206 / 231 |
| exe | -m3 | 4 | −0.43 % | 3.21 / 3.11 | 333 / 339 | 0.66 / 0.59 | 176 / 192 |
| exe | -m4 | 4 | −1.00 % | 7.72 / 4.52 | 357 / 366 | 1.31 / 1.06 | 194 / 216 |
| exe | -m5 | 4 | −0.38 % | 10.11 / 9.71 | 797 / 687 | 2.18 / 1.91 | 308 / 312 |
| mixed | -m1 | 4 | −0.03 % | 0.62 / 0.63 | 276 / 258 | 0.24 / 0.24 | 232 / 167 |
| mixed | -m2 | 4 | −0.42 % | 1.53 / 1.51 | 327 / 298 | 0.43 / 0.43 | 235 / 184 |
| mixed | -m3 | 4 | −0.46 % | 5.88 / 6.13 | 355 / 318 | 1.18 / 1.01 | 223 / 174 |
| mixed | -m4 | 4 | −0.59 % | 6.02 / 6.26 | 365 / 328 | 1.29 / 1.41 | 225 / 181 |
| mixed | -m5 | 4 | −0.02 % | 12.97 / 13.16 | 1054 / 1001 | 1.53 / 1.54 | 402 / 380 |
| noisy | -m1..-m5 | 4 | −0.14..−0.26 % | ≤ old (0.47/0.49 at -m1) | 253–895 / 281–1170 | ≤ old | ≤ old |
| s20 | -m1..-m5 | 4 | −0.20..−0.41 % | 0.09–0.56 / 0.10–0.47 | 82–106 / 83–110 | 0.04–0.13 / 0.04–0.09 | 49–53 / 42–48 |
| exe | 4x4:lzma | 1 / 4 | −0.53 % | 20.8→15.8 / 14.8→8.6 | 377→254 / 518→369 | 3.17→2.42 / 3.15→1.21 | 168→201 / 238→332 |
| mixed | 4x4:lzma | 1 / 4 | −9.15 % | 28.6→28.0 / 14.4→13.8 | 324→224 / 553→386 | 3.01→2.97 / 1.56→1.38 | 216→146 / 267→278 |
| noisy | 4x4:lzma | 1 / 4 | −0.24 % | 29.1→25.4 / 17.9→14.2 | 363→286 / 504→317 | 3.47→2.82 / 2.04→1.49 | 212→162 / 249→234 |
| exe | 4x4:plz | 1 / 4 | −0.45 % | 1.89→1.96 / 0.77→0.85 | 137→90 / 304→246 | = | 83→85 / 174→126 |
| mixed | 4x4:plz | 1 / 4 | −7.80 / −0.62 % | 2.66→2.74 / 1.09→1.17 | 87→84 / 229→217 | = | 89→81 / 167→113 |
| noisy | 4x4:plz | 1 / 4 | −0.01 / **+0.56 %** | 2.13→2.37 / 0.76→0.85 | 86→86 / 230→180 | ≤ | 87→76 / 155→84 |
| all | 4x4:lz4 | 1 / 4 | −0.01..−0.09 % | faster (1.02→0.55 …) | ≤ | ≤ | ≤ (exe T4 109→138) |
| exe | 4x4:b7mb:ppmd | 1 / 4 | −0.20 % | 18.2→16.4 / 8.9→8.8 | = | 21.6→18.3 / 6.80→6.86 | 95→102 / 307→366 |
| mixed/noisy | 4x4:b7mb:ppmd | 1 / 4 | −0.10..−0.20 % | ≤ | ≤ | ≤ (mixed T4 8.26→8.50) | ≤ |

Gaps (cells not won): `4x4:plz` alone is 4–12 % slower to compress (no noise analysis for plz;
plz engines are not cached for 8 MB blocks, which saves 40–60 MB) and +0.56 % on `noisy` at T4;
decode memory of `4x4:lzma` (64 MB blocks) is higher because the blocks now decode in parallel
(2.6× faster at T4) and of exe `-m2..-m4` (+12..25 MB); `4x4:ppmd` decoding at T4 is a tie in
time for +59 MB (records mostly stored need read-ahead by bytes); the near-random `s20` file is
0.1 s slower with lzma/plz (the cell analysis), and `-m1` compression memory on exe is +22 MB.

## Own solid-block planning replaces the `ArhiveFileList.hs` port (2026-11-23)

`src/parc_filelist.pas` (1470 lines, a step-by-step port of FreeArc's `ArhiveFileList.hs`,
`find_type`, `typeByCompressor`, `splitBy`…) and the FreeArc-style `PlanUpdate` (`join_lists` +
merge) are gone. Inventory of what else is FreeArc-derived outside the codecs:
[`GPL-AUDIT.md`](GPL-AUDIT.md). The replacement is `src/parc_solid.pas` (MIT, own design; the
header of the unit is the spec):

- *Groups*: from the own file group table of `parc_presets` (`FileGroupMatches`: the set of
  groups a file matches; `FileGroupRank`: its sort rank), since 2026-11-25 (before that a
  private compiled copy of `arc.groups`).
- *Order*: group rank, extension, folder, name; then **twins**: a file whose base name appeared
  earlier in the same (group, extension) run moves right behind the first one, so copies kept in
  several folders (versions, other targets) end up together. With `-s-`/`-s1f` or when
  everything is stored the input order is kept (it does not matter there, and it is cheaper).
- *Kind*: first group of the `-m` list in the file's set; content decides when the list has
  `$text`/`$compressed` (detector of `parc_filetype`, at the `-m` level): 1, 3 or 5 samples of 64 KB (by size), majority vote (unanimous for text
  when the default is `lzma:max`, `-m6` and up); small files (runs up to 1 MB, two samples) are
  judged together with their same-extension neighbours; compressed data moves any kind to
  `$compressed`, text only default/compressed files; `$wav`/`$bmp` that do not look like media
  fall back. Parallel reading in a job pool; the result depends only on the bytes.
- *Blocks*: `-s` limits as documented (USO.md), `tta`/`mm` without explicit layout one file per
  block, at most one `dict`/`lzp` block or four `bwt` blocks per solid block; blocks in the order
  of their first file.
- *Updates*: whole old blocks are copied; a block that loses or replaces files is rewritten in
  its order (the new version in the place of the old one) with the list's method of the same
  stages (or its old method); new files that replace nothing go into new blocks (adding files
  never rewrites old blocks). `--recompress`/`d -m` plan everything again, old files keeping the
  kind of their block.

Tests: `tests/solid.sh` (round trips with every `-s` form and several levels, the `-s` limits,
kinds by name and content, twins, the bwt cap, T1 == T8 plan, updates, edge cases). With the
own 4x4 merged: `./build.sh all` builds every target and all 34 `tests/*.sh` pass (`fixes.sh`
needs sudo and `bench_vs_freearc.sh` needs `ARC_EXE`, not run).

Measured against main `e4e76fd` (old) on three sets copied to IA_LAB: `fpc` (FPC units for
i386-linux and i386-win32 plus docs, 301 MB, 3065 files: the same unit names in two targets),
`mixed` (corpus sample of every category, 409 MB, 3946 files) and `txt` (corpus `text` files of
20 KB–6 MB, 399 MB, 1698 files). Cores 40-47 (`taskset`), best of 3, `a` then `t`; MB = peak RSS.
The machine was shared and noisy (repeated runs of the same binary vary by up to 5–10 %).

| set | T | -m | size old | size new | Δ size | comp s old/new | comp MB old/new | test s old/new | test MB old/new |
|---|---|---|---|---|---|---|---|---|---|
| fpc | 1 | 1 | 41218474 | 40903728 | -0.76% | 2.77 / 2.82 | 172 / 171 | 0.79 / 0.76 | 116 / 116 |
| fpc | 4 | 1 | 42950094 | 42681722 | -0.62% | 1.19 / 1.16 | 247 / 244 | 0.30 / 0.32 | 200 / 202 |
| fpc | 1 | 2 | 29723438 | 29445548 | -0.93% | 9.35 / 9.70 | 311 / 310 | 1.14 / 1.09 | 244 / 244 |
| fpc | 4 | 2 | 31388394 | 31130723 | -0.82% | 2.30 / 2.39 | 499 / 505 | 0.33 / 0.32 | 397 / 398 |
| fpc | 1 | 3 | 28308087 | 28195909 | -0.40% | 13.88 / 13.67 | 322 / 322 | 2.30 / 2.21 | 210 / 210 |
| fpc | 4 | 3 | 27263669 | 27081949 | -0.67% | 8.92 / 9.16 | 536 / 553 | 0.78 / 0.74 | 388 / 404 |
| fpc | 1 | 4 | 26855395 | 26806279 | -0.18% | 30.79 / 32.14 | 291 / 290 | 2.28 / 2.24 | 210 / 210 |
| fpc | 4 | 4 | 26386036 | 26204247 | -0.69% | 10.65 / 10.77 | 626 / 665 | 0.71 / 0.72 | 425 / 419 |
| fpc | 1 | 5 | 24621612 | 24588327 | -0.14% | 60.21 / 63.19 | 1124 / 1122 | 2.17 / 2.27 | 210 / 210 |
| fpc | 4 | 5 | 25057432 | 24878760 | -0.71% | 17.43 / 16.72 | 1413 / 1379 | 0.75 / 0.74 | 392 / 428 |
| fpc | 1 | 6 | 22898904 | 22805053 | -0.41% | 106.40 / 106.73 | 574 / 573 | 1.95 / 1.94 | 214 / 213 |
| fpc | 4 | 6 | 22898904 | 22805053 | -0.41% | 34.32 / 34.19 | 1214 / 1213 | 1.10 / 1.07 | 351 / 352 |
| fpc | 1 | 7 | 22841309 | 22739648 | -0.45% | 130.28 / 132.53 | 878 / 877 | 2.26 / 2.21 | 245 / 246 |
| fpc | 4 | 7 | 22841309 | 22739648 | -0.45% | 39.47 / 38.87 | 1837 / 1862 | 1.20 / 1.15 | 415 / 413 |
| fpc | 1 | 8 | 22777433 | 22724549 | -0.23% | 130.08 / 127.78 | 1077 / 1077 | 2.31 / 2.18 | 310 / 310 |
| fpc | 4 | 8 | 22777433 | 22722872 | -0.24% | 37.93 / 37.45 | 2102 / 2154 | 1.21 / 1.21 | 543 / 543 |
| fpc | 1 | 9 | 22777721 | 22730275 | -0.21% | 111.03 / 111.43 | 1207 / 1205 | 2.09 / 2.02 | 350 / 349 |
| fpc | 4 | 9 | 22777721 | 22728565 | -0.22% | 35.12 / 35.24 | 2395 / 2416 | 1.12 / 1.10 | 584 / 584 |
| fpc | 1 | x | 22777721 | 22730275 | -0.21% | 117.92 / 119.87 | 1207 / 1205 | 2.19 / 2.12 | 349 / 349 |
| fpc | 4 | x | 22777721 | 22728565 | -0.22% | 36.18 / 36.15 | 2393 / 2415 | 1.17 / 1.17 | 571 / 583 |
| mixed | 1 | 1 | 199246734 | 199261734 | +0.01% | 4.29 / 4.06 | 177 / 176 | 1.29 / 1.28 | 117 / 117 |
| mixed | 4 | 1 | 200085040 | 200098785 | +0.01% | 1.57 / 1.58 | 280 / 278 | 0.52 / 0.52 | 248 / 245 |
| mixed | 1 | 2 | 179758794 | 179215682 | -0.30% | 14.26 / 13.76 | 321 / 319 | 3.11 / 3.36 | 218 / 215 |
| mixed | 4 | 2 | 184492718 | 184082402 | -0.22% | 3.88 / 3.78 | 464 / 479 | 1.17 / 1.11 | 304 / 267 |
| mixed | 1 | 3 | 173178031 | 172744493 | -0.25% | 34.17 / 33.31 | 372 / 371 | 8.65 / 8.76 | 211 / 212 |
| mixed | 4 | 3 | 168949494 | 168899353 | -0.03% | 14.82 / 14.04 | 509 / 512 | 2.62 / 2.68 | 366 / 360 |
| mixed | 1 | 4 | 168010452 | 167871763 | -0.08% | 60.50 / 60.27 | 345 / 339 | 11.27 / 11.39 | 324 / 372 |
| mixed | 4 | 4 | 168173463 | 167856934 | -0.19% | 17.03 / 17.58 | 633 / 634 | 3.34 / 3.29 | 404 / 335 |
| mixed | 1 | 5 | 166477619 | 166417349 | -0.04% | 84.47 / 83.01 | 1187 / 1178 | 12.67 / 14.04 | 350 / 409 |
| mixed | 4 | 5 | 173028542 | 166408178 | -3.83% | 24.46 / 22.06 | 1413 / 1450 | 4.14 / 4.36 | 593 / 672 |
| mixed | 1 | 6 | 165142431 | 165082874 | -0.04% | 138.04 / 130.56 | 681 / 695 | 15.51 / 15.64 | 615 / 727 |
| mixed | 4 | 6 | 165142431 | 165082874 | -0.04% | 75.63 / 72.91 | 1212 / 1236 | 8.48 / 8.61 | 898 / 1030 |
| mixed | 1 | 7 | 165085734 | 165028909 | -0.03% | 132.13 / 130.13 | 1081 / 1069 | 13.88 / 15.04 | 616 / 728 |
| mixed | 4 | 7 | 165085734 | 165028909 | -0.03% | 72.52 / 70.50 | 1314 / 1357 | 8.48 / 8.28 | 924 / 1066 |
| mixed | 1 | 8 | 165055566 | 164990270 | -0.04% | 141.61 / 142.19 | 1754 / 1741 | 14.86 / 15.42 | 616 / 728 |
| mixed | 4 | 8 | 165055566 | 164990270 | -0.04% | 75.20 / 71.17 | 1887 / 1872 | 8.50 / 7.90 | 998 / 1122 |
| mixed | 1 | 9 | 165035869 | 164973313 | -0.04% | 134.56 / 154.03 | 2984 / 2965 | 15.37 / 15.90 | 616 / 728 |
| mixed | 4 | 9 | 165035869 | 164973313 | -0.04% | 77.29 / 70.83 | 3093 / 3061 | 8.40 / 8.09 | 1115 / 1247 |
| mixed | 1 | x | 165035869 | 164973313 | -0.04% | 128.66 / 129.88 | 2987 / 2967 | 14.16 / 14.55 | 616 / 728 |
| mixed | 4 | x | 165035869 | 164973313 | -0.04% | 72.04 / 69.21 | 3096 / 3072 | 8.00 / 8.00 | 1113 / 1247 |
| txt | 1 | 2 | 69693581 | 69668510 | -0.04% | 11.27 / 11.39 | 313 / 317 | 4.33 / 4.49 | 204 / 204 |
| txt | 4 | 2 | 69023812 | 68896603 | -0.18% | 3.27 / 3.28 | 352 / 369 | 1.35 / 1.35 | 200 / 206 |
| txt | 1 | 3 | 66156072 | 66197156 | +0.06% | 22.63 / 22.20 | 370 / 369 | 7.32 / 7.11 | 210 / 210 |
| txt | 4 | 3 | 61470318 | 61198213 | -0.44% | 11.38 / 11.73 | 430 / 425 | 2.00 / 2.02 | 267 / 268 |
| txt | 1 | 4 | 60155253 | 59747345 | -0.68% | 43.90 / 43.65 | 338 / 340 | 10.34 / 9.99 | 365 / 368 |
| txt | 4 | 4 | 59775637 | 59712120 | -0.11% | 14.95 / 14.76 | 550 / 542 | 2.48 / 2.47 | 260 / 272 |
| txt | 1 | 5 | 57396690 | 57033135 | -0.63% | 69.29 / 70.57 | 1170 / 1169 | 11.31 / 10.99 | 390 / 393 |
| txt | 4 | 5 | 57394508 | 57210705 | -0.32% | 21.86 / 21.98 | 1361 / 1410 | 3.94 / 3.82 | 607 / 643 |
| txt | 1 | 9 | 55298582 | 55572624 | +0.50% | 139.32 / 154.25 | 2210 / 2390 | 12.87 / 11.49 | 902 / 875 |
| txt | 4 | 9 | 55298582 | 55572624 | +0.50% | 76.35 / 81.67 | 2304 / 2477 | 9.22 / 8.77 | 1092 / 1078 |

Size: smaller in 47 of 50 cells (fpc −0.14..−0.93 %, every level; mixed −0.03..−0.30 %; txt
−0.04..−0.68 % up to `-m5`). Cells not won, and why:
- *`txt -m9` +0.50 %* (and 10 % slower, +8 % memory when compressing): against `lzma:max` the
  choice between the text chain (dict+lzp+ppmd) and the binary one is nearly a tie file by file
  (the moved files differ by 1–5 %), and on this set the old classification happened to land
  better; making text stricter or looser (tried: unanimous, majority, 40 %, first sample, plain
  ASCII) loses elsewhere (`mixed -m9`, `txt -m4`, `fpc -m3`). The rule kept is the best overall.
- *`mixed -m1` +0.01 %* and *`txt -m3` T1 +0.06 %*: ties (14 KB of 200 MB, 41 KB of 66 MB).
- *Decode memory `mixed -m6`..`-mx` +18 %* (616 → 728 MB at T1): about 20 MB more of that set is
  `$text` (by name or content), and dict+lzp keep several copies of their block while decoding.
  Decode time is the same within noise.
- *Compression time at T1 `fpc -m2`/`-m4`/`-m5` +3..5 %*: the order puts the two targets' copies
  of each unit together (−0.2..−0.9 % size) and the LZ encoders find more and longer matches.
  Measured alone (one method, no planning) `plz:4` T1 gave 8.37 s old vs 8.29–8.74 s new: within
  this machine's noise. Planning itself is cheaper than before (a `-m` whose groups all store,
  i.e. order + content checks only: fpc 1.34 vs 1.79 s, mixed 1.48 vs 2.09 s at T1).
- Compression memory at T4 varies ±5 % from run to run in both builds (`fpc -m4` 626/665 MB).
**After merging main `313a124` (2026-11-25).** The own group table (`FileGroupMatches`,
`FileGroupRank`) replaced the private copy of `arc.groups`, and the new detector (with the `-m`
level, `SolidLevel`) replaced the old one. With the new detector two rules were added (measured
on the three sets): a file whose first sample is text and has no compressed sample goes to text
below `-m6`; an extension with 8 or more files of one kind keeps one verdict when it covers 90 %
of the class bytes (big FPC `.ppu` units that look like text in places stay with the binaries).
Sizes against main `313a124` (its own copy of the old planner, same codecs), one run each:

| set | T | -m | main 313a124 | this branch | Δ |
|---|---|---|---|---|---|
| fpc | 1 | 2 | 29724688 | 29466260 | -0.87% |
| fpc | 4 | 2 | 31386298 | 31128376 | -0.82% |
| fpc | 1 | 5 | 24696924 | 24585327 | -0.45% |
| fpc | 4 | 5 | 25135559 | 24857388 | -1.11% |
| fpc | 1 | 9 | 22867148 | 22733997 | -0.58% |
| fpc | 4 | 9 | 22867148 | 22733997 | -0.58% |
| mixed | 1 | 2 | 178429880 | 177930391 | -0.28% |
| mixed | 4 | 2 | 183108771 | 182066162 | -0.57% |
| mixed | 1 | 5 | 167413161 | 167554801 | +0.08% |
| mixed | 4 | 5 | 173902238 | 167436888 | -3.72% |
| mixed | 1 | 9 | 166482756 | 165738921 | -0.45% |
| mixed | 4 | 9 | 166482756 | 165738921 | -0.45% |
| txt | 1 | 2 | 67783723 | 67196240 | -0.87% |
| txt | 4 | 2 | 67273773 | 66909458 | -0.54% |
| txt | 1 | 5 | 57415272 | 57491896 | +0.13% |
| txt | 4 | 5 | 57358551 | 57376071 | +0.03% |
| txt | 1 | 9 | 56615117 | 56371470 | -0.43% |
| txt | 4 | 9 | 56615117 | 56371470 | -0.43% |

Not won: `mixed -m5` T1 +0.08 %, `txt -m5` T1 +0.13 % and T4 +0.03 % (the text/binary choice
on a few files; other rules tried lost more elsewhere). The table above (against `e4e76fd`) is
from before the merge; the codec changes of `313a124` move every cell by up to ±2 %.

## Own policy layer: presets, file groups, canonical methods, data-type detection (2026-11-24)

The last FreeArc-derived "policy" code is gone: the port of `decode_method` and its textual
substitution table (`src/parc_presets_data.inc`, `arc.groups`), the port of `LimitAndCanonize`
(per-class `ShowCompressionMethod`, dictionary limiting, 32-bit adjustments), the port of
`detect_datatype` (`mmdet.cpp`) and the `parseMem64`-style helpers. They were replaced from their
interfaces and their observable output only (the FreeArc sources and the old unit bodies were not
read beyond the interface sections).

**Presets** (`src/parc_presets.pas`). A table of rows `name [levels] [$group] = chain [from K
threads: chain]`, where a level family is written with `N` for the digit (`Nbinary`, `exNt`,
`N`, `Nx`), the chain may name other rows of the same level (`Norep+exe+Nxb`), and the rows of a
preset in order are its file groups. A small resolver expands `-m` texts: alternatives by threads
(`(a|b)name`, `a|b|c`), `chain/$group=chain` overrides (a later one replaces and goes last, empty
removes), `bin/text` shorthand, `name:params` appending the params, `P$group` = that group of
preset P, unknown names kept for the encoder to reject. `--print-config` prints the rows.
Result: for all 493 well-formed `-m` texts of `tests/policy_methods.txt` with 1, 2, 3, 4 and 8
threads the chains are **identical** to the replaced code (2,465 lines). Different only for texts
the old code turned into nonsense (`5+delta`, `orep+5`, `5/`, `x/$bmp=2`, `5$text`...): now a
preset inside a longer chain contributes its default chain, `P$group` resolves, `bin/` works.

**File groups**. Own table: each group lists its masks (`*.ext`, globs on the base name such as
`readme.*`, `*.??_`, `*.ear?`), `<other>` marks where unmatched files sort. Literal extensions go
through a hash; `?` is one UTF-8 character. Membership (a file can match several groups, the
lowest one in the preset wins) and the sort order are those of before on the 43,000 names of the
corpus (only a file literally named like a group header, e.g. `$text`, sorts differently).

**Canonical methods and limits** (`src/parc_canon.pas`). Each stage is parsed with its codec's own
parser (`ParseLzmaEncParams`, `ParseOrepMethod`, `ParseLzpParams`, `ParseBwtParams`,
`ParseDictParams`, `ParseLz4EncParams`, `ParseTtaEncParams`, `PlzCanon`, `DispackBlockSize`) and
written back in one form (units, defaults omitted); windows/dictionaries/blocks are cut to the
block size + 1 % + 512 bytes, rounded to KB up to 4 MB and to MB above (lzma at least 32 KB,
lzp/bwt hash bits to the block); a 32-bit build keeps the lzma encoder within 2 GB. For all 343
preset chains at 11 block sizes (0 B … 5 GB) the stored text is **identical** to before, also
on linux32. Differences only where the old canonizer misread the codec's syntax (`lzma:24` took 24
as the dictionary, `fb64`, `d1m`, `mf=bt4`, `dict:b32m` and `lz4:b1m` were ignored, `h20` became
`h20b`): now the codec's own reading is stored. `CanonStageMem` (shrinking a stage for `-lc` and
the automatic memory limit) now uses each codec's memory model (`LzmaEncMemory` with dictionaries
m·2^k, `OrepFitWindow`, `PlzCanon`, lzp/dict/bwt/ppmd/4x4 estimates) instead of fixed fractions,
so it shrinks less for the same budget; `FitEncodeMem` still re-measures until the chain fits.

**Detector** (`src/parc_filetype.pas`). Answers per 64 KB chunk which chain family suits the bytes.
`$compressed`: order-0 entropy ≥ 7.62 bits and few byte pairs repeated within 256 bytes (99 %
agreement with the old detector on 5,826 corpus chunks). `$text`: below 7.6 bits, a linear score
of order-0 entropy, share of letters (and a step above 30 %), and on a 16 KB sample from the middle
order-1 entropy, how often the byte that followed the same 3 / 5 bytes last time comes again, and
greedy-LZ coverage; integer arithmetic only (fixed-point log2 by an integer algorithm), so every
platform gives the same answer (`tests/policy_cross.sh`). The weights were fitted (weighted
logistic regression) on 5,826 chunks of a 371 MB corpus sample against the real sizes of the
`-m5` text and binary chains, with the share sent to ppmd held at the old detector's.
Its `$text` volume (bytes sent to ppmd) equals the old one's; at the chunk level it ties
the old detector within ±0.2 % of size depending on the set (the old one, built for the same
question, is a strong baseline: the oracle is 0.9 % below both at `-m5`).

Detection speed (5,826 chunks of the 371 MB sample, 209 MB, 5 passes, one core): old
1.59–1.63 s, new 1.29–1.33 s (about 19 % faster; above 7.6 bits only the pair test runs).

Archives, old (`main` e4e76fd) vs new, best of 2, cores 32-39 (`hold` = another corpus sample,
1,330 files, 185 MB, not used for the fitting; `mixed` = the 371 MB sample the weights were
fitted on). Sizes in bytes, times in s, memory = peak RSS in MB. Times at T4 below ~3 s vary
±10 % between runs on this shared machine (the same cells swapped sign between two series).

| set | T | level | size old → new | compress s | decompress s | compress MB | decompress MB |
|---|---|---|---|---|---|---|---|
| hold | 1 | -m1 | 101787223 → 101787223 (identical) | 2.41 → 2.48 | 0.75 → 0.77 | 175 → 173 | 115 → 116 |
| hold | 1 | -m2 | 94092319 → 93907792 (−0.20 %) | 8.14 → 8.13 | 1.84 → 1.85 | 317 → 318 | 206 → 210 |
| hold | 1 | -m3 | 91013856 → 90745368 (−0.29 %) | 20.20 → 20.09 | 5.18 → 5.12 | 346 → 339 | 210 → 210 |
| hold | 1 | -m4 | 88630031 → 88390166 (−0.27 %) | 36.44 → 33.77 | 5.88 → 5.85 | 315 → 307 | 210 → 210 |
| hold | 1 | -m5 | 87644540 → 87523547 (−0.14 %) | 45.42 → 43.35 | 6.44 → 6.55 | 1162 → 1163 | 222 → 234 |
| hold | 1 | -m9 | 87164750 → 87130285 (−0.04 %) | 68.29 → 66.02 | 7.27 → 7.42 | 1560 → 1551 | 350 → 348 |
| hold | 1 | -mx | 87164750 → 87130285 (−0.04 %) | 68.83 → 65.97 | 7.37 → 7.44 | 1562 → 1552 | 351 → 346 |
| hold | 4 | -m1 | 102456171 → 102456171 (identical) | 0.92 → 0.88 | 0.32 → 0.33 | 289 → 277 | 238 → 239 |
| hold | 4 | -m2 | 98026944 → 97935987 (−0.09 %) | 2.03 → 2.04 | 0.55 → 0.64 | 387 → 441 | 258 → 268 |
| hold | 4 | -m3 | 89604598 → 89085662 (−0.58 %) | 8.06 → 7.86 | 1.79 → 1.81 | 457 → 471 | 273 → 290 |
| hold | 4 | -m4 | 88874885 → 88533673 (−0.38 %) | 11.67 → 11.51 | 1.78 → 2.23 | 489 → 502 | 298 → 283 |
| hold | 4 | -m5 | 87636484 → 87571456 (−0.07 %) | 15.25 → 14.64 | 2.50 → 2.28 | 1150 → 1137 | 389 → 439 |
| hold | 4 | -m9 | 87164750 → 87130285 (−0.04 %) | 38.27 → 36.42 | 4.38 → 4.35 | 1665 → 1654 | 547 → 545 |
| hold | 4 | -mx | 87164750 → 87130285 (−0.04 %) | 38.26 → 36.72 | 4.40 → 4.45 | 1660 → 1655 | 557 → 545 |
| mixed | 4 | -m2 | 195387543 → 195927564 (+0.28 %) | 4.32 → 4.33 | 1.09 → 1.03 | 497 → 499 | 320 → 354 |
| mixed | 4 | -m3 | 180669163 → 180805156 (+0.08 %) | 15.75 → 15.56 | 2.67 → 2.65 | 536 → 517 | 366 → 363 |
| mixed | 4 | -m5 | 178213620 → 178463020 (+0.14 %) | 26.40 → 26.24 | 4.47 → 4.37 | 1456 → 1477 | 575 → 524 |

Levels without content detection (`-m1`, explicit methods) give byte-identical archives. With
the old detector in place, the new presets, groups and canonical text gave byte-identical
archives at 48 level/thread combinations (`-m4`…`-m9`, `-mx`, `-mxx`, `-m1x`…`-m9x`, `-mex1`…
`-mex9`, `-m1d`/`5d`/`9d`, `-m2t`/`5t`, `-m3xt`; T1 and T4). The differences above are the
detector's alone: about 3–6 % of the bytes change group (both ways), so the effect per set is
±0.3 % in size and mostly noise in time; memory moves with the block layout (e.g. hold `-m5`
T4: the text block is 15.6 MB instead of 14.1 MB, i.e. three 7 MB ppmd jobs decoded at once
instead of two: +50 MB decode RSS).

**Remaining gaps.** The detector does not beat the old one everywhere: `mixed` (its own fitting
set) is +0.08…0.28 % at T4, `hold` −0.04…−0.58 %. A file-level evaluation (each file compressed
alone with the `-m5` text and binary chains) shows the old detector within 0.2 % of the best
linear/tree models of these statistics, and both 0.9 % above the oracle: a better answer needs
better estimates of the two coders (tried: a small PPM and a greedy-LZ cost estimate, too slow
or not better), or a level-aware bias (`TEXT_LEVEL_BIAS`, wired but all zero: at `-m2` a bwt-vs-plz
choice would gain ~0.2 % at 1.3x the bwt volume). Decode memory at hold `-m5` T4 (+13 %) and
`-m2` T4 compression memory (+14 %) are layout effects of that grouping.

## LZMA encoder without FreeArc code (2026-11-23)

The LZMA encoder (`src/parc_lzmaenc.pas`) was the LZMA SDK 26.03 (public domain) plus pieces
from FreeArc 0.67: the `ht4` hash-table match finder (single and multi-thread match lists), the
default-cycles (`mc`) formula, the `:fast` parser additions and the method-string parser
(`parse_LZMA`). Those were removed **without reading their bodies** and replaced; everything
else is the SDK. The stream is unchanged (standard LZMA1, decoder untouched); the new pieces are
in `formato/FORMATO-PARC.md` §6.11:

- **`ht4`: own row finder** (`src/parc_lzmarf.inc`, instantiated per row shape with macros): a
  64-bit multiplicative hash picks a cache-aligned row; the row is a ring of the newest
  positions with a few hash bits as tags, compared all at once in a 64-bit word (SWAR) so only
  tag hits read the window; search stops at the first position out of the window. Shapes:
  32 B × 7 entries / 64 B × 14 (4-bit tags, 32-bit positions) for the optimal parser, 32 B × 6
  (8-bit tags) for `:fast`, and for dictionaries up to 16 MB (the 4x4 blocks of `-m3`)
  16 B × 4 / 32 B × 8 with 6-bit tags and **24-bit positions** (4 bytes per entry: the
  position modulo 2^24, every candidate is verified and the distance bounded by the dictionary,
  so the stream is always valid). Row memory: 3/4 of the dictionary or input (all of it for the
  24-bit shapes and for dictionaries up to 32 MB), `h<size>` overrides. `mc` = candidates verified (default 4 + fb/8).
- **Multi-thread `ht4`** reuses the SDK's LzFindMt pipeline: the BT thread runs the row
  search from length 3 and the LZ thread keeps the pairs longer than its hash2/hash3 matches,
  exactly as for `bt4`, so **`ht4` gives the same stream with 1, 2 or 3 threads** (FreeArc's
  multi-thread list made it depend on N).
- **`:fast` parser**: the SDK's `GetOptimumFast` with own measured thresholds (len-3 matches at
  ≥ 2 KB and len-4 at ≥ 64 KB become literals, `ChangePair` at 32× instead of 128×, a rep of L
  beats a match of L + 4 at ≥ 16 KB).
- `mc` = 0: bt 16 + fb/2, hc4 half of it (the SDK's `LzmaEncProps_Normalize`; hc4 was
  16 + fb/4), ht4 4 + fb/8. Method-string parser rewritten from the documented syntax (same
  strings accepted; `h` is now meaningful).
- The window keeps 1/4 of slack instead of the SDK's 1/2 (less memory when the input is larger
  than the dictionary; the block moves twice as often, ~1 ms per MB moved).

Tests: `tests/lzma_enc.sh` (test_lzmaenc full: round trips, LzmaEncodeMem, invalid parameters,
thread budget, multi-thread == one thread for bt4 and every ht4 shape also with normalization;
liblzma decodes the dumped streams; assembler == `-dPARC_NOASM`; round trips through `parc` for
every shape, same archive twice and with 1/4 threads; damaged archives fail cleanly) and
`tests/lzma_cross.sh` (same streams on linux64, linux32, linuxarm64/QEMU, win64, win32/Wine).

**Measurements** (old = main e4e76fd, new = this branch c749eac; old and new alternate, best of 3
for times, highest of 3 for memory; all runs pinned to cores 0-11 of the 2.6 GHz Xeon; times in
s wall, memory = peak RSS in MB, `t` for decompression; sets copied from the corpus:
`text` = 150 text files (29 MB tar), `bin` = 46 exe/dll/elf (47 MB tar), `mixed` = documents,
images, audio, fonts, music and some of the other two (89 MB tar); raw data in
`/mnt/IA_LAB/agentes/PArc/lzma3/final.txt` and `final3.txt`). The presets that only use `bt4`
(`-m5`…`-m9`, `-m5x`…`-m9x`, `lzma:96m:normal:32:bt4:mc8:lc4:pb1`, `lzma:254m:max`) write
**identical bytes**; their times stay within ±3 % (noise) and memory within ±1 %. The rows that
use `ht4` or the `:fast` parser:

| method | T | set | size old | size new | Δ | comp s old/new | comp MB old/new | dec s old/new | dec MB old/new |
|---|---:|---|---:|---:|---:|---:|---:|---:|---:|
| -m4x | 1 | text | 3,933,272 | 3,929,406 | -0.098 % | 3.85 / 3.74 | 59 / 72 | 0.35 / 0.38 | 42 / 42 |
| -m4x | 1 | bin | 21,636,633 | 21,642,669 | +0.028 % | 9.87 / 9.68 | 94 / 97 | 1.21 / 1.24 | 61 / 61 |
| -m4x | 1 | mixed | 45,422,143 | 45,426,919 | +0.011 % | 22.00 / 19.50 | 164 / 166 | 2.49 / 2.58 | 101 / 100 |
| -m4x | 4 | text | 3,985,540 | 3,983,776 | -0.044 % | 3.61 / 3.65 | 142 / 143 | 0.35 / 0.33 | 46 / 46 |
| -m4x | 4 | bin | 22,664,962 | 22,671,586 | +0.029 % | 5.36 / 5.26 | 201 / 202 | 0.77 / 0.78 | 95 / 94 |
| -m4x | 4 | mixed | 46,567,848 | 46,568,379 | +0.001 % | 5.64 / 5.88 | 349 / 350 | 1.01 / 0.99 | 179 / 179 |
| -m4 | 1 | text | 3,906,213 | 3,901,763 | -0.114 % | 3.67 / 3.81 | 80 / 93 | 0.39 / 0.37 | 70 / 70 |
| -m4 | 1 | bin | 21,383,000 | 21,406,966 | +0.112 % | 9.14 / 8.76 | 133 / 136 | 1.27 / 1.24 | 108 / 108 |
| -m4 | 1 | mixed | 45,328,164 | 45,330,224 | +0.005 % | 17.64 / 17.39 | 249 / 254 | 2.41 / 2.36 | 187 / 187 |
| -m4 | 4 | text | 3,838,737 | 3,837,668 | -0.028 % | 3.72 / 3.87 | 95 / 96 | 0.35 / 0.35 | 67 / 67 |
| -m4 | 4 | bin | 21,762,244 | 21,766,719 | +0.021 % | 5.25 / 5.32 | 173 / 175 | 0.80 / 0.81 | 117 / 118 |
| -m4 | 4 | mixed | 45,380,556 | 45,386,985 | +0.014 % | 5.96 / 5.90 | 342 / 344 | 1.10 / 1.09 | 218 / 217 |
| -m3 | 1 | text | 4,220,082 | 4,209,289 | -0.256 % | 1.62 / 1.57 | 89 / 87 | 0.35 / 0.35 | 70 / 70 |
| -m3 | 1 | bin | 21,819,778 | 21,853,378 | +0.154 % | 5.09 / 4.24 | 151 / 137 | 1.21 / 1.20 | 108 / 108 |
| -m3 | 1 | mixed | 46,372,551 | 46,329,157 | -0.094 % | 11.26 / 8.22 | 235 / 252 | 2.44 / 2.43 | 186 / 186 |
| -m3 | 4 | text | 3,956,705 | 3,953,881 | -0.071 % | 2.45 / 2.57 | 110 / 110 | 0.29 / 0.29 | 67 / 67 |
| -m3 | 4 | bin | 21,757,833 | 21,758,239 | +0.002 % | 3.24 / 3.43 | 173 / 170 | 0.64 / 0.66 | 117 / 118 |
| -m3 | 4 | mixed | 45,568,177 | 45,565,997 | -0.005 % | 4.87 / 5.17 | 314 / 320 | 0.82 / 0.84 | 219 / 219 |
| -m3x | 1 | text | 4,247,505 | 4,238,131 | -0.221 % | 1.66 / 1.65 | 69 / 65 | 0.34 / 0.34 | 44 / 46 |
| -m3x | 1 | bin | 22,118,020 | 22,112,693 | -0.024 % | 5.41 / 4.50 | 110 / 98 | 1.21 / 1.20 | 62 / 61 |
| -m3x | 1 | mixed | 46,484,155 | 46,445,925 | -0.082 % | 11.61 / 8.71 | 150 / 168 | 2.43 / 2.44 | 102 / 100 |
| -m3x | 4 | text | 4,195,488 | 4,192,552 | -0.070 % | 2.32 / 2.48 | 115 / 117 | 0.25 / 0.25 | 47 / 48 |
| -m3x | 4 | bin | 23,934,243 | 23,935,249 | +0.004 % | 3.23 / 3.37 | 197 / 198 | 0.60 / 0.59 | 97 / 97 |
| -m3x | 4 | mixed | 47,112,614 | 47,116,033 | +0.007 % | 4.89 / 5.06 | 312 / 314 | 0.77 / 0.80 | 162 / 162 |
| `lzma:96m:normal:16:mc8:lc4` | 1 | text | 3,928,562 | 3,925,005 | -0.091 % | 3.45 / 3.39 | 49 / 63 | 0.30 / 0.30 | 33 / 33 |
| `lzma:96m:normal:16:mc8:lc4` | 1 | bin | 21,705,595 | 21,700,533 | -0.023 % | 8.48 / 7.90 | 85 / 88 | 1.11 / 1.10 | 52 / 52 |
| `lzma:96m:normal:16:mc8:lc4` | 1 | mixed | 45,995,675 | 46,000,476 | +0.010 % | 19.98 / 17.53 | 155 / 156 | 2.38 / 2.34 | 91 / 91 |
| `lzma:96m:normal:16:mc8:lc4` | 4 | text | 3,914,082 | 3,925,005 | +0.279 % | 2.72 / 2.93 | 90 / 104 | 0.32 / 0.31 | 33 / 33 |
| `lzma:96m:normal:16:mc8:lc4` | 4 | bin | 21,688,255 | 21,700,533 | +0.057 % | 5.81 / 5.96 | 157 / 161 | 1.11 / 1.09 | 52 / 52 |
| `lzma:96m:normal:16:mc8:lc4` | 4 | mixed | 45,980,192 | 46,000,476 | +0.044 % | 11.77 / 12.38 | 229 / 229 | 2.32 / 2.29 | 91 / 91 |
| `4x4:lzma:24mb:normal:20:mc6:lc5:pb1` | 1 | text | 3,977,052 | 3,976,013 | -0.026 % | 3.96 / 3.98 | 110 / 110 | 0.33 / 0.33 | 36 / 36 |
| `4x4:lzma:24mb:normal:20:mc6:lc5:pb1` | 1 | bin | 23,001,176 | 23,007,266 | +0.026 % | 8.71 / 8.67 | 131 / 131 | 1.25 / 1.23 | 82 / 82 |
| `4x4:lzma:24mb:normal:20:mc6:lc5:pb1` | 1 | mixed | 47,123,615 | 47,134,140 | +0.022 % | 15.36 / 15.32 | 135 / 136 | 2.34 / 2.46 | 126 / 126 |
| `4x4:lzma:24mb:normal:20:mc6:lc5:pb1` | 4 | text | 3,977,052 | 3,976,013 | -0.026 % | 3.13 / 3.19 | 135 / 135 | 0.27 / 0.27 | 39 / 40 |
| `4x4:lzma:24mb:normal:20:mc6:lc5:pb1` | 4 | bin | 22,997,647 | 23,004,779 | +0.031 % | 4.31 / 4.46 | 195 / 194 | 0.66 / 0.65 | 94 / 94 |
| `4x4:lzma:24mb:normal:20:mc6:lc5:pb1` | 4 | mixed | 47,123,615 | 47,134,140 | +0.022 % | 4.97 / 5.03 | 329 / 330 | 0.85 / 0.84 | 179 / 179 |
| `4x4:lzma:16mb:normal:16:mc4:lc4` | 1 | text | 4,189,016 | 4,188,609 | -0.010 % | 3.32 / 3.55 | 79 / 79 | 0.34 / 0.32 | 38 / 37 |
| `4x4:lzma:16mb:normal:16:mc4:lc4` | 1 | bin | 24,234,845 | 24,237,450 | +0.011 % | 7.90 / 8.55 | 97 / 98 | 1.32 / 1.36 | 79 / 79 |
| `4x4:lzma:16mb:normal:16:mc4:lc4` | 1 | mixed | 47,752,631 | 47,752,384 | -0.001 % | 13.72 / 14.24 | 99 / 100 | 2.45 / 2.44 | 91 / 91 |
| `4x4:lzma:16mb:normal:16:mc4:lc4` | 4 | text | 4,189,016 | 4,188,609 | -0.010 % | 2.13 / 2.21 | 105 / 106 | 0.22 / 0.21 | 40 / 40 |
| `4x4:lzma:16mb:normal:16:mc4:lc4` | 4 | bin | 24,376,057 | 24,379,201 | +0.013 % | 3.11 / 3.24 | 188 / 190 | 0.57 / 0.58 | 97 / 97 |
| `4x4:lzma:16mb:normal:16:mc4:lc4` | 4 | mixed | 47,752,631 | 47,752,384 | -0.001 % | 4.76 / 5.00 | 300 / 302 | 0.80 / 0.82 | 162 / 160 |
| `lzma:96m:fast:32:mc6:lc4` | 1 | text | 4,246,687 | 4,237,658 | -0.213 % | 1.41 / 1.33 | 57 / 57 | 0.28 / 0.30 | 33 / 33 |
| `lzma:96m:fast:32:mc6:lc4` | 1 | bin | 22,167,558 | 22,157,548 | -0.045 % | 4.84 / 3.89 | 100 / 88 | 1.12 / 1.10 | 52 / 52 |
| `lzma:96m:fast:32:mc6:lc4` | 1 | mixed | 47,079,766 | 47,051,200 | -0.061 % | 11.13 / 7.77 | 140 / 158 | 2.30 / 2.32 | 91 / 91 |
| `lzma:96m:fast:32:mc6:lc4` | 4 | text | 4,246,687 | 4,237,658 | -0.213 % | 1.42 / 1.33 | 59 / 57 | 0.28 / 0.31 | 33 / 33 |
| `lzma:96m:fast:32:mc6:lc4` | 4 | bin | 22,167,558 | 22,157,548 | -0.045 % | 4.92 / 3.74 | 101 / 88 | 1.10 / 1.09 | 52 / 52 |
| `lzma:96m:fast:32:mc6:lc4` | 4 | mixed | 47,079,766 | 47,051,200 | -0.061 % | 10.35 / 7.80 | 140 / 160 | 2.26 / 2.25 | 91 / 91 |


Remaining gaps (why):
- `-m3` T1 `bin` +0.15 % and `-m4` T1 `bin` +0.11 %: on exe-filtered data the row table (3/4 of
  the input, 4.6–5.3 bytes per entry) keeps fewer positions than FreeArc's 4-byte entries; with
  the full input as budget `-m3` wins (−0.05 %) but memory goes over main on larger inputs.
- Memory, T1: rows are sized from the input (3/4, or all of it up to 32 MB) while main rounded
  its row count down to a power of two per `mc`, so cells land either side: `-m3` T1 `mixed`
  +17 MB, `-m4` T1 `text` +13 MB, `-m4x` T1 `text` +13 MB; `-m3` T1 `bin` −14 MB, `-m3x` T1 `bin`
  −12 MB. A power-of-two rule was measured too: it matched main's memory on `-m4` but lost
  0.3–0.4 % on `bin`.
- Time, T4 `-m3`/`-m3x` (4x4 of 16 MB, `mc4`): +4–6 %. Same instruction count as main
  (callgrind), ~5 % more D1/LL misses (cachegrind); not found.
- `lzma:96m:normal:16:mc8` at T4 (2 match-finder threads): +0.04…+0.28 % because main's 2-thread
  match list differed from its 1-thread list (and was smaller); the new one is the same as one
  thread (and as main's T1 it wins or ties).
- `4x4:lzma:24mb` (`ex4binary`, `-m4` T4): +0.02–0.03 % on `bin`/`mixed`.
- Everything else ties or wins; `:fast` (`-m3` T1) is 20–30 % faster.

## Verified platforms (0.0.2)

| platform | binary | tests |
|---|---|---|
| Linux x64 | `parc` | full suite: CLI, stdio, volumes, RS, encryption, dispack, SREP, BCJ, Tornado, crypto vectors, fixes, LZMA and fuzz |
| Windows 10 x64 | win64 | `a/l/t/x`, `u/f/d`, `-p`, `-rr`, `-v`, UTF-8 names and an archive created on Linux |
| Windows 10 x64 (WOW64) | win32 | same basic tests and a cross-checked archive on Linux |
| Windows 7 SP1 x64 | win32 and win64 | create/test/extract, encryption and Linux ↔ Windows cross-check |
| Linux ↔ Windows | both | `.parc` round-trip compared byte by byte with `diff` |
| Windows (final presets) | win32/win64 | Wine 10.0 smoke: `-m2`, `-m3`, `-mx`, `-mxx`, create/test/extract and `diff` |

SREP with the 32-bit binary was verified under Wine and with an archive cross-checked on Linux
(the rest of the Windows tests ran in the real VMs).

## Tests

```sh
./build.sh linux64
bash tests/cli.sh tests/cli_options.sh tests/cli_commands.sh
bash tests/stdio.sh tests/volumes.sh
bash tests/container.sh tests/recovery.sh tests/container_cross.sh   # container format 2, parc-rr1, cross-platform bytes
bash tests/parc_crypt.sh tests/cm.sh tests/bwt.sh tests/bcj2.sh
bash tests/dispack.sh tests/srep.sh tests/bcj.sh
bash tests/run_tornado_tests.sh tests/crypto_vectors.sh tests/crc.sh tests/extract_parallel.sh
bash tests/run_lzma_tests.py build/tests/test_lzma
# decodificador LZMA actual vs copia congelada de 0.0.2 (streams válidos, truncados y dañados)
fpc -O2 -Fusrc -Futests/lzma_ref -FUbuild/tests/units -FEbuild/tests tests/test_lzma_diff.lpr
build/tests/test_lzma_diff 2000
sudo bash tests/fixes.sh          # patterns, links, full disk, FAT32
python3 tests/fuzz.py build/linux64/parc 100 build/linux64/parc
python3 tests/thread_budget.py    # PARC_THREADS=N: <= N hilos trabajando (muestrea /proc)
bash tests/determinism.sh         # mismo N => mismo archivo (todos los niveles, N=1/2/4/8)
bash tests/ppmd.sh                # PPMd: ida y vuelta, streams dañados y bit a bit contra el LZMA SDK ($PPMD_SDK)
bash tests/ppmd_asm.sh            # PPMd: ensamblador == Pascal (-dPARC_NOASM)
bash tests/orep.sh                # OREP: etapas, parámetros, 1..8 hilos, C == Pascal (-dOREP_NO_NATIVE), dañados
bash tests/plz.sh                 # plz: niveles, ventanas, streaming == memoria, asm == Pascal, dañados
bash tests/4x4.sh                 # 4x4: inner plz/lz4/lzma/ppmd, 1/4/8 hilos, ruido guardado, dañados
bash tests/plz_cross.sh           # plz: mismos bytes en linux64/linux32/linuxarm64 (QEMU)/win64/win32 (Wine)
bash tests/delta.sh               # delta: tablas sintéticas de cada formato, trozos al azar, asm == Pascal, dañados
bash tests/lzp.sh                 # lzp: parámetros de los presets y extremos, trozos al azar, dañados
bash tests/dict.sh                # dict: perfiles por back end, extremos, trozos al azar, dañados, presets
bash tests/filters_cross.sh       # delta/lzp/dispack/bwt/dict: mismos bytes en linux64/linux32/linuxarm64/win64/win32
bash tests/mmtta.sh               # tta/mm: detección, ida y vuelta en todos los niveles, trozos al azar, C con y sin SIMD, dañados, presets
bash tests/mmtta_cross.sh         # tta/mm: mismos bytes en linux64/linux32/linuxarm64 (QEMU)/win64/win32 (Wine)
bash tests/cm_cross.sh            # cm: mismos bytes en linux64 (SSE2 y C)/linux32/linuxarm64 (NEON)/win64/win32
bash tests/policy.sh              # presets, grupos, métodos canónicos, detector, tamaños de memoria (igual que el código reemplazado)
bash tests/policy_cross.sh        # detector/presets/grupos: misma respuesta en linux64/linux32/linuxarm64/win64/win32

bash tests/lzma_enc.sh            # codificador LZMA: test_lzmaenc, liblzma, asm == Pascal, formas de ht4 por parc, dañados
bash tests/lzma_cross.sh          # codificador LZMA: mismos streams en linux64/linux32/linuxarm64 (QEMU)/win64/win32
# plz_bench: cualquier método en memoria por las cadenas (tamaño, CPU y pared)
fpc -O3 -Fusrc -Fobuild/linux64/units -Flbuild/linux64/units -FUbuild/tests/units -FEbuild/tests tests/plz_bench.lpr
# liberar/reusar un trabajo del pool apenas termina (ventana ampliada con -dPARC_RACE_TEST)
fpc -O2 -dPARC_RACE_TEST -Fusrc -FUbuild/tests/race -FEbuild/tests tests/test_jobfree.lpr
PARC_THREADS=4 build/tests/test_jobfree
```

## Known limitations

- `.arc` is neither read nor written (by design; use FreeArc-ex).
- `srep` (OSREP -m6) keeps the whole solid block, its output and its index in memory while
  compressing (about 2.1 times the block); the decoder the stream and the output.
- FreeArc external compressors (precomp, ECM, JPG, PPMonstr, Durilca, CCM, etc.): out of
  scope.

## Possible next steps

1. Container: reclaiming the dead index of appended archives without a full rewrite; optional
   sections for a stronger per-file hash, hard links, ACLs/xattrs (FORMATO-PARC.md §5c).

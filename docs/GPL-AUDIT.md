# GPL audit: FreeArc-derived code outside the codecs (2026-11-23)

Purpose: list what is still derived from FreeArc 0.67 (Bulat Ziganshin, GPL) in the parts of
`src/` that are **not** codecs, so it can be rewritten before PArc moves to MIT. Sources used:
source comments ("como FreeArc", "port de", names of FreeArc `.hs`/`.cpp` files), `git log`, and
the structure of each unit. Line numbers are at commit `e4e76fd`.

Confidence: **high** = the code says it ports a named FreeArc function/file, or reproduces its
structure step by step; **medium** = same behaviour and same decomposition, written in Pascal
without the original at hand, or implemented from FreeArc's format description; **low** =
only the observable behaviour (CLI semantics, messages) is FreeArc's, the code is ours.

Only "high" and "medium" need a rewrite. Copying observable behaviour (option syntax, defaults,
which files go together) is fine; porting the code is not.

## 1. Inventory

| file:lines | what | origin | confidence | action |
|---|---|---|---|---|
| `src/parc_filelist.pas:1-1470` (whole unit) | file sort "gerpn", `reorder`, `find_type`, `splitFileTypes`/`check`/`bestType`/`chooseType`, `splitToSolidBlocks`, `splitBy`/`splitLenMin`/`splitLenMax`/`solidBlockLen`, `parseSolidOption`, `typeByCompressor`, `VeryFast?` | step-by-step port of `ArhiveFileList.hs`, `Cmdline.hs` (`parseSolidOption`, `find_type`, `clevel`), `Compression.hs` (`typeByCompressor`), `Utils.hs` (`match`, `merge`), `UTF8Z.hs` (`comparePS`) | high | **removed**: replaced by own `parc_solid.pas` (2026-11-23) |
| `src/parc.lpr:1118-1153` `GroupNewEntries` | calls the above | glue | low | rewritten over `parc_solid` |
| `src/parc.lpr:1160-1304` `PlanUpdate` | `join_lists` + merge by the gerpn key + `splitToSolidBlocks` keeping whole old blocks | port of the update path of `ArhiveFileList.hs`/`Utils.hs merge` | high | **rewritten** (own plan: copy whole blocks, rewrite broken ones in place, new files in new blocks) |
| `src/parc_encoders.pas:44-500` `T4x4EncStage`/`T4x4EncJob` | 4x4 encoder: per-block `[Int32 OutSize][U32 InSize]` records, version word 0, `order0_compression_ratio` skip, block size rule | port of `_4x4MTCompressor` (`Compression/4x4/C_4x4.cpp`) and its stream format | high | **removed**: own `parc_4x4.pas`, own stream (FORMATO-PARC §6.12) |
| `src/parc_encoders.pas:552-690` `Parse4x4`, `Balance4x4`, `Adaptive4x4Block`, `Has4x4BlockParam` | 4x4 parameters (`b`, `t`, `r`, inner method) | `parse_4x4` of `C_4x4.cpp` (parameter syntax) + own balancing | medium (syntax) / low (balancing is ours) | parameters kept (observable), code rewritten with the stage |
| `src/parc_methods.pas:210-400` `Inner4x4Method`, `T4x4Stage`, `T4x4Job` | 4x4 decoder | port of the `C_4x4.cpp` reader/format | high | **removed**: own `parc_4x4.pas`, own stream (FORMATO-PARC §6.12) |
| `src/parc_parallel.pas:21-25, 126-160, 794-941` `TParallelBlockStage` | ordered parallel block decoding | "como el MTCompressor de FreeArc" (idea: decode blocks in a pool, deliver in order); the pool, budget and job ring are our own code (git: 0bbbbbd, eb2f7d7, 45f1ddf, written for PArc) | low | comment reworded; nothing to port |
| `src/parc_parallel.pas:1-20, 160-790` budget, `TJobPool` | thread budget, pools | own (PArc) | none | — |
| `src/parc_encoders.pas:85-125, 689-1125` (non-4x4) | chain builder, memory estimates, `FitEncodeMem`, `LimitMethodToSize`, srep/bcj/orep stages | own code; *behaviour* of FreeArc's `SetDictionary`/`limit_compression_memory` (comments at :90, :101) | low | keep; reword comments |
| `src/parc_encoders.pas:961-1030` `TSrepEncStage` | 1-byte srep header (`1` = srep stream, `0` = stored) | FreeArc's SREP framing | medium | **done** (2026-11-26): the stage moved to the own `parc_osrep.pas` with the SREP codec rewrite; the block is now an OSREP v7 stream (MIT) behind PArc's own flag byte (FORMATO-PARC §6.13) |
| `src/parc_archive.pas:1-492` | reader of the container: end descriptor, FOOTER, DIR_BLOCK columns, signature `ArC\x01` | written from FreeArc's *format description* ("el formato base de FreeArc", FreeArc-ex doc §3/§5/§6); code is ours | medium (format), low (code) | **done** (2026-11-26): own container, format 2 (FORMATO-PARC §1-§4): 16-byte head, data blocks in runs, index = header + payload of typed sections (archive, blocks with a method table, front-coded directory names, kinds, fixed-width/LEB128 columns chosen by trial, times, attributes, links, comment, -rr spec), 24-byte end locator, backward scan for the index; written without FreeArc's documents or code |
| `src/parc_writer.pas:114-150, 336-470` | local descriptor, DIR_BLOCK, FOOTER serialization; `enumDirectories` order (:380); "provisional footer first" like `ArcvProcessRead.hs` (:1235) | same format description; the directory-numbering and provisional-footer steps follow the `.hs` structure | medium | **done** (2026-11-26): `BuildIndex`/`WriteIndex`, head and locator; no descriptors, no footer (provisional or final); the recovery record goes after the locator |
| `src/parc_writer.pas:150-200` | recovery record = two storing `RECOVERY_BLOCK`s | layout of `ArcRecover.hs` | medium | **done** (2026-11-26): replaced by `WriteRecoveryRecord` (own layout, below) |
| `src/parc_recovery.pas:198-240, 241-400` | writer "espejo de ArcRecover.hs:104-181", `parseNumber` (`Utils.hs`), `-rr` spec parsing "como ArcRecover.hs (writeRecoveryBlocks)" | port of the recovery-record writer structure; the RS math (`parc_rs`, `parc-rs1`) is ours | high (198-240 writer, 274-330 spec) / none (RS) | **done** (2026-11-26): unit rewritten without reading those bodies: own record `parc-rr1` (FORMATO-PARC §5: descriptor at both ends, two stripe CRC tables, 16-bit sector checks with per-stripe CRC-32 verification, parity on `parc_rs`), own `-rr` parser written from the grammar in USO.md, own sizing rule, own repair (rebuilds the record too: byte-identical output) |
| `src/parc_bytes.pas:1-255` | VInt (shortest form, 0xFF+8 bytes from 2^56, `ByteStream.hs`), CStr, U32 readers/writers | FreeArc's primitive encoding (`ByteStream.hs`), code ours | medium (format) | **done** (2026-11-26): VInt and CStr removed; LEB128 `Uv`, zigzag `Sv`, fixed-width big-endian `UBE`, length-prefixed `Str`, `ZStr` only in name columns |
| `src/parc_lzma.pas:1-10` | LZMA raw stream "como lzma_decompress2 de FreeArc" (end marker framing) | decoder from LzmaSpec (public domain); only the framing convention is FreeArc's | low | — |
| `src/parc.lpr:628-700` `CollectEntries.Walk` | directory walk order "como findFiles_FileInfo" | behaviour (order) | low | keep |
| `src/parc.lpr:1003-1022` `ResolveRecovery` | `-rr` defaults "como ArcRecover.hs" | behaviour | low | keep |
| `src/parc.lpr:1023-1110` `-s` default, `-mc` (`Cmdline.hs`, "implementación propia") | option semantics | behaviour | low | keep |
| `src/parc.lpr:1416-1560, 2064, 2226-2400` | CmdModify, password options "como Cmdline.hs" | behaviour | low | keep |
| `src/parc_select.pas:1-368` | -n/-x/-sm/-sl/-ta/-tb/-ap/@list "al estilo de FreeArc 0.67, Options.hs; implementación propia" | behaviour | low | keep |
| `src/parc_extract.pas:47-110` | wildcards "estilo FreeArc", `*.*` matches names without dot | behaviour | low | keep |
| `src/parc_console.pas:28-40` | output format (thousand separators, timing line) | behaviour | low | keep |
| `src/parc_volume.pas`, `parc_stream.pas`, `parc_outstream.pas`, `parc_progress.pas`, `parc_strmap.pas`, `parc_os.pas`, `parc_crc.pas`, `parc_rs.pas`, `parc_crypt.pas`, `parc_aes.pas`, `parc_chacha.pas`, `parc_blake2.pas` | — | own code / specs | none | — |

Codecs and policy (outside this audit, listed for completeness): **Done** (2026-11-27, branch of
the dict round 4): `parc_dictenc.pas` (Dict encoder port) was deleted and `parc_dict.pas` is
PArc's own dictionary preprocessor (stream v3, FORMATO-PARC §6.14; results and the cells it does
not win in ESTADO.md). **Done** (2026-11-26): `parc_srep.pas` (SREP 3.93 port) was deleted;
`srep` is now OSREP -m6 (MIT, vendored in `src/osrep/`, glue in `parc_osrep.pas`, FORMATO-PARC
§6.13). **Done** (main `313a124`): the LZMA encoder without FreeArc's `fast` additions (`parc_lzmaenc.pas`, own `ht4`
row finder and parser, FORMATO-PARC §6.11); the policy layer — own preset and file group tables
and resolver (`parc_presets.pas`; `parc_presets_data.inc`, FreeArc's `arc.ini`/`arc.groups` text,
deleted), own canonical methods and limits (`parc_canon.pas`), own data-type detector
(`parc_filetype.pas`) and own `ParseMemSize`-style helpers (`parc_bytes`/`parc_methods`).

## 2. Rewritten in this round (details and measurements in ESTADO.md)

- `parc_filelist.pas` → removed (done); replaced by `parc_solid.pas` (own design, documented in
  `ESTADO.md` "Solid planning"): same CLI semantics for `-s…`, `-ds`-like ordering by type and
  extension, own twin clustering, own content typing, own block splitting and update planning.
- `PlanUpdate` in `parc.lpr` → own plan over `parc_solid` (done).
- 4x4 → own stream format (`FORMATO-PARC.md` §6.12) and own encoder/decoder (`parc_4x4.pas`): done.

(See ESTADO.md for what landed and the measurements.)

## 3. When the last piece is gone

- **Container format** (`parc_archive`, `parc_writer`, `parc_bytes`, recovery layout): **done**
  (2026-11-26, container format 2 and record `parc-rr1`; FORMATO-PARC §1-§5). Archives of PArc
  0.0.5 and earlier are rejected ("old PArc format"). What still resembles FreeArc, all
  *observable behaviour or generic technique*, none of it code (confidence low, keep):
  - the index stores the directory as a table of parent directories plus a base name and a
    directory number per entry, column by column (FreeArc's `DIR_BLOCK` does too; so do many
    formats). Ours is front-coded, with the number absolute or delta-coded by trial, and the
    columns differ (kinds only for entries without data, no CRC for empty files, fixed-width
    big-endian or LEB128 sizes/times chosen by trial);
  - data blocks have no local header and are described only by the index (also 7z's choice);
  - entries without data (directories, links) come first, like FreeArc's first block of
    directories; in format 2 they are not a block at all;
  - the method-string syntax (`lzma:1mb+...`), the `-rr` option syntax and the recommended
    4 %/2 %/1 % (`ResolveRecovery` in `parc.lpr`), the `lb`/`lt` listings, and the path
    sanitizing rule (`SanitizePath`, like `remove_unsafe_dirs`) are user-visible behaviour.
- **`reference/freearc-0.67/`** (2.9 MB of FreeArc sources and notices): delete it from the tree
  once no file is derived from it any more (keep only a pointer to the git commit that had it,
  as with `82ea8d9`). While any GPL-derived file remains it must stay (it carries the notices).
- **`LICENSE`**: replace GPL-2.0 by MIT (copyright holder: PArc authors). Keep third-party
  notices next to their code: LZMA SDK (public domain, statement only), LZ4 (BSD-2, notice
  required), libsais / libbsc QLFC (Apache-2.0, `src/bwt/NOTICE`), OREP (MIT), OSREP (MIT,
  `src/osrep/LICENSE`).
- **`README.md`** license table (`rep, 4x4, dict, mm, tta, srep` row, `cm` row) and the
  "License" paragraph; **`docs/LIBRERIAS.md`**: drop FreeArc as a source; **`docs/ESTADO.md`**
  "Ported codecs" row; source headers that say "port de"/"como FreeArc" (reword to describe the
  behaviour only).
- `parc_presets_data.inc` (FreeArc's `arc.ini`/`arc.groups` text) is already gone (main
  `313a124`) and SREP is replaced by OSREP (2026-11-26). What is left before the switch: the
  notices/LICENSE steps above (Dict is replaced in the dict round 4 branch, 2026-11-27; the
  container and recovery layouts are done, 2026-11-26).

## 4. Done: MIT (2026-12-18)

The last FreeArc-derived code, the Dict port (`parc_dictenc.pas`), was replaced by PArc's own
`dict` (merged in `de4a3d8`). Then, on branch `mit`:

- `LICENSE` is MIT ("PArc authors"), with the list of third-party code and where its notices
  are (LZMA SDK public domain; LZ4 BSD-2 in `src/parc_lz4enc.pas`; libsais and libbsc
  Apache-2.0 in `src/bwt/`; OREP and OSREP MIT in `src/orep/`, `src/osrep/`).
- `reference/freearc-0.67/` was deleted (git history up to `de4a3d8`). The only file the build
  or the tests still used, the LZMA SDK's `Bra86.c` (public domain, for `tests/bcj_ref.c`), moved
  with `Bra.h`/`Types.h` to `tests/ref/`.
- README (license section and table), LIBRERIAS, ESTADO, USO and TODO no longer describe PArc
  as GPL or point to `reference/`; source headers that cited FreeArc's format description now
  cite FORMATO-PARC. The remaining FreeArc mentions in the sources describe observable behaviour
  (option syntax, method names, order of files, messages) or say what a codec replaced.

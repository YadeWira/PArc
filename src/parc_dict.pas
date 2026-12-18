{ dict: dictionary preprocessor for text (PArc's own code, MIT; nothing from FreeArc).

  Frequent strings of a block are replaced by codes of one or two bytes taken from byte values
  the block does not use (or uses rarely: those are then escaped), so the back end (LZMA, plz,
  PPMd, CM, BWT) sees shorter text with the same structure. The dictionary is built per block
  and sent in front of it. The decoder only expands codes; every choice is the encoder's.

  Encoder, per block (default 64 MB, `b<mem>`):
   0. Capital conversion (PPMd profile): a word starting with A..Z then a..z (no letter before)
      becomes CAP + the word in lower case, CAP being a byte value the block does not use.
   1. Runs: the block is cut into runs of blank bytes (space, tab, CR, LF, NUL) and runs of the
      other bytes (at most 255 bytes; the plz/lz4 profile gives a single space to the word after it).
      Entries never cross a run boundary. The distinct runs of the block (or of 32 chunks of
      1 MB spread over it, when it is larger) are counted in a hash table.
   2. Candidates: the prefixes of the distinct runs, counted with the runs' counts (all of them
      for runs seen WholeMin times; else a string grows by one byte each time it is seen again,
      so unique text costs little).
   3. Selection, then rounds: the entries with the best score go to one-byte codes, the next ones
      to two-byte codes (a prefix byte and any byte). The score of a string seen n times with
      length L is n * min(L - c1, cap) - dc * L for one-byte codes and n * (L - c2) - dc * L for
      two-byte codes (fixed point, 1/256 byte): one-byte codes are given by frequency more than
      by length, since a long repeat costs the back end little anyway. Each round parses every
      distinct run greedily (longest entry first, from the left), counts the uses of the entries
      and, at every byte left as a literal, the strings starting there; the next selection uses
      those counts.
   4. Code bytes in increasing order go to the one-byte entries in byte order, the prefixes go to
      the two-byte entries in byte order (so codes and prefixes group strings that begin alike,
      which the back end can use as context).
   5. The block is coded run by run, greedy longest match over a trie of the entries.
   The parameters depend on the back end that follows dict in the method chain (TuneFor, picked
   by ProfileFor from the stages after dict). A block that does not shrink to N % (`N%`, plus
   GateAdd for the lighter profiles) is stored.
  Integer arithmetic only, single-threaded: the output does not depend on the platform, the
  thread count or the write sizes.

  Stream (version 3, docs/formato/FORMATO-PARC.md §6.14): U8 version (3), then blocks until the
  end of the stream: VInt Len (1..block size), U8 mode: 0 = stored (Len bytes); 1 = coded:
    U8 N1 (one-byte codes), U8 NP (prefixes), U8 flags (bit 0: escape code present, bit 1:
    capital conversion), the code bytes (N1 one-byte codes, NP prefixes, then the escape); with
    bit 1, U8 CAP and VInt TLen (the length with the CAP bytes); VInt NW2 (two-byte entries,
    <= NP * 256), VInt DictLen, DictLen bytes: the N1 + NW2 entries, each U8 shared bytes with
    the previous entry of its group (0 for the first one of each group), U8 new bytes (>= 1,
    shared + new = 2..255), the new bytes; VInt CodedLen, CodedLen bytes of coded text:
    a one-byte code stands for its entry, a prefix p and a byte b for two-byte entry
    N1 + index(p) * 256 + b, the escape and a byte for that byte, any other byte for itself.
    The decoded text must be exactly TLen bytes; then CAP + a..z becomes A..Z and the block must
    be exactly Len bytes. }
unit parc_dict;

{$mode objfpc}{$H+}
{$R-}{$Q-}
{$pointermath on}

interface

uses
  SysUtils, parc_stream, parc_outstream;

const
  DICT_STREAM_VERSION = 3;
  DICT_MAX_BLOCK = SizeInt(1) shl 30;
  DICT_MAX_ENTRY = 255;

type
  TDictProfile = (dpAuto, dpLz, dpCm, dpBwt, dpFastLz, dpMix);

  TDictParams = record
    BlockSize: SizeInt;
    MinCompression: Integer;
    // kept for the method text (canonical form); this encoder does not use them
    MinWeakChars, MinLargeCnt, MinMediumCnt, MinSmallCnt, MinRatio: Integer;
    PFlag: Boolean;            // `p`: the back end is a context model (when the chain says nothing)
    Profile: TDictProfile;     // from the method chain that follows dict
  end;

  { The selection knobs of one back end kind (fixed point: 1/256 byte). }
  TDictTune = record
    NP: Integer;               // most prefixes (two-byte code groups)
    C1, C2: Integer;           // cost of a one-/two-byte code
    CapL: Integer;             // one-byte score: at most this per use
    CapL2: Integer;            // two-byte score: at most this per use
    DC: Integer;               // cost of a dictionary byte
    RareDiv: Integer;          // byte values seen at most Len / RareDiv times may become codes
    MaxL: Integer;             // longest entry
    Rounds: Integer;
    Min1, Min2: Integer;       // fewest uses of a one-/two-byte entry, per 64 MB of block
    MinWt: Integer;            // rounds: strings at literals are counted in runs seen this often
    Join: Boolean;             // a space before a word belongs to the word's run
    Caps: Boolean;             // capital conversion ("The" -> CAP "the")
    GateAdd: Integer;          // the block is stored above (N + GateAdd) % of its size
    SampleMB: Integer;         // the dictionary is chosen from at most this much of the block
    CandK: Integer;            // most candidate strings, in thousands
    WholeMin: Integer;         // runs seen this often give all their prefixes at once
    NPDiv: Integer;            // at most 1/NPDiv of the code bytes become prefixes
    MoreRare: Boolean;         // with few codes, take more frequent values too (Len / 800)
  end;

  { A coded block: header and entries in Hdr, the coded text in chunks of up to 1 MB (so the
    encoder never holds a second copy of the block). }
  TDictCoded = record
    Hdr: TBytes;
    HdrLen: SizeInt;
    Chunks: array of TBytes;
    Lens: array of SizeInt;
    N: SizeInt;
    Total: SizeInt;                // HdrLen + the chunks' bytes
  end;

  TDictStage = class(TInStage)
  private
    FBlockSize: SizeInt;
    FIn, FOut, FDict, FWords: array of Byte;
    FLen, FPos: SizeInt;
    FEof, FStarted: Boolean;
    function RdByte: Byte;
    function RdVInt: QWord;
    function NextBlock: Boolean;
  public
    constructor Create(ASource: TInStage; ABlockSize: SizeInt);
    function Read(Buf: PByte; Count: SizeInt): SizeInt; override;
  end;

  TDictEncStage = class(TOutStage)
  private
    FPar: TDictParams;
    FIn: array of Byte;
    FCoded: TDictCoded;
    FInLen: SizeInt;
    FHeaderDone: Boolean;
    procedure FlushBlock;
  protected
    procedure DoWrite(Buf: PByte; Count: SizeInt); override;
    procedure DoFinish; override;
  public
    constructor Create(ATarget: TOutStage; const Params: TStringArray);
    { The stages after dict in the chain ("lzma:...", "lzp:...+ppmd:..."): picks the profile. }
    procedure SetTail(const Tail: string);
  end;

{ Block size as the decoder needs it (b<mem>, or a bare memory size; the rest is the encoder's). }
function ParseDictBlockSize(const Params: TStringArray): SizeInt;

{ Every parameter. Defaults: 64mb, MinCompression 100 %. b<mem>, "N%", p (context-model back
  end), f; c<n>, l<n>, m<n>, s<n>, r<n> are accepted and kept in the method text only. A bare
  integer is c<n> and a bare memory size the block size. }
function ParseDictParams(const Params: TStringArray): TDictParams;

{ The profile for the stages that follow dict (empty: from the p flag); TuneFor gives its knobs
  for a block of Len bytes. }
function ProfileFor(const Tail: string; PFlag: Boolean): TDictProfile;
function TuneFor(Profile: TDictProfile; Len: SizeInt): TDictTune;

{ Codes Data[0..Len); False if it is not worth it (or longer than MaxOut). When True, the coded
  block (after the mode byte), C.Total bytes, is at the start of Data (which then may be another
  buffer). With capital conversion Data is freed while the block is coded from its converted copy
  (and given back, the same bytes, when the result is False). }
function DictEncodeBlock(var Data: TBytes; Len: SizeInt; const Tune: TDictTune; var C: TDictCoded;
  MaxOut: SizeInt): Boolean;

implementation

uses
  Math, parc_bytes, parc_progress;

const
  MAX_RUN = 255;
  MIN_BLOCK = 64;
  DEC_CHUNK = 1 shl 16;
  CODE_CHUNK = 1 shl 20;
  MIN_CODES = 32;
  RARE_DIV2 = 800;
  SMALL_BLOCK = 12 shl 20;  // TuneFor: lighter dictionaries below this block size
  TINY_BLOCK = 2 shl 20;    // and fewer (or no) two-byte entries below this one


var
  IsBl: array[0..255] of Byte;

{ ---------------- parameters ---------------- }

function ParseDictParams(const Params: TStringArray): TDictParams;
var
  k, n: Integer;
  p: string;
  m: QWord;
begin
  Result.BlockSize := 64 shl 20;
  Result.MinCompression := 100;
  Result.MinWeakChars := 20;
  Result.MinLargeCnt := 2048;
  Result.MinMediumCnt := 100;
  Result.MinSmallCnt := 50;
  Result.MinRatio := 4;
  Result.PFlag := False;
  Result.Profile := dpAuto;
  for k := 1 to High(Params) do
  begin
    p := Params[k];
    if p = '' then Continue;
    if Length(p) = 1 then
      case p[1] of
        'p': begin
               Result.PFlag := True;
               Result.MinLargeCnt := 8192; Result.MinMediumCnt := 400;
               Result.MinSmallCnt := 100; Result.MinRatio := 4;
               Continue;
             end;
        'f': begin
               Result.MinLargeCnt := 2048; Result.MinMediumCnt := 100;
               Result.MinSmallCnt := 50; Result.MinRatio := 0;
               Continue;
             end;
      end
    else
      case p[1] of
        'b': if ParseMemSize(Copy(p, 2, MaxInt), m) then begin Result.BlockSize := m; Continue; end;
        'c': begin Result.MinWeakChars := StrToIntDef(Copy(p, 2, MaxInt), Result.MinWeakChars); Continue; end;
        'l': begin Result.MinLargeCnt := StrToIntDef(Copy(p, 2, MaxInt), Result.MinLargeCnt); Continue; end;
        'm': begin Result.MinMediumCnt := StrToIntDef(Copy(p, 2, MaxInt), Result.MinMediumCnt); Continue; end;
        's': begin Result.MinSmallCnt := StrToIntDef(Copy(p, 2, MaxInt), Result.MinSmallCnt); Continue; end;
        'r': begin Result.MinRatio := StrToIntDef(Copy(p, 2, MaxInt), Result.MinRatio); Continue; end;
      end;
    if p[Length(p)] = '%' then
    begin
      n := StrToIntDef(Copy(p, 1, Length(p) - 1), -1);
      if n >= 0 then begin Result.MinCompression := n; Continue; end;
    end;
    n := StrToIntDef(p, -1);
    if n >= 0 then Result.MinWeakChars := n
    else if ParseMemSize(p, m) then Result.BlockSize := m;
  end;
  if (Result.BlockSize <= 0) or (Result.BlockSize > DICT_MAX_BLOCK) then Result.BlockSize := DICT_MAX_BLOCK;
  if Result.MinCompression > 100 then Result.MinCompression := 100;
  if Result.MinWeakChars < 2 then Result.MinWeakChars := 2;
  if Result.MinLargeCnt < 2 then Result.MinLargeCnt := 2;
  if Result.MinMediumCnt < 2 then Result.MinMediumCnt := 2;
  if Result.MinSmallCnt < 2 then Result.MinSmallCnt := 2;
  if Result.MinRatio < 0 then Result.MinRatio := 0;
end;

function ParseDictBlockSize(const Params: TStringArray): SizeInt;
begin
  Result := ParseDictParams(Params).BlockSize;
end;

function ProfileFor(const Tail: string; PFlag: Boolean): TDictProfile;
var
  Stages, Tok: TStringArray;
  k, j: Integer;
  nm: string;
begin
  Stages := LowerCase(Tail).Split(['+']);
  // the last stage that codes (filters in between do not change the kind; inside 4x4 the
  // inner method counts)
  for k := High(Stages) downto 0 do
  begin
    Tok := Stages[k].Split([':']);
    for j := 0 to High(Tok) do
    begin
      nm := Tok[j];
      if (nm = 'ppmd') or (nm = 'xppmd') then Exit(dpCm);
      if nm = 'cm' then Exit(dpMix);
      if nm = 'bwt' then Exit(dpBwt);
      if (nm = 'plz') or (nm = 'eplz') or (nm = 'lz4') then Exit(dpFastLz);
      if (nm = 'lzma') or (nm = 'storing') then Exit(dpLz);
      if (j = 0) and (nm <> '4x4') then Break;
    end;
  end;
  if PFlag then Result := dpCm else Result := dpLz;
end;

function TuneFor(Profile: TDictProfile; Len: SizeInt): TDictTune;
var
  Small, Tiny: Boolean;
begin
  // Blocks under SMALL_BLOCK take fewer two-byte entries and give fewer rare byte values away:
  // with less text to repeat them, two-byte codes and escapes pay off less (2026-12-17: on
  // 3.3 MB blocks of prose, text and HTML the large-block profiles lost 1-6 %); under TINY_BLOCK
  // the context-model and BWT profiles take no two-byte entries and the LZ ones one group (1 MB
  // blocks: up to 20 % on very repetitive text).
  Small := Len < SMALL_BLOCK;
  Tiny := Len < TINY_BLOCK;
  // LZMA: many entries (up to 128 groups of two-byte codes), two re-parsing rounds, one-byte
  // codes by frequency more than by length, few rare byte values given away
  Result.NP := 128;
  Result.C1 := 256;
  Result.C2 := 3 * 256;
  Result.CapL := 3 * 256;
  Result.CapL2 := MaxInt div 4;
  Result.DC := 77;
  Result.RareDiv := 200000;
  Result.MaxL := 64;
  Result.Rounds := 2;
  Result.Min1 := 2;
  Result.Min2 := 2;
  Result.MinWt := 3;
  Result.Join := False;
  Result.Caps := False;
  Result.GateAdd := 0;
  Result.SampleMB := 32;
  Result.CandK := 1024;
  Result.WholeMin := 4;
  Result.NPDiv := 2;
  Result.MoreRare := True;
  if Small then
  begin
    Result.NP := 8;
    Result.RareDiv := 50000;
  end;
  case Profile of
    dpCm:
      begin
        // PPMd: few two-byte codes, capital conversion, spaces stay apart
        Result.NP := 4;
        Result.CapL := 4 * 256;
        Result.RareDiv := 26000;
        if Small then begin Result.NP := 1; Result.RareDiv := 200000; end;
        Result.Rounds := 1;
        Result.Join := False;
        Result.Caps := True;
        Result.MoreRare := True;
        Result.GateAdd := 15;
      end;
    dpMix:
      begin
        // cm: as PPMd, without capital conversion
        Result.NP := 4;
        Result.CapL := 4 * 256;
        Result.RareDiv := 60000;
        if Small then begin Result.NP := 2; Result.RareDiv := 200000; end;
        Result.Rounds := 1;
        Result.Join := False;
        Result.MoreRare := True;
        Result.GateAdd := 15;
      end;
    dpBwt:
      begin
        // few two-byte codes and rare values at any size (2026-12-17, with bwt's whole pieces)
        Result.NP := 2;
        Result.CapL := 4 * 256;
        Result.RareDiv := 200000;
        Result.Rounds := 1;
        Result.Join := False;
        Result.MoreRare := True;
        Result.GateAdd := 15;
      end;
    dpFastLz:
      begin
        // plz/lz4: fewer two-byte codes, cheaper one-byte codes
        Result.NP := 32;
        Result.C1 := 384;
        Result.CapL := 640;
        Result.RareDiv := 60000;
        if Small then begin Result.NP := 8; Result.C1 := 512; Result.RareDiv := 50000; end;
        Result.Rounds := 1;
        Result.Join := True;
        Result.MoreRare := False;
      end;
  end;
  if Tiny then
    if Profile in [dpCm, dpMix, dpBwt] then Result.NP := 0 else Result.NP := 1;
end;

{ ---------------- string tables ---------------- }

const
  FNV0 = LongWord(2166136261);

{ (32-bit arithmetic made explicit: the same value on every target and in every inlined copy) }
function HStep(h: LongWord; b: Byte): LongWord; inline;
begin
  Result := LongWord((QWord(h xor b) * 16777619) and $FFFFFFFF);
end;

function HFinal(h: LongWord; L: Integer): LongWord; inline;
var
  x: LongWord;
begin
  x := LongWord((QWord(h) xor (QWord(LongWord(L)) * $9E3779B1)) and $FFFFFFFF);
  Result := x xor (x shr 15);
end;

type
  TSlot = record
    H: LongWord;                 // hash
    K: LongInt;                  // index + 1, 0 = empty
  end;

  { Strings of the block (Off, Len) with a value; open addressing on the hash (the slots keep
    the hash, so a probe reads one slot). }
  TStrTab = record
    Off: array of LongWord;
    Ln: array of Word;
    Val: array of LongInt;       // count, or entry index
    Aux: array of LongInt;
    Slot: array of TSlot;
    Mask: LongWord;
    N, MaxN: SizeInt;
    Exact: Boolean;              // compare the bytes (else hash and length identify a string)
  end;

procedure STInit(var T: TStrTab; Bits: Integer; AMaxN: SizeInt; WithAux: Boolean = False);
begin
  T.Exact := WithAux;
  T.Slot := nil;
  SetLength(T.Slot, SizeInt(1) shl Bits);
  T.Mask := (LongWord(1) shl Bits) - 1;
  T.N := 0;
  T.MaxN := AMaxN;
  T.Off := nil; T.Ln := nil; T.Val := nil; T.Aux := nil;
  SetLength(T.Off, 1024); SetLength(T.Ln, 1024);
  SetLength(T.Val, 1024);
  if WithAux then SetLength(T.Aux, 1024);
end;

procedure STRehash(var T: TStrTab);
var
  Old: array of TSlot;
  i: SizeInt;
  s: LongWord;
begin
  Old := T.Slot;
  T.Slot := nil;
  SetLength(T.Slot, 2 * (SizeInt(T.Mask) + 1));
  T.Mask := 2 * T.Mask + 1;
  for i := 0 to High(Old) do
    if Old[i].K <> 0 then
    begin
      s := Old[i].H and T.Mask;
      while T.Slot[s].K <> 0 do s := (s + 1) and T.Mask;
      T.Slot[s] := Old[i];
    end;
end;

function STFind(const T: TStrTab; Blk: PByte; Off: SizeInt; L: Integer; h: LongWord): SizeInt; inline;
var
  s: LongWord;
  k: LongInt;
begin
  s := h and T.Mask;
  repeat
    k := T.Slot[s].K;
    if k = 0 then Exit(-1);
    Dec(k);
    if (T.Slot[s].H = h) and (T.Ln[k] = L) and (CompareByte(Blk[Off], Blk[T.Off[k]], L) = 0) then Exit(k);
    s := (s + 1) and T.Mask;
  until False;
end;

{ Adds (Off, L) if new (and there is room: -1 if not); returns its index. }
function STAdd(var T: TStrTab; Blk: PByte; Off: SizeInt; L: Integer; h: LongWord): SizeInt;
var
  s: LongWord;
  k: LongInt;
begin
  s := h and T.Mask;
  repeat
    k := T.Slot[s].K;
    if k = 0 then Break;
    Dec(k);
    // (without Exact, the hash, which mixes in the length, identifies the string)
    if (T.Slot[s].H = h) and (not T.Exact or ((T.Ln[k] = L) and
       (CompareByte(Blk[Off], Blk[T.Off[k]], L) = 0))) then Exit(k);
    s := (s + 1) and T.Mask;
  until False;
  if T.N >= T.MaxN then Exit(-1);
  if T.N * 4 >= 3 * (SizeInt(T.Mask) + 1) then          // (load at most 3/4)
  begin
    STRehash(T);
    s := h and T.Mask;
    while T.Slot[s].K <> 0 do s := (s + 1) and T.Mask;
  end;
  if T.N = Length(T.Off) then
  begin
    k := T.N + T.N div 2;
    if k > T.MaxN then k := T.MaxN;
    SetLength(T.Off, k); SetLength(T.Ln, k);
    SetLength(T.Val, k);
    if Length(T.Aux) > 0 then SetLength(T.Aux, k);
  end;
  T.Slot[s].H := h;
  T.Slot[s].K := T.N + 1;
  T.Off[T.N] := Off;
  T.Ln[T.N] := L;
  T.Val[T.N] := 0;
  if Length(T.Aux) > 0 then T.Aux[T.N] := 0;
  Result := T.N;
  Inc(T.N);
end;

type
  { an edge of the trie of the chosen entries: (node, byte) -> child }
  TEdge = record
    Key: QWord;                // node * 256 + byte + 1 (0 = empty slot)
    Child: LongInt;
  end;

{ ---------------- encoder ---------------- }

procedure PutVInt(var B: TBytes; var n: SizeInt; V: QWord);
begin
  while V >= $80 do
  begin
    B[n] := Byte(V) or $80;
    Inc(n);
    V := V shr 7;
  end;
  B[n] := Byte(V);
  Inc(n);
end;

type
  TScoreRec = record
    Score: Int64;
    Id: LongInt;
  end;
  TScoreArr = array of TScoreRec;

  { Comparison context for sorting entries by text }
  TEntryText = record
    Blk: PByte;
    Off: array of LongWord;
    Ln: array of Word;
  end;

function TextLess(const E: TEntryText; a, b: LongInt): Boolean;
var
  la, lb, c: Integer;
begin
  la := E.Ln[a]; lb := E.Ln[b];
  c := CompareByte(E.Blk[E.Off[a]], E.Blk[E.Off[b]], Min(la, lb));
  if c <> 0 then Exit(c < 0);
  Result := la < lb;
end;

procedure SortByText(const E: TEntryText; var Idx: array of LongInt; Lo, Hi: SizeInt);
var
  i, j: SizeInt;
  P, Tmp: LongInt;
begin
  while Lo < Hi do
  begin
    i := Lo; j := Hi;
    P := Idx[(Lo + Hi) shr 1];
    repeat
      while TextLess(E, Idx[i], P) do Inc(i);
      while TextLess(E, P, Idx[j]) do Dec(j);
      if i <= j then
      begin
        Tmp := Idx[i]; Idx[i] := Idx[j]; Idx[j] := Tmp;
        Inc(i); Dec(j);
      end;
    until i > j;
    if j - Lo < Hi - i then
    begin
      if Lo < j then SortByText(E, Idx, Lo, j);
      Lo := i;
    end
    else
    begin
      if i < Hi then SortByText(E, Idx, i, Hi);
      Hi := j;
    end;
  end;
end;

{ by score descending; ties by Id ascending (deterministic) }
procedure SortScores(var A: TScoreArr; Lo, Hi: SizeInt);
var
  i, j: SizeInt;
  P, Tmp: TScoreRec;
begin
  while Lo < Hi do
  begin
    i := Lo; j := Hi;
    P := A[(Lo + Hi) shr 1];
    repeat
      while (A[i].Score > P.Score) or ((A[i].Score = P.Score) and (A[i].Id < P.Id)) do Inc(i);
      while (A[j].Score < P.Score) or ((A[j].Score = P.Score) and (A[j].Id > P.Id)) do Dec(j);
      if i <= j then
      begin
        Tmp := A[i]; A[i] := A[j]; A[j] := Tmp;
        Inc(i); Dec(j);
      end;
    until i > j;
    if j - Lo < Hi - i then
    begin
      if Lo < j then SortScores(A, Lo, j);
      Lo := i;
    end
    else
    begin
      if i < Hi then SortScores(A, i, Hi);
      Hi := j;
    end;
  end;
end;

function ScoreBucket(v: Int64): SizeInt; inline;
var
  e: Integer;
begin
  e := BsrQWord(QWord(v));
  if e >= 4 then Result := e * 16 + ((QWord(v) shr (e - 4)) and 15)
  else Result := e * 16 + ((QWord(v) shl (4 - e)) and 15);
end;

{ the end of the run that starts at p (blank or not; Join: a space before a non-blank belongs to
  it; at most MAX_RUN bytes) }
function RunEndAt(Inp: PByte; p, Len: SizeInt; Join: Boolean): SizeInt; inline;
var
  c: Byte;
  q, r: SizeInt;
begin
  c := IsBl[Inp[p]];
  q := p + MAX_RUN;
  if q > Len then q := Len;
  r := p + 1;
  if Join and (Inp[p] = 32) and (r < q) and (IsBl[Inp[r]] = 0) then c := 0;
  while (r < q) and (IsBl[Inp[r]] = c) do Inc(r);
  if Join and (c = 1) and (r < Len) and (r - p >= 2) and (Inp[r - 1] = 32) and (IsBl[Inp[r]] = 0) then
    Dec(r);
  Result := r;
end;

const
  CC_UP = 1;
  CC_LOW = 2;

var
  CapCls: array[0..255] of Byte;       // 1 = A..Z, 2 = a..z, 0 = other

{ byte counts into Freq; returns the words that capital conversion changes: A..Z followed by
  a..z, not after a letter }
function CountCaps(Inp: PByte; Len: SizeInt; var Freq: array of SizeInt): SizeInt;
var
  i: SizeInt;
  prev, c, nx: Byte;
begin
  Result := 0;
  prev := 0;
  for i := 0 to Len - 1 do
  begin
    Inc(Freq[Inp[i]]);
    c := CapCls[Inp[i]];
    if (c = CC_UP) and (prev = 0) and (i + 1 < Len) then
    begin
      nx := CapCls[Inp[i + 1]];
      if nx = CC_LOW then Inc(Result);
    end;
    prev := c;
  end;
end;

{ Inp[0..Len) with capital conversion into T; returns the new length }
function ConvertCaps(Inp: PByte; Len: SizeInt; T: PByte; CapB: Byte): SizeInt;
var
  i, j: SizeInt;
  prev, c: Byte;
begin
  j := 0;
  prev := 0;
  for i := 0 to Len - 1 do
  begin
    c := CapCls[Inp[i]];
    if (c = CC_UP) and (prev = 0) and (i + 1 < Len) and (CapCls[Inp[i + 1]] = CC_LOW) then
    begin
      T[j] := CapB;
      T[j + 1] := Inp[i] + 32;
      Inc(j, 2);
    end
    else
    begin
      T[j] := Inp[i];
      Inc(j);
    end;
    prev := c;
  end;
  Result := j;
end;

{ the inverse of ConvertCaps: T[0..TLen) back into Dst }
procedure RestoreCaps(T: PByte; TLen: SizeInt; Dst: PByte; CapB: Byte);
var
  i, j: SizeInt;
begin
  i := 0;
  j := 0;
  while i < TLen do
  begin
    if T[i] = CapB then
    begin
      Dst[j] := T[i + 1] - 32;
      Inc(i, 2);
    end
    else
    begin
      Dst[j] := T[i];
      Inc(i);
    end;
    Inc(j);
  end;
end;

{ counts the runs (2 bytes or more) of Inp[From..Upto) in Runs }
procedure ScanRuns(Inp: PByte; Len, From, Upto: SizeInt; Join: Boolean; var Runs: TStrTab);
var
  i, j, q, e: SizeInt;
  hh: LongWord;
begin
  i := From;
  while i < Upto do
  begin
    if (i and $FFFFF) < MAX_RUN then CheckCancel;
    j := RunEndAt(Inp, i, Len, Join);
    if j > Upto then j := Upto;
    if j - i >= 2 then
    begin
      hh := FNV0;
      for q := i to j - 1 do hh := HStep(hh, Inp[q]);
      e := STAdd(Runs, Inp, i, j - i, HFinal(hh, j - i));
      if e >= 0 then Inc(Runs.Val[e]);
    end;
    i := j;
  end;
end;

function DictEncodeBlock(var Data: TBytes; Len: SizeInt; const Tune: TDictTune; var C: TDictCoded;
  MaxOut: SizeInt): Boolean;
var
  Inp: PByte;
  Freq: array[0..255] of SizeInt;
  ByCnt: array[0..255] of Byte;
  CodeB: array[0..255] of Byte;
  IsEsc: array[0..255] of Boolean;
  NCodes, NFree, NP, N1Max, N2Max, N1, NW2, Esc, RareThr: SizeInt;
  Runs, Cand: TStrTab;
  // the chosen entries as a trie: the node of the first two bytes from Ch2, then edges
  Ch2: array of LongInt;               // first two bytes: node + 1 (0 = no entry starts so)
  NodeEnt: array of LongInt;           // entry ending at the node, or -1
  Edges: array of TEdge;
  EMask: QWord;
  NNodes: SizeInt;
  Cand2: array of LongInt;             // first two bytes: candidate index + 1 (0 = none yet)
  i, j, k, L, n, r, t, MaxL, MaxLCh: SizeInt;
  Sel1, Sel2: array of LongInt;        // chosen entries (indices into Cand)
  NSel1, NSel2: SizeInt;
  Sc: TScoreArr;
  Taken: array of Byte;
  Join: Boolean;
  SLen, NChunks, ChunkSz: SizeInt;
  Dp, DLim: PByte;
  OrigLen, CapB: SizeInt;
  CapT: TBytes;
  Thr1, Thr2: Int64;
  ET: TEntryText;
  Codes1: array[0..255] of Byte;
  Pref: array[0..255] of Byte;
  DictStart, DictLen, Need: SizeInt;
  w, pw: LongInt;

  { the trie of the chosen entries (entry x = Ids[x]) }
  procedure BuildChosen(NE: SizeInt; const Ids: array of LongInt);
  var
    x, z, nd, L, NEdges: SizeInt;
    o: LongWord;
    key: QWord;
    sl: QWord;
  begin
    MaxLCh := 0;
    if Length(Ch2) = 0 then SetLength(Ch2, 65536);
    FillChar(Ch2[0], 65536 * SizeOf(LongInt), 0);
    // at most one node per entry byte after the first two
    NEdges := 0;
    for x := 0 to NE - 1 do Inc(NEdges, Cand.Ln[Ids[x]] - 2);
    SetLength(NodeEnt, NE + NEdges + 1);
    EMask := 1024;
    while EMask < QWord(2 * NEdges + 2) do EMask := EMask * 2;
    Edges := nil;
    SetLength(Edges, EMask);
    Dec(EMask);
    NNodes := 0;
    for x := 0 to NE - 1 do
    begin
      o := Cand.Off[Ids[x]];
      L := Cand.Ln[Ids[x]];
      if L > MaxLCh then MaxLCh := L;
      z := Inp[o] shl 8 or Inp[o + 1];
      if Ch2[z] = 0 then
      begin
        NodeEnt[NNodes] := -1;
        Inc(NNodes);
        Ch2[z] := NNodes;
      end;
      nd := Ch2[z] - 1;
      for z := 2 to L - 1 do
      begin
        key := QWord(nd) shl 8 or Inp[o + z] + 1;
        sl := (key * QWord($9E3779B97F4A7C15)) shr 40 and EMask;
        while (Edges[sl].Key <> 0) and (Edges[sl].Key <> key) do sl := (sl + 1) and EMask;
        if Edges[sl].Key = 0 then
        begin
          Edges[sl].Key := key;
          NodeEnt[NNodes] := -1;
          Edges[sl].Child := NNodes;
          Inc(NNodes);
        end;
        nd := Edges[sl].Child;
      end;
      NodeEnt[nd] := x;
    end;
  end;

  { longest chosen entry at p[0..Avail): its number and length, or -1 }
  function Longest(p: SizeInt; Avail: SizeInt; out ML: SizeInt): SizeInt; inline;
  var
    z, nd: SizeInt;
    key, sl: QWord;
  begin
    Result := -1;
    ML := 0;
    if Avail < 2 then Exit;
    nd := Ch2[Inp[p] shl 8 or Inp[p + 1]] - 1;
    if nd < 0 then Exit;
    if NodeEnt[nd] >= 0 then
    begin
      Result := NodeEnt[nd];
      ML := 2;
    end;
    if Avail > MaxLCh then Avail := MaxLCh;
    for z := 2 to Avail - 1 do
    begin
      key := QWord(nd) shl 8 or Inp[p + z] + 1;
      sl := (key * QWord($9E3779B97F4A7C15)) shr 40 and EMask;
      while (Edges[sl].Key <> 0) and (Edges[sl].Key <> key) do sl := (sl + 1) and EMask;
      if Edges[sl].Key = 0 then Exit;
      nd := Edges[sl].Child;
      if NodeEnt[nd] >= 0 then
      begin
        Result := NodeEnt[nd];
        ML := z + 1;
      end;
    end;
  end;

  { counts the strings starting at p (2..MaxL bytes, within Avail) with weight Wt. A string
    seen for the first time is not extended (unless Whole: the prefixes of a run seen at least
    twice), so a string grows by one byte each time it is seen again: frequent strings reach
    their length, unique text costs one entry per position. }
  procedure CountFrom(p, Avail: SizeInt; Wt: LongInt; Whole: Boolean);
  var
    z, id, n0, k2: SizeInt;
    hh: LongWord;
  begin
    if Avail > MaxL then Avail := MaxL;
    if Avail < 2 then Exit;
    // the two-byte string from the direct table
    k2 := Inp[p] shl 8 or Inp[p + 1];
    id := Cand2[k2] - 1;
    if id < 0 then
    begin
      id := STAdd(Cand, Inp, p, 2, HFinal(HStep(HStep(FNV0, Inp[p]), Inp[p + 1]), 2));
      if id < 0 then Exit;
      Cand2[k2] := id + 1;
      Inc(Cand.Val[id], Wt);
      if not Whole then Exit;
    end
    else
      Inc(Cand.Val[id], Wt);
    hh := HStep(HStep(FNV0, Inp[p]), Inp[p + 1]);
    for z := 3 to Avail do
    begin
      hh := HStep(hh, Inp[p + z - 1]);
      n0 := Cand.N;
      id := STAdd(Cand, Inp, p, z, HFinal(hh, z));
      if id < 0 then Break;
      Inc(Cand.Val[id], Wt);
      if (Cand.N <> n0) and not Whole then Break;
    end;
  end;

  { selection from Cand.Val (counts) into Sel1/Sel2 }
  function Score(x: SizeInt; Two: Boolean): Int64; inline;
  var
    ll: Int64;
  begin
    ll := Int64(Cand.Ln[x]) * 256;
    if Two then
      Result := Int64(Cand.Val[x]) * Max(Min(ll - Tune.C2, Int64(Tune.CapL2)), 0) - Int64(Tune.DC) * Cand.Ln[x]
    else
      Result := Int64(Cand.Val[x]) * Min(ll - Tune.C1, Int64(Tune.CapL)) - Int64(Tune.DC) * Cand.Ln[x];
  end;

  { the K best candidates (score, then index) used at least Thr times and not taken, sorted
    into Sc[0..Result): a histogram of the scores (16 buckets per power of two) finds the
    buckets that hold them, only those are kept and sorted }
  function Best(K: SizeInt; Thr: Int64; Two: Boolean): SizeInt;
  var
    Hist: array[0..64 * 16 - 1] of SizeInt;
    x, m, Tb, Acc: SizeInt;
    v: Int64;
  begin
    Result := 0;
    if K <= 0 then Exit;
    FillChar(Hist, SizeOf(Hist), 0);
    for x := 0 to Cand.N - 1 do
    begin
      if (Cand.Val[x] < Thr) or ((Taken[x shr 3] shr (x and 7)) and 1 <> 0) then Continue;
      v := Score(x, Two);
      if v > 0 then Inc(Hist[ScoreBucket(v)]);
    end;
    Acc := 0;
    Tb := High(Hist);
    while Tb > 0 do
    begin
      Inc(Acc, Hist[Tb]);
      if Acc >= K then Break;
      Dec(Tb);
    end;
    if Acc = 0 then Exit;
    if Length(Sc) < Acc then SetLength(Sc, Acc);
    m := 0;
    for x := 0 to Cand.N - 1 do
    begin
      if (Cand.Val[x] < Thr) or ((Taken[x shr 3] shr (x and 7)) and 1 <> 0) then Continue;
      v := Score(x, Two);
      if (v > 0) and (ScoreBucket(v) >= Tb) then
      begin
        Sc[m].Score := v;
        Sc[m].Id := x;
        Inc(m);
      end;
    end;
    if m > 1 then SortScores(Sc, 0, m - 1);
    Result := Min(m, K);
  end;

  { selection from Cand.Val (counts) into Sel1/Sel2 }
  procedure Select;
  var
    x: SizeInt;
  begin
    if Thr1 = 0 then
    begin
      Thr1 := Max(2, (Int64(Tune.Min1) * SLen) shr 26);
      Thr2 := Max(2, (Int64(Tune.Min2) * SLen) shr 26);
    end;
    SetLength(Taken, (Cand.N + 7) shr 3);
    FillChar(Taken[0], Length(Taken), 0);
    // one-byte codes: the best scores among the strings used at least Thr1 times
    NSel1 := Best(N1Max, Thr1, False);
    SetLength(Sel1, NSel1);
    for x := 0 to NSel1 - 1 do
    begin
      Sel1[x] := Sc[x].Id;
      Taken[Sc[x].Id shr 3] := Taken[Sc[x].Id shr 3] or (1 shl (Sc[x].Id and 7));
    end;
    // two-byte codes: the rest, by their own score
    NSel2 := Best(N2Max, Thr2, True);
    SetLength(Sel2, NSel2);
    for x := 0 to NSel2 - 1 do Sel2[x] := Sc[x].Id;
  end;

  { one round: parse every distinct run with the chosen entries; the new counts go to Cand
    (uses of chosen entries; strings from literal positions) }
  procedure Round;
  var
    Ids: array of LongInt;
    Use: array of LongInt;
    x, p, pe, ml, en: SizeInt;
    Wt: LongInt;
  begin
    SetLength(Ids, NSel1 + NSel2);
    for x := 0 to NSel1 - 1 do Ids[x] := Sel1[x];
    for x := 0 to NSel2 - 1 do Ids[NSel1 + x] := Sel2[x];
    BuildChosen(NSel1 + NSel2, Ids);
    SetLength(Use, NSel1 + NSel2);
    for x := 0 to NSel1 + NSel2 - 1 do Use[x] := 0;
    // the new counts: start from zero
    for x := 0 to Cand.N - 1 do Cand.Val[x] := 0;
    for x := 0 to Runs.N - 1 do
    begin
      if (x and $FFFF) = 0 then CheckCancel;
      p := Runs.Off[x];
      pe := p + Runs.Ln[x];
      Wt := Runs.Val[x];
      while p < pe do
      begin
        en := Longest(p, pe - p, ml);
        if en >= 0 then
        begin
          Inc(Use[en], Wt);
          Inc(p, ml);
        end
        else
        begin
          if Wt >= Tune.MinWt then CountFrom(p, pe - p, Wt, False);
          Inc(p);
        end;
      end;
    end;
    // uses of the chosen entries replace what CountFrom found for them
    for x := 0 to NSel1 + NSel2 - 1 do Cand.Val[Ids[x]] := Use[x];
  end;

  { the coded form of Inp[p..pe), written at d (advanced) }
  procedure CodeRunTo(p, pe: SizeInt; var d: PByte); inline;
  var
    ml, en: SizeInt;
    b: Byte;
  begin
    while p < pe do
    begin
      en := -1;
      if (pe - p >= 2) and (Ch2[Inp[p] shl 8 or Inp[p + 1]] <> 0) then en := Longest(p, pe - p, ml);
      if en >= 0 then
      begin
        if en < N1 then
        begin
          d^ := Codes1[en];
          Inc(d);
        end
        else
        begin
          d[0] := Pref[(en - N1) shr 8];
          d[1] := Byte(en - N1);
          Inc(d, 2);
        end;
        Inc(p, ml);
      end
      else
      begin
        b := Inp[p];
        if IsEsc[b] then
        begin
          d^ := Esc;
          Inc(d);
        end;
        d^ := b;
        Inc(d);
        Inc(p);
      end;
    end;
  end;

begin
  Result := False;
  C.HdrLen := 0;
  C.N := 0;
  C.Total := 0;
  if Len < MIN_BLOCK then Exit;
  Inp := @Data[0];
  OrigLen := Len;
  CapB := -1;
  if Tune.Caps then
  begin
    // capital conversion: a word that starts with A..Z followed by a..z (and no letter before)
    // becomes CAP + the word in lower case; CAP is a byte value the block does not use
    FillChar(Freq, SizeOf(Freq), 0);
    k := CountCaps(Inp, Len, Freq);
    if k >= Max(16, Len shr 12) then
      for i := 255 downto 1 do
        if Freq[i] = 0 then begin CapB := i; Break; end;
    if CapB >= 0 then
    begin
      SetLength(CapT, Len + k);
      Len := ConvertCaps(Inp, Len, @CapT[0], CapB);
      Inp := @CapT[0];
      Data := nil;                     // (given back by the finally below if the block is stored)
    end;
  end;
  try
  MaxL := Tune.MaxL;
  Join := Tune.Join;
  Thr1 := 0;
  if MaxL > DICT_MAX_ENTRY then MaxL := DICT_MAX_ENTRY;

  // 1. code bytes: unused values, then rare ones by count (escaped where they stand for
  //    themselves); one of them is kept for the escape
  FillChar(Freq, SizeOf(Freq), 0);
  for i := 0 to Len - 1 do Inc(Freq[Inp[i]]);
  // byte values by count (then value)
  for i := 0 to 255 do ByCnt[i] := i;
  for i := 1 to 255 do
  begin
    t := ByCnt[i];
    j := i - 1;
    while (j >= 0) and (Freq[ByCnt[j]] > Freq[t]) do begin ByCnt[j + 1] := ByCnt[j]; Dec(j); end;
    ByCnt[j + 1] := t;
  end;
  RareThr := Len div Tune.RareDiv;
  NCodes := 0;
  for i := 0 to 255 do
    if Freq[i] = 0 then begin CodeB[NCodes] := i; Inc(NCodes); end;
  NFree := NCodes;
  for i := 0 to 255 do
    if (Freq[ByCnt[i]] > 0) and (Freq[ByCnt[i]] <= RareThr) and (ByCnt[i] <> CapB) then
    begin
      CodeB[NCodes] := ByCnt[i];
      Inc(NCodes);
    end;
  // a block that uses (almost) every byte value: the rarest ones up to Len / RareDiv2, when
  // that gives at least a few codes
  if Tune.MoreRare and (NCodes < MIN_CODES) then
  begin
    RareThr := Len div RARE_DIV2;
    for i := 0 to 255 do
      if (NCodes < 2 * MIN_CODES) and (Freq[ByCnt[i]] > Len div Tune.RareDiv) and
         (Freq[ByCnt[i]] <= RareThr) and (ByCnt[i] <> CapB) then
      begin
        CodeB[NCodes] := ByCnt[i];
        Inc(NCodes);
      end;
  end;
  // the escape: the last unused value if there is one, else the rarest value (only needed if
  // a rare value becomes a code)
  Esc := -1;
  if NCodes > NFree then
  begin
    if NFree > 0 then
    begin
      Esc := CodeB[NFree - 1];
      Move(CodeB[NFree], CodeB[NFree - 1], NCodes - NFree);
      Dec(NFree);
    end
    else
    begin
      Esc := CodeB[0];
      Move(CodeB[1], CodeB[0], NCodes - 1);
    end;
    Dec(NCodes);
  end;
  if NCodes < 2 then Exit;
  NP := Min(Tune.NP, NCodes div Tune.NPDiv);
  N1Max := NCodes - NP;
  N2Max := NP * 256;

  // 2. distinct runs, in the whole block or in SampleMB of it (chunks of 1 MB spread evenly)
  SLen := Int64(Tune.SampleMB) shl 20;
  if (SLen <= 0) or (SLen >= Len) then
  begin
    SLen := Len;
    NChunks := 1;
    ChunkSz := Len;
  end
  else
  begin
    ChunkSz := 1 shl 20;
    NChunks := SLen div ChunkSz;
    SLen := NChunks * ChunkSz;
  end;
  STInit(Runs, 16, 1 shl 22);
  for r := 0 to NChunks - 1 do
  begin
    if NChunks = 1 then i := 0
    else i := (Int64(Len - ChunkSz) * r) div (NChunks - 1);
    ScanRuns(Inp, Len, i, i + ChunkSz, Join, Runs);
  end;
  if Runs.N = 0 then Exit;

  // candidates: prefixes of the distinct runs
  STInit(Cand, 16, SizeInt(Tune.CandK) * 1024);
  SetLength(Cand2, 65536);
  FillChar(Cand2[0], 65536 * SizeOf(LongInt), 0);
  for r := 0 to Runs.N - 1 do CountFrom(Runs.Off[r], Runs.Ln[r], Runs.Val[r], Runs.Val[r] >= Tune.WholeMin);
  Select;
  for r := 1 to Tune.Rounds do
  begin
    Round;
    Select;
  end;
  if NSel1 + NSel2 = 0 then Exit;
  N1 := NSel1;
  NW2 := NSel2;
  NP := (NW2 + 255) shr 8;

  // 3. codes: entries in byte order within each group
  ET.Blk := Inp;
  ET.Off := Cand.Off;
  ET.Ln := Cand.Ln;
  if N1 > 1 then SortByText(ET, Sel1, 0, N1 - 1);
  if NW2 > 1 then SortByText(ET, Sel2, 0, NW2 - 1);
  // the first N1 + NP code bytes (unused values first), in increasing order
  t := N1 + NP;
  for i := 1 to t - 1 do
  begin
    j := i - 1;
    k := CodeB[i];
    while (j >= 0) and (CodeB[j] > k) do begin CodeB[j + 1] := CodeB[j]; Dec(j); end;
    CodeB[j + 1] := k;
  end;
  for i := 0 to N1 - 1 do Codes1[i] := CodeB[i];
  for i := 0 to NP - 1 do Pref[i] := CodeB[N1 + i];
  // values that are codes but occur in the block are escaped (and so is the escape)
  FillChar(IsEsc, SizeOf(IsEsc), 0);
  k := 0;
  for i := 0 to t - 1 do
    if Freq[CodeB[i]] > 0 then begin IsEsc[CodeB[i]] := True; Inc(k); end;
  if k = 0 then Esc := -1;
  if Esc >= 0 then IsEsc[Esc] := True;
  begin
    // entries numbered as the decoder does: one-byte ones, then two-byte ones
    SetLength(Sel1, N1 + NW2);
    for i := 0 to NW2 - 1 do Sel1[N1 + i] := Sel2[i];
    BuildChosen(N1 + NW2, Sel1);
  end;

  // 4. output: header and entries in C.Hdr, the coded text in C.Chunks
  // the entries' size first (front-coded within each group)
  DictLen := 0;
  for i := 0 to N1 + NW2 - 1 do
  begin
    w := Sel1[i];
    k := 0;
    if (i <> 0) and (i <> N1) then
    begin
      pw := Sel1[i - 1];
      while (k < Cand.Ln[w] - 1) and (k < Cand.Ln[pw]) and
            (Inp[Cand.Off[w] + k] = Inp[Cand.Off[pw] + k]) do Inc(k);
    end;
    Inc(DictLen, 2 + Cand.Ln[w] - k);
  end;
  Need := 600 + DictLen;
  if Length(C.Hdr) < Need then
  begin
    C.Hdr := nil;
    SetLength(C.Hdr, Need);
  end;
  n := 0;
  C.Hdr[n] := N1; Inc(n);
  C.Hdr[n] := NP; Inc(n);
  C.Hdr[n] := Ord(Esc >= 0) or (Ord(CapB >= 0) shl 1); Inc(n);
  for i := 0 to N1 - 1 do begin C.Hdr[n] := Codes1[i]; Inc(n); end;
  for i := 0 to NP - 1 do begin C.Hdr[n] := Pref[i]; Inc(n); end;
  if Esc >= 0 then begin C.Hdr[n] := Esc; Inc(n); end;
  if CapB >= 0 then
  begin
    C.Hdr[n] := CapB; Inc(n);
    PutVInt(C.Hdr, n, Len);            // the length before the capitals are restored
  end;
  PutVInt(C.Hdr, n, NW2);
  PutVInt(C.Hdr, n, DictLen);
  DictStart := n;
  for i := 0 to N1 + NW2 - 1 do
  begin
    w := Sel1[i];
    k := 0;
    if (i <> 0) and (i <> N1) then
    begin
      pw := Sel1[i - 1];
      while (k < Cand.Ln[w] - 1) and (k < Cand.Ln[pw]) and
            (Inp[Cand.Off[w] + k] = Inp[Cand.Off[pw] + k]) do Inc(k);
    end;
    C.Hdr[n] := k; Inc(n);
    C.Hdr[n] := Cand.Ln[w] - k; Inc(n);
    Move(Inp[Cand.Off[w] + k], C.Hdr[n], Cand.Ln[w] - k);
    Inc(n, Cand.Ln[w] - k);
  end;
  if n - DictStart <> DictLen then Exit;
  if n >= OrigLen then Exit;
  // the tables of the selection are not needed any more
  Runs.Off := nil; Runs.Ln := nil; Runs.Val := nil; Runs.Aux := nil; Runs.Slot := nil;
  Cand.Val := nil; Cand.Aux := nil; Cand.Slot := nil; Cand.Off := nil; Cand.Ln := nil;
  ET.Off := nil; ET.Ln := nil;
  Sc := nil; Taken := nil; Cand2 := nil;
  // coded text: every run parsed with the chosen entries, into chunks of 1 MB
  C.N := 0;
  L := 0;                              // coded bytes in the finished chunks
  i := 0;
  Dp := nil;
  DLim := nil;
  while i < Len do
  begin
    if (i and $FFFFF) = 0 then CheckCancel;
    if Dp >= DLim then
    begin
      if C.N > 0 then
      begin
        C.Lens[C.N - 1] := Dp - @C.Chunks[C.N - 1][0];
        Inc(L, C.Lens[C.N - 1]);
        if n + L >= OrigLen then Exit;
      end;
      if C.N = Length(C.Chunks) then
      begin
        SetLength(C.Chunks, C.N + 16);
        SetLength(C.Lens, C.N + 16);
      end;
      if Length(C.Chunks[C.N]) < CODE_CHUNK then SetLength(C.Chunks[C.N], CODE_CHUNK);
      Dp := @C.Chunks[C.N][0];
      DLim := Dp + CODE_CHUNK - 2 * MAX_RUN - 16;
      Inc(C.N);
    end;
    j := RunEndAt(Inp, i, Len, Join);
    CodeRunTo(i, j, Dp);
    i := j;
  end;
  if C.N > 0 then
  begin
    C.Lens[C.N - 1] := Dp - @C.Chunks[C.N - 1][0];
    Inc(L, C.Lens[C.N - 1]);
  end;
  // the coded length, after the entries
  PutVInt(C.Hdr, n, L);
  C.HdrLen := n;
  C.Total := n + L;
  // chunks of an earlier, larger block are freed
  for k := C.N to High(C.Chunks) do C.Chunks[k] := nil;
  Result := (C.Total + 1 < OrigLen) and (C.Total <= MaxOut);
  if Result then
  begin
    // the coded block, contiguous, into the buffer of the input (no longer needed; with
    // capital conversion, the converted copy's), so the next stage gets it in one write
    if CapB >= 0 then Data := CapT;
    Move(C.Hdr[0], Data[0], C.HdrLen);
    k := C.HdrLen;
    for i := 0 to C.N - 1 do
    begin
      Move(C.Chunks[i][0], Data[k], C.Lens[i]);
      Inc(k, C.Lens[i]);
      C.Chunks[i] := nil;
    end;
  end;
  finally
    if (CapB >= 0) and not Result then
    begin
      SetLength(Data, OrigLen);
      RestoreCaps(@CapT[0], Len, @Data[0], CapB);
    end;
  end;
end;

{ ---------------- encoder stage ---------------- }

constructor TDictEncStage.Create(ATarget: TOutStage; const Params: TStringArray);
begin
  inherited Create(ATarget);
  FPar := ParseDictParams(Params);
end;

procedure TDictEncStage.SetTail(const Tail: string);
begin
  if Tail = '' then FPar.Profile := dpAuto
  else FPar.Profile := ProfileFor(Tail, FPar.PFlag);
end;

procedure TDictEncStage.FlushBlock;
var
  H: TBytes;
  n, k: SizeInt;
  Ok: Boolean;
  Pr: TDictProfile;
  Tu: TDictTune;
begin
  if FInLen = 0 then Exit;
  SetLength(H, 32);
  n := 0;
  if not FHeaderDone then
  begin
    H[0] := DICT_STREAM_VERSION;
    n := 1;
    FHeaderDone := True;
  end;
  PutVInt(H, n, FInLen);
  Pr := FPar.Profile;
  if Pr = dpAuto then Pr := ProfileFor('', FPar.PFlag);
  Tu := TuneFor(Pr, FInLen);
  // MinCompression: the coded block must be at most N % of the input (more for the profiles
  // whose dictionaries replace less)
  Ok := DictEncodeBlock(FIn, FInLen, Tu, FCoded,
    (Int64(FInLen) * Min(100, FPar.MinCompression + Tu.GateAdd)) div 100);
  if Ok then
  begin
    H[n] := 1; Inc(n);
    Emit(@H[0], n);
    // (the coded block is in FIn now)
    Emit(@FIn[0], FCoded.Total);
  end
  else
  begin
    H[n] := 0; Inc(n);
    Emit(@H[0], n);
    Emit(@FIn[0], FInLen);
  end;
  FInLen := 0;
end;

procedure TDictEncStage.DoWrite(Buf: PByte; Count: SizeInt);
var
  k: SizeInt;
begin
  while Count > 0 do
  begin
    if Length(FIn) < FPar.BlockSize then
    begin
      // grow with the data (small inputs do not reserve the whole block)
      k := FInLen + Count;
      if k < 64 * 1024 then k := 64 * 1024;
      if k < 2 * Length(FIn) then k := 2 * Length(FIn);
      if k > FPar.BlockSize then k := FPar.BlockSize;
      if k > Length(FIn) then SetLength(FIn, k);
    end;
    // (FIn may be longer than the block: the capital-converted buffer of the last block)
    k := Min(SizeInt(Length(FIn)), FPar.BlockSize) - FInLen;
    if k > Count then k := Count;
    Move(Buf^, FIn[FInLen], k);
    Inc(FInLen, k);
    Inc(Buf, k);
    Dec(Count, k);
    if FInLen = FPar.BlockSize then FlushBlock;
  end;
end;

procedure TDictEncStage.DoFinish;
begin
  FlushBlock;
end;

{ ---------------- decoder ---------------- }

constructor TDictStage.Create(ASource: TInStage; ABlockSize: SizeInt);
begin
  inherited Create(ASource);
  FBlockSize := ABlockSize;
  if (FBlockSize <= 0) or (FBlockSize > DICT_MAX_BLOCK) then FBlockSize := DICT_MAX_BLOCK;
end;

function TDictStage.RdByte: Byte;
begin
  Source.ReadExact(@Result, 1);
end;

function TDictStage.RdVInt: QWord;
var
  b: Byte;
  Sh: Integer;
begin
  Result := 0;
  Sh := 0;
  repeat
    b := RdByte;
    if Sh > 56 then Corrupt('dict: invalid number');
    Result := Result or (QWord(b and $7F) shl Sh);
    Inc(Sh, 7);
  until b and $80 = 0;
end;

function TDictStage.NextBlock: Boolean;
var
  b, Mode: Byte;
  Len, NW2, DictLen, CodedLen: QWord;
  N1, NP, HasEsc, HasCap, Flags, i, k, NWords: SizeInt;
  CapB: Byte;
  TLen, Rem: QWord;
  Left: SizeInt;
  cq, ce: PByte;
  pw, sh: SizeInt;
  Codes: array[0..255] of Byte;
  Kind: array[0..255] of Byte;          // 0 literal, 1 one-byte code, 2 prefix, 3 escape
  Idx: array[0..255] of Word;           // entry (kind 1) or prefix number (kind 2)
  WOff: array of LongWord;
  WLen: array of Byte;
  Dict: PByte;
  q, qe, d, de, s: PByte;
  w: SizeInt;
  L: Integer;
begin
  if not Source.ReadExactOrEof(@b, 1) then Exit(False);
  if not FStarted then
  begin
    if b <> DICT_STREAM_VERSION then Corrupt('dict: unknown stream version');
    FStarted := True;
    if not Source.ReadExactOrEof(@b, 1) then Exit(False);
  end;
  Len := b and $7F;
  if b and $80 <> 0 then Len := Len or (RdVInt shl 7);
  if (Len = 0) or (Len > QWord(FBlockSize)) then Corrupt('dict: invalid block size');
  Mode := RdByte;
  if Length(FOut) < SizeInt(Len) + DICT_MAX_ENTRY + 8 then
  begin
    FOut := nil;
    SetLength(FOut, SizeInt(Len) + DICT_MAX_ENTRY + 8);   // at most the block size of the method
  end;
  if Mode = 0 then
  begin
    Source.ReadExact(@FOut[0], Len);
    FLen := Len;
    FPos := 0;
    Exit(True);
  end;
  if Mode <> 1 then Corrupt('dict: invalid block mode');
  N1 := RdByte;
  NP := RdByte;
  Flags := RdByte;
  HasEsc := Flags and 1;
  HasCap := (Flags shr 1) and 1;
  if (Flags > 3) or (N1 + NP + HasEsc > 256) or (N1 + NP = 0) then Corrupt('dict: invalid codes');
  FillChar(Kind, SizeOf(Kind), 0);
  for i := 0 to N1 + NP + HasEsc - 1 do
  begin
    Codes[i] := RdByte;
    if Kind[Codes[i]] <> 0 then Corrupt('dict: invalid codes');
    if i < N1 then begin Kind[Codes[i]] := 1; Idx[Codes[i]] := i; end
    else if i < N1 + NP then begin Kind[Codes[i]] := 2; Idx[Codes[i]] := i - N1; end
    else Kind[Codes[i]] := 3;
  end;
  TLen := Len;
  CapB := 0;
  if HasCap = 1 then
  begin
    CapB := RdByte;
    if Kind[CapB] <> 0 then Corrupt('dict: invalid codes');
    TLen := RdVInt;
    if (TLen <= Len) or (TLen > 2 * Len) then Corrupt('dict: invalid block');
  end;
  NW2 := RdVInt;
  if NW2 > QWord(NP) * 256 then Corrupt('dict: invalid dictionary');
  DictLen := RdVInt;
  NWords := N1 + SizeInt(NW2);
  if (DictLen > QWord(NWords) * (DICT_MAX_ENTRY + 2)) or (DictLen > Len + 2 * QWord(NWords)) then
    Corrupt('dict: invalid dictionary');
  if Length(FDict) < SizeInt(DictLen) + 8 then SetLength(FDict, DictLen + 8);
  if DictLen > 0 then Source.ReadExact(@FDict[0], DictLen);
  // the entries, front-coded in each group (shared bytes, new bytes, the new bytes): expanded
  // into FWords (8 bytes of slack: entries are copied 8 bytes at a time)
  SetLength(WOff, NWords);
  SetLength(WLen, NWords);
  Dict := @FDict[0];
  k := 0;
  pw := 0;
  // first pass: the expanded size
  for w := 0 to NWords - 1 do
  begin
    if k + 2 > SizeInt(DictLen) then Corrupt('dict: invalid dictionary');
    sh := Dict[k];
    L := sh + Dict[k + 1];
    if ((sh > 0) and ((w = 0) or (w = N1) or (sh > WLen[w - 1]))) or (L < 2) or
       (L > DICT_MAX_ENTRY) or (Dict[k + 1] = 0) or (k + 2 + Dict[k + 1] > SizeInt(DictLen)) then
      Corrupt('dict: invalid dictionary');
    WLen[w] := L;
    Inc(pw, L);
    Inc(k, 2 + Dict[k + 1]);
  end;
  if k <> SizeInt(DictLen) then Corrupt('dict: invalid dictionary');
  if Length(FWords) < pw + 8 then
  begin
    FWords := nil;
    SetLength(FWords, pw + 8);
  end;
  k := 0;
  pw := 0;
  for w := 0 to NWords - 1 do
  begin
    sh := Dict[k];
    if sh > 0 then Move(FWords[WOff[w - 1]], FWords[pw], sh);
    Move(Dict[k + 2], FWords[pw + sh], Dict[k + 1]);
    WOff[w] := pw;
    Inc(pw, WLen[w]);
    Inc(k, 2 + Dict[k + 1]);
  end;
  Dict := @FWords[0];
  CodedLen := RdVInt;
  if CodedLen > 2 * TLen + 16 then Corrupt('dict: invalid block');
  // the block is decoded into FOut (with the CAP bytes, then removed in place); the coded
  // text is read in chunks
  if Length(FOut) < SizeInt(TLen) + DICT_MAX_ENTRY + 8 then
  begin
    FOut := nil;
    SetLength(FOut, SizeInt(TLen) + DICT_MAX_ENTRY + 8);
  end;
  if Length(FIn) < DEC_CHUNK + 2 then SetLength(FIn, DEC_CHUNK + 2);
  d := @FOut[0];
  de := d + TLen;
  Rem := CodedLen;
  q := @FIn[0];
  qe := q;
  repeat
    // refill: what is left (at most the first byte of a two-byte code) goes to the front
    Left := qe - q;
    if Left > 0 then FIn[0] := q^;
    k := DEC_CHUNK;
    if QWord(k) > Rem then k := Rem;
    if k > 0 then Source.ReadExact(@FIn[Left], k);
    Dec(Rem, k);
    q := @FIn[0];
    qe := q + Left + k;
    if q = qe then Break;
    while q < qe do
    begin
      b := q^;
      if (Kind[b] >= 2) and (q + 1 >= qe) then
      begin
        if Rem = 0 then Corrupt('dict: damaged block');
        Break;
      end;
      Inc(q);
      case Kind[b] of
        0:
          begin
            if d >= de then Corrupt('dict: damaged block');
            d^ := b;
            Inc(d);
          end;
        1, 2:
          begin
            if Kind[b] = 1 then w := Idx[b]
            else
            begin
              w := N1 + SizeInt(Idx[b]) * 256 + q^;
              Inc(q);
              if w >= NWords then Corrupt('dict: damaged block');
            end;
            L := WLen[w];
            if L > de - d then Corrupt('dict: damaged block');
            s := Dict + WOff[w];
            // (FOut has DICT_MAX_ENTRY + 8 bytes of slack, the entries 8)
            PQWord(d)^ := PQWord(s)^;
            if L > 8 then
            begin
              k := 8;
              repeat
                PQWord(d + k)^ := PQWord(s + k)^;
                Inc(k, 8);
              until k >= L;
            end;
            Inc(d, L);
          end;
        3:
          begin
            if d >= de then Corrupt('dict: damaged block');
            d^ := q^;
            Inc(q);
            Inc(d);
          end;
      end;
    end;
  until (Rem = 0) and (q >= qe);
  if d <> de then Corrupt('dict: damaged block');
  if HasCap = 1 then
  begin
    // the capitals, in place (the text only gets shorter)
    cq := @FOut[0];
    ce := cq + TLen;
    d := @FOut[0];
    de := d + Len;
    while cq < ce do
    begin
      if d >= de then Corrupt('dict: damaged block');
      if cq^ = CapB then
      begin
        Inc(cq);
        if (cq >= ce) or not (cq^ in [97..122]) then Corrupt('dict: damaged block');
        d^ := cq^ - 32;
      end
      else
        d^ := cq^;
      Inc(cq);
      Inc(d);
    end;
    if d <> de then Corrupt('dict: damaged block');
  end;
  FLen := Len;
  FPos := 0;
  Result := True;
end;

function TDictStage.Read(Buf: PByte; Count: SizeInt): SizeInt;
begin
  while FPos >= FLen do
  begin
    if FEof then Exit(0);
    if not NextBlock then
    begin
      FEof := True;
      Exit(0);
    end;
  end;
  Result := FLen - FPos;
  if Result > Count then Result := Count;
  Move(FOut[FPos], Buf^, Result);
  Inc(FPos, Result);
end;

procedure InitTables;
var
  i: Integer;
begin
  for i := 0 to 255 do IsBl[i] := 0;
  IsBl[0] := 1; IsBl[9] := 1; IsBl[10] := 1; IsBl[13] := 1; IsBl[32] := 1;
  for i := 0 to 255 do
    if i in [65..90] then CapCls[i] := CC_UP
    else if i in [97..122] then CapCls[i] := CC_LOW
    else CapCls[i] := 0;
end;

initialization
  InitTables;
end.

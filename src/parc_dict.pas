{ dict: dictionary preprocessor for text (PArc's own code, MIT; nothing from FreeArc).

  Frequent strings of a block are replaced by codes of one or two bytes taken from byte values
  the block does not use (or uses rarely: those are then escaped), so the back end (LZMA, PPMd,
  BWT, CM) sees shorter text with the same structure. The dictionary is built per block and
  sent in front of it. The decoder only expands codes; every choice is the encoder's.

  Encoder, per block (default 64 MB, `b<mem>`):
   1. Runs: the block is cut into runs of blank bytes (space, tab, CR, LF, NUL) and runs of the
      other bytes (at most 255 bytes; longer runs are cut). Entries never cross a run boundary.
      Distinct runs are counted in a hash table.
   2. Candidates: the prefixes of the distinct runs, counted with the runs' counts (a prefix is
      only extended while it has been seen at least twice, so unique strings cost little).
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
   5. The block is written by copying each run's coding (cached per distinct run seen twice).
   The parameters depend on the back end that follows dict in the method chain (LZ, context
   model or BWT): see ProfileFor. A block that does not shrink to N % (`N%`) is stored.
  Integer arithmetic only, single-threaded: the output does not depend on the platform or the
  thread count.

  Stream (version 3, docs/formato/FORMATO-PARC.md §6.x): U8 version (3), then blocks until the
  end of the stream: VInt Len (1..block size), U8 mode: 0 = stored (Len bytes); 1 = coded:
    U8 N1 (one-byte codes), U8 NP (prefixes), U8 flags (bit 0: escape code present), the code
    bytes (N1 one-byte codes, NP prefixes, then the escape), VInt NW2 (two-byte entries,
    <= NP * 256), VInt DictLen, DictLen bytes: the N1 + NW2 entries, each U8 shared bytes with
    the previous entry of its group (0 for the first one of each group), U8 new bytes (>= 1,
    shared + new = 2..255), the new bytes; VInt CodedLen, CodedLen bytes of coded text:
    a one-byte code stands for its entry, a prefix p and a byte b for two-byte entry
    N1 + index(p) * 256 + b, the escape and a byte for that byte, any other byte for itself.
    The decoded block must be exactly Len bytes. }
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
  TDictProfile = (dpAuto, dpLz, dpCm, dpBwt);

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
    FOut: TBytes;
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

{ The profile for the stages that follow dict (empty: from the p flag). }
function ProfileFor(const Tail: string; PFlag: Boolean): TDictProfile;
function TuneFor(Profile: TDictProfile): TDictTune;

{ Codes a block; False if it is not worth it. Out gets the coded block (after the mode byte). }
function DictEncodeBlock(Inp: PByte; Len: SizeInt; const Tune: TDictTune; var Out: TBytes;
  out OutLen: SizeInt): Boolean;

implementation

uses
  Math, parc_bytes, parc_progress;

const
  MAX_RUN = 255;
  MIN_BLOCK = 64;

var
  GrowMin: LongInt = 2;
  DbgN: Integer = 0;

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
  Stages: TStringArray;
  k: Integer;
  nm: string;
begin
  Stages := LowerCase(Tail).Split(['+']);
  // the last stage that codes (filters in between do not change the kind)
  for k := High(Stages) downto 0 do
  begin
    nm := Stages[k];
    if Pos(':', nm) > 0 then nm := Copy(nm, 1, Pos(':', nm) - 1);
    if (nm = 'ppmd') or (nm = 'xppmd') or (nm = 'cm') then Exit(dpCm);
    if (nm = 'bwt') then Exit(dpBwt);
    if (nm = 'lzma') or (nm = 'plz') or (nm = 'eplz') or (nm = 'lz4') or (nm = '4x4') or
       (nm = 'storing') then Exit(dpLz);
  end;
  if PFlag then Result := dpCm else Result := dpLz;
end;

function TuneFor(Profile: TDictProfile): TDictTune;
begin
  // LZ back ends: many entries, two-byte codes for long strings
  Result.NP := 16;
  Result.C1 := 256;
  Result.C2 := 3 * 256;
  Result.CapL := 2 * 256;
  Result.CapL2 := MaxInt div 4;
  Result.DC := 77;
  Result.RareDiv := 26000;
  Result.MaxL := 64;
  Result.Rounds := 3;
  case Profile of
    dpCm:
      begin
        Result.NP := 2;
      end;
    dpBwt:
      begin
        Result.NP := 4;
      end;
  end;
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
  { Strings of the block (Off, Len) with a value; open addressing on the hash. }
  TStrTab = record
    Hs, Off: array of LongWord;
    Ln: array of Word;
    Val: array of LongInt;       // count, or entry index
    Aux: array of LongInt;
    Slot: array of LongInt;      // index + 1, 0 = empty
    Mask: LongWord;
    N, MaxN: SizeInt;
  end;

procedure STInit(var T: TStrTab; Bits: Integer; AMaxN: SizeInt);
begin
  T.Slot := nil;
  SetLength(T.Slot, SizeInt(1) shl Bits);
  T.Mask := (LongWord(1) shl Bits) - 1;
  T.N := 0;
  T.MaxN := AMaxN;
  SetLength(T.Hs, 1024); SetLength(T.Off, 1024); SetLength(T.Ln, 1024);
  SetLength(T.Val, 1024); SetLength(T.Aux, 1024);
end;

procedure STRehash(var T: TStrTab);
var
  i: SizeInt;
  s: LongWord;
begin
  T.Slot := nil;
  SetLength(T.Slot, 2 * (SizeInt(T.Mask) + 1));
  T.Mask := 2 * T.Mask + 1;
  for i := 0 to T.N - 1 do
  begin
    s := T.Hs[i] and T.Mask;
    while T.Slot[s] <> 0 do s := (s + 1) and T.Mask;
    T.Slot[s] := i + 1;
  end;
end;

function STFind(const T: TStrTab; Blk: PByte; Off: SizeInt; L: Integer; h: LongWord): SizeInt; inline;
var
  s: LongWord;
  k: LongInt;
begin
  s := h and T.Mask;
  repeat
    k := T.Slot[s];
    if k = 0 then Exit(-1);
    Dec(k);
    if (T.Hs[k] = h) and (T.Ln[k] = L) and (CompareByte(Blk[Off], Blk[T.Off[k]], L) = 0) then Exit(k);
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
    k := T.Slot[s];
    if k = 0 then Break;
    Dec(k);
    if (T.Hs[k] = h) and (T.Ln[k] = L) and (CompareByte(Blk[Off], Blk[T.Off[k]], L) = 0) then Exit(k);
    s := (s + 1) and T.Mask;
  until False;
  if T.N >= T.MaxN then Exit(-1);
  if T.N * 2 >= SizeInt(T.Mask) + 1 then
  begin
    STRehash(T);
    s := h and T.Mask;
    while T.Slot[s] <> 0 do s := (s + 1) and T.Mask;
  end;
  if T.N = Length(T.Hs) then
  begin
    k := 2 * T.N;
    SetLength(T.Hs, k); SetLength(T.Off, k); SetLength(T.Ln, k);
    SetLength(T.Val, k); SetLength(T.Aux, k);
  end;
  T.Slot[s] := T.N + 1;
  T.Hs[T.N] := h;
  T.Off[T.N] := Off;
  T.Ln[T.N] := L;
  T.Val[T.N] := 0;
  T.Aux[T.N] := 0;
  Result := T.N;
  Inc(T.N);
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

function DictEncodeBlock(Inp: PByte; Len: SizeInt; const Tune: TDictTune; var Out: TBytes;
  out OutLen: SizeInt): Boolean;
var
  Freq: array[0..255] of SizeInt;
  CodeB: array[0..255] of Byte;
  IsEsc: array[0..255] of Boolean;
  NCodes, NFree, NP, N1Max, N2Max, N1, NW2, Esc, RareThr: SizeInt;
  Runs, Cand, Ch: TStrTab;
  i, j, k, L, n, r, t, Lim, MaxL, MaxLCh: SizeInt;
  h: LongWord;
  e: SizeInt;
  Sel1, Sel2: array of LongInt;        // chosen entries (indices into Cand)
  NSel1, NSel2: SizeInt;
  Sc: TScoreArr;
  ET: TEntryText;
  PCode: TBytes;                       // coded form of the distinct runs seen twice
  POff: array of LongWord;
  PLen: array of Word;
  NPC: SizeInt;
  Tmp: array[0..2 * MAX_RUN + 8] of Byte;
  Codes1: array[0..255] of Byte;
  Pref: array[0..255] of Byte;
  DictStart, DictLen, CodedStart, Need: SizeInt;
  w, pw: LongInt;
  Ok: Boolean;

  { the prefixes of every chosen entry in Ch; Val = entry number (-1 = only a prefix) }
  procedure BuildChosen(NE: SizeInt; const Ids: array of LongInt);
  var
    x, z, id: SizeInt;
    hh: LongWord;
  begin
    STInit(Ch, 12, High(SizeInt));
    MaxLCh := 0;
    for x := 0 to NE - 1 do
    begin
      hh := HStep(FNV0, Inp[Cand.Off[Ids[x]]]);
      for z := 2 to Cand.Ln[Ids[x]] do
      begin
        hh := HStep(hh, Inp[Cand.Off[Ids[x]] + z - 1]);
        id := STAdd(Ch, Inp, Cand.Off[Ids[x]], z, HFinal(hh, z));
        if z < Cand.Ln[Ids[x]] then
        begin
          if Ch.Aux[id] = 0 then Ch.Aux[id] := -1;   // prefix
        end
        else
          Ch.Aux[id] := x + 1;                       // entry x
      end;
      if Cand.Ln[Ids[x]] > MaxLCh then MaxLCh := Cand.Ln[Ids[x]];
    end;
  end;

  { longest chosen entry at p[0..Avail): its number (Aux - 1) and length, or -1 }
  function Longest(p: SizeInt; Avail: SizeInt; out ML: SizeInt): SizeInt; inline;
  var
    z, id: SizeInt;
    hh: LongWord;
  begin
    Result := -1;
    ML := 0;
    if Avail < 2 then Exit;
    if Avail > MaxLCh then Avail := MaxLCh;
    hh := HStep(FNV0, Inp[p]);
    for z := 2 to Avail do
    begin
      hh := HStep(hh, Inp[p + z - 1]);
      id := STFind(Ch, Inp, p, z, HFinal(hh, z));
      if id < 0 then Break;
      if Ch.Aux[id] > 0 then
      begin
        Result := Ch.Aux[id] - 1;
        ML := z;
      end;
    end;
  end;

  { counts the strings starting at p (2..MaxL bytes, within Avail) with weight Wt: a string is
    only extended while the shorter one has been seen at least twice }
  procedure CountFrom(p, Avail: SizeInt; Wt: LongInt);
  var
    z, id: SizeInt;
    hh: LongWord;
  begin
    if Avail > MaxL then Avail := MaxL;
    if Avail < 2 then Exit;
    hh := HStep(FNV0, Inp[p]);
    for z := 2 to Avail do
    begin
      hh := HStep(hh, Inp[p + z - 1]);
      id := STAdd(Cand, Inp, p, z, HFinal(hh, z));
      if id < 0 then Break;
      Inc(Cand.Val[id], Wt);
      if Cand.Val[id] < GrowMin then Break;
    end;
  end;

  { selection from Cand.Val (counts) into Sel1/Sel2 }
  procedure Select;
  var
    x, m: SizeInt;
    v, c, ll: Int64;
  begin
    SetLength(Sc, Cand.N);
    m := 0;
    for x := 0 to Cand.N - 1 do
    begin
      c := Cand.Val[x];
      if c < 2 then Continue;
      ll := Int64(Cand.Ln[x]) * 256;
      v := c * Min(ll - Tune.C1, Int64(Tune.CapL)) - Int64(Tune.DC) * Cand.Ln[x];
      if v <= 0 then Continue;
      Sc[m].Score := v;
      Sc[m].Id := x;
      Inc(m);
    end;
    if m > 1 then SortScores(Sc, 0, m - 1);
    NSel1 := Min(m, N1Max);
    if GetEnvironmentVariable('DICT_DEBUG') = '2' then
      for x := 0 to Min(NSel1, 12) - 1 do
        WriteLn(StdErr, '  sel ', Sc[x].Score, ' ', Cand.Val[Sc[x].Id], ' ', Cand.Ln[Sc[x].Id], ' ', Copy(PChar(Inp + Cand.Off[Sc[x].Id]), 1, Cand.Ln[Sc[x].Id]));
    SetLength(Sel1, NSel1);
    for x := 0 to NSel1 - 1 do Sel1[x] := Sc[x].Id;
    // two-byte codes: the rest, by their own score
    n := 0;
    for x := NSel1 to m - 1 do
    begin
      c := Cand.Val[Sc[x].Id];
      ll := Int64(Cand.Ln[Sc[x].Id]) * 256;
      v := c * Max(Min(ll - Tune.C2, Int64(Tune.CapL2)), 0) - Int64(Tune.DC) * Cand.Ln[Sc[x].Id];
      if v <= 0 then Continue;
      Sc[n].Score := v;
      Sc[n].Id := Sc[x].Id;
      Inc(n);
    end;
    if n > 1 then SortScores(Sc, 0, n - 1);
    NSel2 := Min(n, N2Max);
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
          CountFrom(p, pe - p, Wt);
          Inc(p);
        end;
      end;
    end;
    // uses of the chosen entries replace what CountFrom found for them
    for x := 0 to NSel1 + NSel2 - 1 do Cand.Val[Ids[x]] := Use[x];
  end;

  { the coded form of Inp[p..pe) into Tmp; returns its length }
  function CodeRun(p, pe: SizeInt): SizeInt;
  var
    ml, en: SizeInt;
  begin
    Result := 0;
    while p < pe do
    begin
      en := Longest(p, pe - p, ml);
      if en >= 0 then
      begin
        if en < N1 then
        begin
          Tmp[Result] := Codes1[en];
          Inc(Result);
        end
        else
        begin
          Tmp[Result] := Pref[(en - N1) shr 8];
          Tmp[Result + 1] := Byte(en - N1);
          Inc(Result, 2);
        end;
        Inc(p, ml);
      end
      else
      begin
        if IsEsc[Inp[p]] then
        begin
          Tmp[Result] := Esc;
          Inc(Result);
        end;
        Tmp[Result] := Inp[p];
        Inc(Result);
        Inc(p);
      end;
    end;
  end;

  function RunEnd(p: SizeInt): SizeInt; inline;
  var
    c: Byte;
    q: SizeInt;
  begin
    c := IsBl[Inp[p]];
    q := p + MAX_RUN;
    if q > Len then q := Len;
    Result := p + 1;
    while (Result < q) and (IsBl[Inp[Result]] = c) do Inc(Result);
  end;

  function RunHash(p, pe: SizeInt): LongWord; inline;
  var
    hh: LongWord;
    q: SizeInt;
  begin
    hh := FNV0;
    for q := p to pe - 1 do hh := HStep(hh, Inp[q]);
    Result := HFinal(hh, pe - p);
  end;

begin
  Result := False;
  OutLen := 0;
  if Len < MIN_BLOCK then Exit;
  MaxL := Tune.MaxL;
  if GetEnvironmentVariable('DICT_DEBUG') = '3' then DbgN := 20;
  if GetEnvironmentVariable('DICT_GROW') <> '' then GrowMin := StrToInt(GetEnvironmentVariable('DICT_GROW'));
  if MaxL > DICT_MAX_ENTRY then MaxL := DICT_MAX_ENTRY;

  // 1. code bytes: unused values, then rare ones by count (escaped where they stand for
  //    themselves); one of them is kept for the escape
  FillChar(Freq, SizeOf(Freq), 0);
  for i := 0 to Len - 1 do Inc(Freq[Inp[i]]);
  RareThr := Len div Tune.RareDiv;
  NCodes := 0;
  for i := 0 to 255 do
    if Freq[i] = 0 then begin CodeB[NCodes] := i; Inc(NCodes); end;
  NFree := NCodes;
  for i := 1 to RareThr do
    for j := 0 to 255 do
      if Freq[j] = i then begin CodeB[NCodes] := j; Inc(NCodes); end;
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
  NP := Min(Tune.NP, NCodes div 2);
  N1Max := NCodes - NP;
  N2Max := NP * 256;

  // 2. distinct runs
  STInit(Runs, 16, 1 shl 22);
  i := 0;
  while i < Len do
  begin
    if (i and $FFFFF) = 0 then CheckCancel;
    j := RunEnd(i);
    if j - i >= 2 then
    begin
      e := STAdd(Runs, Inp, i, j - i, RunHash(i, j));
      if e >= 0 then Inc(Runs.Val[e]);
    end;
    i := j;
  end;
  if Runs.N = 0 then Exit;

  // candidates: prefixes of the distinct runs
  STInit(Cand, 16, 1 shl 23);
  for r := 0 to Runs.N - 1 do CountFrom(Runs.Off[r], Runs.Ln[r], Runs.Val[r]);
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

  // 4. output: header, dictionary, coded text
  Need := Len + Len div 2 + 4096 + (N1 + NW2) * (DICT_MAX_ENTRY + 2);
  if Length(Out) < Need then
  begin
    Out := nil;
    SetLength(Out, Need);
  end;
  n := 0;
  Out[n] := N1; Inc(n);
  Out[n] := NP; Inc(n);
  Out[n] := Ord(Esc >= 0); Inc(n);
  for i := 0 to N1 - 1 do begin Out[n] := Codes1[i]; Inc(n); end;
  for i := 0 to NP - 1 do begin Out[n] := Pref[i]; Inc(n); end;
  if Esc >= 0 then begin Out[n] := Esc; Inc(n); end;
  PutVInt(Out, n, NW2);
  // dictionary size first (front-coded within each group)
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
  PutVInt(Out, n, DictLen);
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
    Out[n] := k; Inc(n);
    Out[n] := Cand.Ln[w] - k; Inc(n);
    Move(Inp[Cand.Off[w] + k], Out[n], Cand.Ln[w] - k);
    Inc(n, Cand.Ln[w] - k);
  end;
  if n - DictStart <> DictLen then Exit;
  // coded text: each distinct run seen twice is coded once
  SetLength(POff, Runs.N);
  SetLength(PLen, Runs.N);
  SetLength(PCode, 1 shl 16);
  NPC := 0;
  for r := 0 to Runs.N - 1 do
  begin
    PLen[r] := 0;
    if Runs.Val[r] < 2 then Continue;
    L := CodeRun(Runs.Off[r], Runs.Off[r] + Runs.Ln[r]);
    if NPC + L > Length(PCode) then SetLength(PCode, 2 * Length(PCode) + L);
    Move(Tmp[0], PCode[NPC], L);
    POff[r] := NPC;
    PLen[r] := L;
    Inc(NPC, L);
  end;
  CodedStart := n + 10;                // room for the VInt CodedLen
  n := CodedStart;
  Lim := Length(Out) - 2 * MAX_RUN - 16;
  i := 0;
  while i < Len do
  begin
    if (i and $FFFFF) = 0 then CheckCancel;
    if n >= Lim then Exit;
    j := RunEnd(i);
    Ok := False;
    if j - i >= 2 then
    begin
      e := STFind(Runs, Inp, i, j - i, RunHash(i, j));
      if (e >= 0) and (Runs.Val[e] >= 2) then
      begin
        Move(PCode[POff[e]], Out[n], PLen[e]);
        Inc(n, PLen[e]);
        Ok := True;
      end;
    end;
    if not Ok then
    begin
      L := CodeRun(i, j);
      Move(Tmp[0], Out[n], L);
      Inc(n, L);
    end;
    i := j;
  end;
  L := n - CodedStart;
  if GetEnvironmentVariable('DICT_DEBUG') <> '' then
    WriteLn(StdErr, Format('dict: len %d codes %d (free %d) N1 %d NP %d NW2 %d runs %d cand %d dict %d coded %d esc %d',
      [Len, NCodes, NFree, N1, NP, NW2, Runs.N, Cand.N, DictLen, L, Esc]));
  j := DictStart + DictLen;
  PutVInt(Out, j, L);
  if j <> CodedStart then Move(Out[CodedStart], Out[j], L);
  n := j + L;
  OutLen := n;
  Result := n + 1 < Len;
end;

{ ---------------- encoder stage ---------------- }

constructor TDictEncStage.Create(ATarget: TOutStage; const Params: TStringArray);
begin
  inherited Create(ATarget);
  FPar := ParseDictParams(Params);
end;

procedure TDictEncStage.SetTail(const Tail: string);
begin
  FPar.Profile := ProfileFor(Tail, FPar.PFlag);
end;

procedure TDictEncStage.FlushBlock;
var
  H: TBytes;
  n, OutLen: SizeInt;
  Ok: Boolean;
  Pr: TDictProfile;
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
  Ok := DictEncodeBlock(@FIn[0], FInLen, TuneFor(Pr), FOut, OutLen);
  // MinCompression: the coded block must be at most N % of the input
  if Ok and (Int64(OutLen) * 100 > Int64(FInLen) * FPar.MinCompression) then Ok := False;
  if Ok then
  begin
    H[n] := 1; Inc(n);
    Emit(@H[0], n);
    Emit(@FOut[0], OutLen);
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
    k := Length(FIn) - FInLen;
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
  N1, NP, HasEsc, Flags, i, k, NWords: SizeInt;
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
  if (Flags > 1) or (N1 + NP + HasEsc > 256) or (N1 + NP = 0) then Corrupt('dict: invalid codes');
  FillChar(Kind, SizeOf(Kind), 0);
  for i := 0 to N1 + NP + HasEsc - 1 do
  begin
    Codes[i] := RdByte;
    if Kind[Codes[i]] <> 0 then Corrupt('dict: invalid codes');
    if i < N1 then begin Kind[Codes[i]] := 1; Idx[Codes[i]] := i; end
    else if i < N1 + NP then begin Kind[Codes[i]] := 2; Idx[Codes[i]] := i - N1; end
    else Kind[Codes[i]] := 3;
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
  if CodedLen > 2 * Len + 16 then Corrupt('dict: invalid block');
  if Length(FIn) < SizeInt(CodedLen) + 1 then
  begin
    FIn := nil;
    SetLength(FIn, CodedLen + 1);
  end;
  if CodedLen > 0 then Source.ReadExact(@FIn[0], CodedLen);
  q := @FIn[0];
  qe := q + CodedLen;
  d := @FOut[0];
  de := d + Len;
  while q < qe do
  begin
    b := q^;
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
            if q >= qe then Corrupt('dict: damaged block');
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
          if (q >= qe) or (d >= de) then Corrupt('dict: damaged block');
          d^ := q^;
          Inc(q);
          Inc(d);
        end;
    end;
  end;
  if d <> de then Corrupt('dict: damaged block');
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
end;

initialization
  InitTables;
end.

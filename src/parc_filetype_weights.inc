{ Weights of the '$text' score of parc_filetype: a logistic fit (weighted by the bytes at
  stake) on the sample corpus, see the header of parc_filetype.pas. H0/H1 in 1/256 bit per
  byte, the rest per 1024 bytes; the score is compared with TEXT_BIAS. }
  W_H0 = -204;
  W_H1 = -8;
  W_LETTERS = 409;
  W_HIT3 = -361;
  W_HIT5 = -44;
  W_MATCH = 235;
  TEXT_LETTER_STEP = 307;
  W_LETTER_STEP = 13518;
  TEXT_BIAS = -158029;
  W_SPACES = 0;
  W_CONTROLS = 0;
  // per level (the chains differ): added to TEXT_BIAS. From -m4 on (ppmd chains) text needs
  // a clearer score: in a solid block, borderline files (RTF with pictures, data tables with
  // words) cost ppmd more than they gain against the lzma chains (2026-12-18, against
  // FreeArc 0.67.1 on the text/prose/document/exe sets: text -m6 +2.72 % -> -0.11 %)
  TEXT_LEVEL_BIAS: array[1..9] of Int64 = (0, 0, 0, 50000, 50000, 50000, 50000, 50000, 50000);

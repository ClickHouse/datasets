-- Every non-coding RNA sequence in RNAcentral: rRNAs, tRNAs, miRNAs, lncRNAs, snoRNAs, ribozymes,
-- riboswitches - 61 million unique sequences merged from 59 expert databases.
--
-- One row per unique sequence (URS id). RNAcentral assigns one URS to each distinct sequence,
-- whatever and wherever it comes from; which databases, species and RNA types it is known as is
-- in rnacentral_xrefs. Retired sequences (no longer in any expert database) are kept with
-- active = false, as RNAcentral itself keeps them.
ATTACH TABLE datasets.rnacentral_sequences UUID '2ca5c7a7-4e56-56a5-b7ca-3baaf3eeb32b'
(
    urs String COMMENT 'RNAcentral id, URS + 10 hex digits',
    active Bool,
    description String COMMENT 'RNAcentral''s summary, e.g. "rRNA found in 1 taxa"',
    length UInt32,
    sequence_md5 FixedString(16) COMMENT 'MD5 of the sequence, RNAcentral''s own identity for it',
    sequence String CODEC(ZSTD(3)) COMMENT 'As RNA in DNA letters (T, not U), the way RNAcentral distributes it'
)
ENGINE = MergeTree
ORDER BY urs
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

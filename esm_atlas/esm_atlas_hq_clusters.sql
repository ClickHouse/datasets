-- The high-quality core of the ESM Atlas: proteins whose predicted structure is confident
-- (pLDDT > 0.7, pTM > 0.7), clustered at 30% sequence identity, one representative each, with its
-- sequence. About a third of these have no recognisable similarity to any protein of known
-- structure - the "dark matter" of protein space the atlas was built to show.
--
-- Join to esm_atlas_structures on id for the confidence scores.
ATTACH TABLE datasets.esm_atlas_hq_clusters UUID 'a5dbe06f-b0ea-5c2d-9cfc-925c9de16e60'
(
    id String COMMENT 'MGnify protein id of the cluster representative',
    length UInt32,
    sequence_md5 FixedString(16),
    sequence String CODEC(ZSTD(3))
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;

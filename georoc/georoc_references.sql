-- The papers GEOROC has transcribed: one row per reference id, as georoc_samples.citations and
-- georoc_values.citations name them.
--
-- From GEOROC's own list of all its references, https://georoc.eu/georoc/reference_list.csv, and
-- the "References:" section at the end of every precompiled file, merged (the list is a superset
-- of the files' sections in practice, but a file can be newer than the list). `reference` is the
-- text as GEOROC formats it - authors, title, journal, volume, [year], pages, and often a DOI and
-- a GeoReM id; `doi` and `year` are pulled out of it.
ATTACH TABLE datasets.georoc_references UUID '85a24a0e-733a-538c-adae-8082dfe9cdcd'
(
    id UInt32 COMMENT 'GEOROC''s reference id',
    reference String COMMENT 'the full reference as GEOROC writes it',
    doi String COMMENT 'from ''doi: ...'' in the reference; empty if none',
    year Nullable(UInt16) COMMENT 'from ''[yyyy]'' in the reference',
    source LowCardinality(String) COMMENT 'reference_list.csv, or the file whose References section had it'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

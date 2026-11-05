-- What each CVE says is vulnerable: 1.35 million vendor/product/version claims.
--
-- One row per version range a CNA listed, which is the grain anyone matching an inventory
-- against the catalogue actually wants.
--
--     SELECT vendor, product, count() FROM datasets.cve_affected
--     WHERE vendor != '' GROUP BY vendor, product ORDER BY count() DESC LIMIT 20
--
-- The version fields are prose as often as they are versions. The format allows a range
-- (`version` with `less_than`), a single affected version, or free text - '2026.2.3 and all
-- previous versions' is a real and common value. There is no version comparison that works
-- across all of them, which is why they are kept verbatim rather than parsed into something
-- that would be wrong a third of the time. `version_type` ('semver', 'custom', 'git', ...) is
-- the CNA's own hint about how to read them.
--
-- An entry with no versions still gets a row, with the version columns empty, because "this
-- product is affected" is a claim worth keeping even when nobody said which releases.
--
-- `default_status` INVERTS THE MEANING OF THE LIST. Where it is 'affected', the versions listed
-- are the exceptions that are safe; where it is 'unaffected', the listed versions are the
-- vulnerable ones. Reading the rows without it gets the answer backwards for about a quarter of
-- the records that set it.
ATTACH TABLE datasets.cve_affected UUID '05a6b801-0a7c-5140-9966-d12c1f1fb37e'
(
    cve_id String,
    cve_year UInt16,
    vendor String,
    product String,
    -- Package coordinates, where the CNA gave them instead of or beside vendor/product.
    package_name String,
    package_url String COMMENT 'purl, e.g. pkg:github/53AI/53AIHub',
    collection_url String,
    repo String,
    default_status LowCardinality(String) COMMENT '''affected'', ''unaffected'' or '''' - see above',
    -- One version claim. Any of these may be empty.
    version_status LowCardinality(String),
    version String,
    version_type LowCardinality(String),
    less_than String,
    less_than_or_equal String,
    platforms Array(LowCardinality(String)),
    cpes Array(String),
    modules Array(String),
    program_files Array(String)
)
ENGINE = ReplacingMergeTree
-- The whole set of rows for a CVE is replaced when its record is re-filed, so the sort key has
-- to identify a claim uniquely rather than just locate it.
ORDER BY (cve_year, cve_id, vendor, product, version, less_than, less_than_or_equal)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;

-- Every CVE ever issued: 413,350 records of the world's public vulnerability catalogue.
--
-- One row per CVE identifier, from the CVE Program's own record list - not a mirror of NVD, but
-- the upstream source both NVD and everyone else build on. The record as the CNA filed it is in
-- `record`, and the fields people actually query are flattened beside it.
--
--     -- The CVSS distribution of everything published this year.
--     SELECT cvss_severity, count() FROM datasets.cve
--     WHERE date_published >= '2026-01-01' GROUP BY cvss_severity ORDER BY count() DESC
--
-- A CVE is not a vulnerability report, it is a name. The record says who assigned the identifier
-- and when, what they said about it, and what products they listed. It does not say whether
-- anyone was ever attacked: for that, join [cve_kev](../cve/) for the ones CISA has seen
-- exploited in the wild, and [cve_epss](../cve/) for the daily probability that each one will be.
--
-- 18,630 OF THESE ARE REJECTED and they are kept on purpose. A rejected CVE is a withdrawn
-- identifier - a duplicate, or an issue that turned out not to be a vulnerability - and it stays
-- in the catalogue forever so that references to it can still be resolved. `state` is the filter:
-- almost every analysis wants `state = 'PUBLISHED'`, and a count of "CVEs in 2024" that forgets
-- it is 4.5% too high.
--
-- The CVSS columns are one score chosen out of several, because a record may carry four. A CNA
-- can file CVSS v2, v3.0, v3.1 and v4.0 at once, and CISA's enrichment programme adds more in an
-- ADP container. `cvss_*` here is the newest version available, preferring the CNA's own score
-- over an enricher's at the same version, and `cvss_source` says which container it came from.
-- Every score, including the ones not chosen, is in [cve_metrics](../cve/).
--
-- The SSVC columns are CISA's, not the CNA's. Stakeholder-Specific Vulnerability Categorization
-- is the decision model CISA publishes alongside the record: `ssvc_exploitation` is their reading
-- of whether exploitation is happening, and it is their judgement at the time they looked.
--
-- `record` IS THE WHOLE JSON AS FILED, about 10 KB a row. The CVE format has far more in it than
-- any flattening can carry - credits, timelines, workarounds, solutions, per-provider extensions -
-- and this keeps all of it reachable without going back to the source.
--
-- CVE Program / MITRE. Free to search, download and use per the CVE Program Terms of Use; see
-- cve/LICENSE-cve.txt.
ATTACH TABLE datasets.cve UUID '7fe6e4e9-c903-5d96-b298-1a7c582250e8'
(
    -- 'CVE-2026-28329'. Unique: one row per identifier.
    cve_id String,
    -- The year in the identifier, which is the year it was RESERVED, not published. A CVE-2024-
    -- identifier published in 2026 is ordinary and common.
    cve_year UInt16,
    -- The sequence number after the year. Not dense and not meaningful on its own.
    cve_sequence UInt32,
    state LowCardinality(String) COMMENT 'PUBLISHED or REJECTED',
    -- The CNA that assigned it: a short name like 'SolarWinds', 'Linux', 'mitre', 'GitHub_M'.
    assigner_short_name LowCardinality(String),
    assigner_org_id String,
    date_reserved DateTime64(3) COMMENT 'When the identifier was handed to the CNA',
    date_published DateTime64(3) COMMENT '0 for a record never published',
    date_updated DateTime64(3),
    date_rejected DateTime64(3),
    -- The CNA's own statement of when the issue became public, where they gave one. Often
    -- earlier than date_published.
    date_public DateTime64(3),
    title String,
    -- The English description. A record may carry several languages; this is the 'en' one, or
    -- the first if there is none.
    description String,
    description_lang LowCardinality(String),
    -- Weakness classification. Parallel arrays: cwe_ids[i] names cwe_names[i].
    cwe_ids Array(LowCardinality(String)),
    cwe_names Array(String),
    -- Attack patterns, where the CNA mapped them.
    capec_ids Array(LowCardinality(String)),
    -- The chosen score; see above. cvss_version is '4.0', '3.1', '3.0' or '2.0'.
    cvss_version LowCardinality(String),
    cvss_score Float32,
    cvss_severity LowCardinality(String),
    cvss_vector String,
    cvss_source LowCardinality(String) COMMENT '''cna'' or the ADP short name that supplied it',
    -- CISA's SSVC decision points, where their enrichment container carries them.
    ssvc_exploitation LowCardinality(String),
    ssvc_automatable LowCardinality(String),
    ssvc_technical_impact LowCardinality(String),
    -- Sizes of the child tables for this CVE, so the common "how detailed is this record"
    -- question needs no join.
    affected_count UInt32,
    reference_count UInt32,
    metric_count UInt32,
    -- The CNA's own tags, e.g. 'unsupported-when-assigned', 'disputed', 'exclusively-hosted-service'.
    cna_tags Array(LowCardinality(String)),
    -- The record exactly as filed, JSON. See above.
    record String,

    -- Full-text search over `record`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(record, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX record_text(record) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(record)) GRANULARITY 1
)
ENGINE = ReplacingMergeTree(date_updated)
-- Replacing on date_updated, because a CVE is amended in place: the hourly delta re-files the
-- whole record and the newer dateUpdated wins. Use FINAL, or accept that a CVE amended since the
-- last merge appears twice.
--
-- No PARTITION BY. The year leads the sort key - it is how the catalogue is organised, how
-- almost every question filters, and the column a partition key would have been.
ORDER BY (cve_year, cve_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;

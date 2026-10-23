-- Every link a CVE record points at: 1.3 million advisories, patches, bug trackers and writeups.
--
--     -- Where the evidence for CVEs actually lives.
--     SELECT domain(url) AS host, count() FROM datasets.cve_references
--     GROUP BY host ORDER BY count() DESC LIMIT 25
--
-- `tags` IS THE CNA'S OWN CLASSIFICATION of what is at the other end - 'patch', 'vendor-advisory',
-- 'exploit', 'third-party-advisory', 'mailing-list'. It is optional and uneven, so its absence
-- means "not tagged" rather than "not a patch".
--
-- `container` SAYS WHO ADDED THE LINK: 'cna' for the assigning authority, otherwise the short
-- name of the enricher that added it afterwards.
ATTACH TABLE datasets.cve_references UUID '49dde8a2-d86f-50f3-9bab-7cb2b79f6e59'
(
    cve_id String,
    cve_year UInt16,
    url String,
    name String COMMENT 'The link text, where the CNA gave one',
    tags Array(LowCardinality(String)),
    container LowCardinality(String)
)
ENGINE = ReplacingMergeTree
ORDER BY (cve_year, cve_id, url, container)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;

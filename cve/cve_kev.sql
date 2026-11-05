-- The CVEs CISA has seen exploited in the wild: 1,756 of 413,350.
--
-- The Known Exploited Vulnerabilities catalogue is the answer to the question the CVE list
-- cannot answer - not "is this bad in theory" but "is this being used against people now".
-- Four in a thousand CVEs are on it.
--
--     SELECT k.vendor_project, k.product, k.vulnerability_name, c.cvss_score
--     FROM datasets.cve_kev AS k
--     LEFT JOIN datasets.cve AS c ON c.cve_id = k.cve_id
--     WHERE k.known_ransomware_campaign_use = 'Known' ORDER BY k.date_added DESC
--
-- It is a US government remediation list, not a ranking of severity. An entry means CISA has
-- reliable evidence of active exploitation, and `due_date` is the deadline by which US federal
-- civilian agencies must patch it under Binding Operational Directive 22-01. Plenty of 9.8-rated
-- CVEs are not on it, and plenty of entries score below 7 - exploitation and severity are
-- different questions, which is the whole reason this table exists separately.
--
-- Absence is not evidence of safety. The catalogue records what CISA knows and has chosen to
-- publish; a CVE not on it may simply not have been seen yet. See [cve_epss](../cve/) for the
-- forward-looking version of the same question.
--
-- CISA, public domain as a work of the US government.
ATTACH TABLE datasets.cve_kev UUID '5f18526a-cf30-5ce5-b36c-46c8dd9070f5'
(
    cve_id String,
    vendor_project String,
    product String,
    vulnerability_name String,
    date_added Date COMMENT 'When CISA added it to the catalogue',
    short_description String,
    required_action String,
    due_date Date COMMENT 'The BOD 22-01 remediation deadline for US federal agencies',
    known_ransomware_campaign_use LowCardinality(String) COMMENT '''Known'' or ''Unknown''',
    notes String,
    cwes Array(LowCardinality(String))
)
ENGINE = ReplacingMergeTree
ORDER BY cve_id
SETTINGS disk = 'datasets', refresh_parts_interval = 300;

-- Every severity score on every CVE, including the ones the main table did not choose.
--
-- A record can carry CVSS v2, v3.0, v3.1 and v4.0 at once, and CISA's enrichment programme adds
-- its own in a separate container. [cve](../cve/) picks one; this has them all.
--
--     -- How far CNAs and CISA disagree when they both score the same CVE.
--     SELECT round(c.base_score - a.base_score, 1) AS delta, count()
--     FROM datasets.cve_metrics AS c
--     INNER JOIN datasets.cve_metrics AS a USING (cve_id, cvss_version)
--     WHERE c.container = 'cna' AND a.container != 'cna' GROUP BY delta ORDER BY delta
--
-- THE SCORES ARE NOT COMPARABLE ACROSS VERSIONS. CVSS v4.0 is not v3.1 recalibrated; a 7.5 in
-- one is not a 7.5 in the other, and the vector strings have different metrics entirely. Group
-- by cvss_version before comparing anything, and do not average across them.
--
-- SSVC IS NOT HERE. CISA's Stakeholder-Specific Vulnerability Categorization is a decision
-- model rather than a score - it has no base number to put in this table - and its three
-- decision points are already flattened onto [cve](../cve/) as ssvc_*. Keeping its entries here
-- would add several hundred thousand rows whose every column is empty.
--
-- THE DECOMPOSED COLUMNS ARE ONLY POPULATED WHERE THE CNA FILED THEM. Most records carry the
-- vector string and the base score and nothing else; the attack_vector / privileges_required
-- style columns are present on about a sixth. The vector string always has them, if you are
-- willing to parse it.
ATTACH TABLE datasets.cve_metrics UUID '45a6a56a-40c7-5ab3-b495-0468355837c0'
(
    cve_id String,
    cve_year UInt16,
    container LowCardinality(String) COMMENT '''cna'', or the ADP short name',
    cvss_version LowCardinality(String) COMMENT '''4.0'', ''3.1'', ''3.0'', ''2.0'', or '''' for a non-CVSS rating',
    base_score Float32,
    base_severity LowCardinality(String),
    vector_string String,
    -- Decomposed, where filed. v4.0 names differ from v3.x; both are mapped onto these.
    attack_vector LowCardinality(String),
    attack_complexity LowCardinality(String),
    privileges_required LowCardinality(String),
    user_interaction LowCardinality(String),
    scope LowCardinality(String),
    confidentiality_impact LowCardinality(String),
    integrity_impact LowCardinality(String),
    availability_impact LowCardinality(String),
    -- A non-CVSS rating, e.g. Red Hat's own severity. type names it, value carries it.
    other_type LowCardinality(String),
    other_value String
)
ENGINE = ReplacingMergeTree
ORDER BY (cve_year, cve_id, container, cvss_version)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;

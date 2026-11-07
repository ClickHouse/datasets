-- Which committees are authorised by which candidate.
--
-- A candidate can have several - a principal campaign committee, a joint fundraising
-- committee, an authorised committee for a different office - so this is the many-to-many
-- that fec_candidates.principal_committee only hints at.
ATTACH TABLE datasets.fec_candidate_committee_links UUID 'b8cc2135-6283-543d-ae17-0137d9282332'
(
    cycle UInt16,
    cand_id LowCardinality(String),
    cand_election_year UInt16,
    fec_election_year UInt16,
    cmte_id LowCardinality(String),
    committee_type LowCardinality(String),
    designation LowCardinality(String),
    linkage_id UInt64
)
ENGINE = MergeTree
ORDER BY (cand_id, cmte_id, cycle)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;

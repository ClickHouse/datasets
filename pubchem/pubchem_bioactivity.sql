-- Every measurement in every PubChem bioassay: which substance was tested in which experiment
-- and what happened.
--
-- This is the largest table here and the reason the dataset is worth having. Three hundred
-- million-odd outcomes from high-throughput screens, NCI tumour panels, toxicology batteries
-- and literature-curated assays, all keyed to a structure.
--
--     -- What is active against one target, and how strongly.
--     SELECT c.title, b.outcome, b.score
--     FROM datasets.pubchem_bioactivity AS b
--     INNER JOIN datasets.pubchem_compounds AS c ON c.cid = b.cid
--     WHERE b.aid = 1053197 AND b.outcome = 'Active' ORDER BY b.score DESC
--
-- **`outcome` is the depositor's verdict, not a threshold anyone agreed on.** 'Active',
-- 'Inactive', 'Inconclusive', 'Unspecified' and 'Probe' mean what the submitting lab decided
-- they mean, and the cut-off differs between assays by orders of magnitude. Comparing the
-- fraction active across assays measures the labs, not the chemistry.
--
-- `score` is PubChem's normalised 0-100 activity score and is comparable *within* an assay and
-- not between them. It is NULL far more often than it is set - most rows are a bare outcome.
--
-- The assay this row belongs to is in pubchem_assays, including its target protein, gene and
-- organism; `aid` is the join.
ATTACH TABLE datasets.pubchem_bioactivity UUID '431b4378-c871-558e-9f37-7cd591fdbb49'
(
    aid UInt32,                                 -- the assay; joins pubchem_assays
    sid UInt32,                                 -- the substance tested; joins pubchem_substances
    cid UInt32,                                 -- its structure; joins pubchem_compounds, 0 if none
    outcome LowCardinality(String),
    score Nullable(UInt16)
)
ENGINE = MergeTree
-- The assay leads, because a question is almost always about one experiment or one target's
-- worth of them, and an assay is one contiguous block of this table.
ORDER BY (aid, sid)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

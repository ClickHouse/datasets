-- The citation graph: one row per reference, from the citing work to the cited one.
--
-- About 5.5 billion edges, and the thing OpenAlex is most worth having for. Crossref's reference
-- lists are what publishers deposited, so a reference only has a DOI if the publisher put one
-- there; OpenAlex resolves both ends to its own ids, including works that have no DOI at all.
--
--     -- The hundred most cited works in the corpus.
--     SELECT referenced_work_id, count() AS citations FROM datasets.openalex_references
--     GROUP BY referenced_work_id ORDER BY citations DESC LIMIT 100
--
-- Both columns are bare W-numbers; join either to openalex_works.id. The sort key is the citing
-- work, so "what does this paper cite" is a seek and "who cites this paper" is a scan - the
-- projection below makes the second one a seek as well, at the cost of a second copy of two
-- integers, which is the cheapest projection in this collection.
ATTACH TABLE datasets.openalex_references UUID 'cdcc21c8-a817-508d-aa66-cd76e276c329'
(
    work_id UInt64,                             -- the citing work
    referenced_work_id UInt64,                  -- the work it cites
    PROJECTION by_cited
    (
        SELECT work_id, referenced_work_id
        ORDER BY (referenced_work_id, work_id)
    )
)
ENGINE = MergeTree
ORDER BY (work_id, referenced_work_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

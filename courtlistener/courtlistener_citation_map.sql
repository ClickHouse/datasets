-- Which opinion cites which: the whole of American case law as a directed graph.
--
-- One row an edge, both ends joining to courtlistener_opinions.id. `depth` is how many times
-- the citing opinion cites the cited one, so it is a weight and not a distance.
--
-- This is the table that makes the rest of the collection worth loading: a citation count is
-- in courtlistener_clusters already, but only the edges let you ask which case a line of
-- precedent actually runs through.
ATTACH TABLE datasets.courtlistener_citation_map UUID '960c137e-19bf-59b8-a318-c3ea2441e756'
(
    id UInt64,
    citing_opinion_id UInt64,
    cited_opinion_id UInt64,
    depth UInt32 COMMENT 'How many times the citing opinion cites it'
)
ENGINE = MergeTree
ORDER BY (citing_opinion_id, cited_opinion_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

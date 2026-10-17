-- Every scholarly work OpenAlex knows about: 465 million of them, and the graph they sit in.
--
-- OpenAlex is OurResearch's open catalogue of the scholarly record - the successor to Microsoft
-- Academic Graph, and CC0. One row is one work: an article, preprint, book, chapter, dataset,
-- dissertation or review, with its venue, its topic, its open-access status and the counts that
-- make it comparable to its peers.
--
--     -- Open access by year, as a share of everything published.
--     SELECT publication_year AS y, countIf(is_oa) / count() AS oa_share, count()
--     FROM datasets.openalex_works WHERE publication_year BETWEEN 2000 AND 2025 GROUP BY y ORDER BY y
--
-- WHAT IS AND IS NOT IN THIS TABLE. The source Parquet carries about fifty columns, several of
-- them large nested arrays, and 744 GB of the 800 GB snapshot is this one entity. Putting all of
-- it in one table would make every query pay for the parts it does not want, so the three biggest
-- arrays live beside it instead and join on `id`:
--
--   openalex_references    referenced_works    ~5.5 billion citation edges
--   openalex_authorships   authorships         ~1.6 billion work-author-institution rows
--   openalex_abstracts     abstract_inverted_index   36% of the snapshot's bytes on its own
--
-- That split costs nothing to build. ClickHouse prunes Parquet columns, so reading `id` and
-- `referenced_works` from a 1,020 MiB file moves 49 MiB and reading `id` alone moves 7 MiB -
-- measured. Four tables from four passes cost about one full read of the source, not four.
--
-- `id` is the numeric part of the OpenAlex URL: https://openalex.org/W2741809807 becomes
-- 2741809807. The prefix letter is the entity type and is the same for every row of a table, so
-- storing the URL would be thirty bytes a row to repeat a constant - and on a five billion row
-- citation table that is the difference between a join that fits in memory and one that does not.
ATTACH TABLE datasets.openalex_works UUID '682c1417-ac83-5794-abc8-70c26a9882dc'
(
    id UInt64,                                  -- W-number; prepend https://openalex.org/W to link
    doi String,                                 -- bare DOI, '' where the work has none (10% of them)
    title String,
    type LowCardinality(String),                -- article, preprint, book-chapter, dataset, review, …
    publication_date Nullable(Date32),          -- Date32: the corpus reaches back to the 1500s
    publication_year Int16,
    language LowCardinality(String),
    -- The venue, flattened from primary_location.source. Join openalex_sources on source_id.
    source_id UInt64,
    source_name String,
    source_type LowCardinality(String),         -- journal, repository, conference, book series, …
    publisher_name String,
    -- Topic, flattened from primary_topic. The hierarchy is topic < subfield < field < domain and
    -- openalex_topics carries all four.
    topic_id UInt32,
    topic_name LowCardinality(String),
    topic_score Float32,
    -- Open access, from the open_access struct.
    is_oa Bool,
    oa_status LowCardinality(String),           -- gold, green, hybrid, bronze, closed, diamond
    oa_url String,                              -- best_oa_location.pdf_url, '' if none
    -- Counts. referenced_works_count and authors_count are OpenAlex's own, kept beside the
    -- exploded tables so that a disagreement between them is visible rather than assumed away.
    cited_by_count UInt32,
    referenced_works_count UInt32,
    authors_count UInt16,
    institutions_distinct_count UInt16,
    countries_distinct_count UInt8,
    locations_count UInt8,
    -- Field-weighted citation impact: citations relative to works of the same age, type and field.
    -- NULL where OpenAlex has not computed one, which is most works younger than two years.
    fwci Nullable(Float32),
    is_retracted Bool,
    is_paratext Bool,                           -- front matter, indexes, editorial boards
    has_fulltext Bool,
    volume String,
    issue String,
    first_page String,
    last_page String,
    created_date Date,
    updated_date Date,                          -- the snapshot partitions on this; see lib.sh
    -- A DOI lookup is the other half of every question here and the sort key cannot serve it.
    INDEX doi_bf doi TYPE bloom_filter(0.01) GRANULARITY 4
)
ENGINE = MergeTree
-- PARTITION BY the decade of publication, not by updated_date. The snapshot is partitioned by when
-- OpenAlex last touched a record, which is an artefact of their pipeline and useless to a reader;
-- publication year is what every query filters on. A decade rather than a year because the corpus
-- runs from the 1500s and a partition per year would be five hundred of them, most holding a
-- handful of rows - and because the load unit here is a source file, which spans all of them, so
-- the partition cannot be the unit of recovery anyway. drop_parts_of handles that.
PARTITION BY intDiv(toInt32(publication_year), 10)
ORDER BY (publication_year, source_id, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

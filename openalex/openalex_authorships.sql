-- Who wrote what, and from where: one row per (work, author) pair, about 1.6 billion of them.
--
-- OpenAlex disambiguates authors across name variants and affiliations, which is the hard part and
-- the reason this is more useful than a list of name strings. `author_id` is stable; join it to
-- openalex_authors. `raw_author_name` is what the paper actually printed, kept beside it because
-- disambiguation is a guess and the printed name is evidence.
--
--     -- An institution's output by year, through its authors' works.
--     SELECT w.publication_year AS y, uniqExact(a.work_id) AS works
--     FROM datasets.openalex_authorships AS a
--     JOIN datasets.openalex_works AS w ON w.id = a.work_id
--     WHERE has(a.institution_ids, 1298899394) GROUP BY y ORDER BY y
ATTACH TABLE datasets.openalex_authorships UUID 'a65497fa-2522-5510-93ce-7b309e93a7e9'
(
    work_id UInt64,
    author_position UInt16,                     -- 1-based, in the order the paper lists them
    author_id UInt64,                           -- 0 where OpenAlex could not resolve one
    raw_author_name String,                     -- as printed on the work
    -- An author may be affiliated to several institutions on one paper, so this is an array. Join
    -- each element to openalex_institutions.id.
    institution_ids Array(UInt64),
    countries Array(LowCardinality(String)),    -- ISO-3166 alpha-2, as OpenAlex resolved them
    is_corresponding Bool,
    INDEX author_bf author_id TYPE bloom_filter(0.01) GRANULARITY 4
)
ENGINE = MergeTree
ORDER BY (work_id, author_position)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

-- 269 thousand venues: journals, repositories, conference series and book series.
--
-- `host_organization_name` is the publisher for a journal and the hosting institution for a
-- repository, which is why it is one column rather than two.
ATTACH TABLE datasets.openalex_sources UUID '0ec9799e-ed07-57b9-bc36-c6b9dcd64ed3'
(
    id UInt64,                                  -- S-number
    display_name String,
    type LowCardinality(String),                -- journal, repository, conference, ebook platform, …
    issn_l String,                              -- the linking ISSN, '' for a repository
    issn Array(String),
    host_organization_id UInt64,
    host_organization_name String,
    country_code LowCardinality(String),
    is_oa Bool,
    is_in_doaj Bool,                            -- listed in the Directory of Open Access Journals
    works_count UInt32,
    oa_works_count UInt32,
    cited_by_count UInt64,
    h_index UInt32,
    apc_usd UInt32,                             -- article processing charge, 0 where none is listed
    homepage_url String,
    first_publication_year Int16,
    last_publication_year Int16,
    updated_date Date
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

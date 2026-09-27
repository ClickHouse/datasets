-- Every request to the SEC's EDGAR filing system: who fetched which company filing, when. A rare
-- public record of what people actually read, rather than what was published.
-- The IP is anonymised at source - the last octet is replaced by three letters - so a client can be
-- followed within the archive but not identified.
ATTACH TABLE datasets.edgar_logs UUID 'fbe91282-b2a7-5b1b-8082-6dc64de09319'
(
    time DateTime,
    ip String,                        -- '101.81.133.jja': the final octet is anonymised
    cik UInt64,                       -- the filer's Central Index Key
    accession String,                 -- the filing
    extention String,                 -- the document within it (the SEC's spelling)
    code UInt16,                      -- HTTP status
    size UInt64,
    idx Bool,                         -- an index page rather than a document
    norefer Bool,
    noagent Bool,
    find UInt8,                       -- how the request arrived
    crawler Bool,
    browser LowCardinality(String)
)
ENGINE = MergeTree
-- No PARTITION BY. A month is not a useful unit to read - `ORDER BY (time, ...)` already puts a day
-- in one place - and it was only ever here so that an interrupted load could throw away the month
-- holding its half-written day. `edgar_logs_days` and `drop_parts_of` do that a day at a time now,
-- and a partition per month is 172 more sets of objects to create, merge and delete on storage that
-- serialises every one of those behind a single lock.
ORDER BY (time, cik)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';

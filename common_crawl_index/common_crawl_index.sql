-- Every URL capture Common Crawl has made since 2013: one row per fetch, from the columnar URL
-- index (cc-index-table) of every monthly crawl.
--
-- A crawl is 2-3.5 billion fetched pages (subset 'warc'), and since CC-MAIN-2016-36 also the
-- robots.txt fetches ('robotstxt') and the redirects, 404s and other non-200 answers
-- ('crawldiagnostics'). Each row says what was fetched, when, what came back, and where the
-- record sits in Common Crawl's WARC files - so a row is also a pointer to the archived page:
--
--     curl -r <offset>-<offset + length - 1> https://data.commoncrawl.org/<warc_filename> | gzip -d
--
-- Sorted by registered domain and then SURT, so everything Common Crawl ever fetched from one
-- site is a contiguous range:
--
--     SELECT crawl, count() FROM datasets.common_crawl_index
--     WHERE url_host_registered_domain = 'clickhouse.com' GROUP BY crawl ORDER BY crawl
--
-- A host lookup goes through its domain too: add `url_host_registered_domain = ...` next to
-- `url_host_name = ...` and the index does the rest.
--
-- Columns that the source added over the years are NULL in the crawls written before them:
-- content_charset and content_languages from CC-MAIN-2018-39, fetch_redirect and
-- content_truncated from CC-MAIN-2019-47, warc_record_id from CC-MAIN-2026-30.
--
-- Common Crawl Foundation, https://commoncrawl.org - Common Crawl Terms of Use
-- (https://commoncrawl.org/terms-of-use, shipped as LICENSE-common-crawl-terms-of-use.txt).
ATTACH TABLE datasets.common_crawl_index UUID 'a440ba00-5547-5b3a-8bd8-1f3001c4d8e1'
(
    url_host_registered_domain String COMMENT 'Registered domain by the Public Suffix List (ICANN section), e.g. example.co.uk; empty for IP addresses and hosts with no registrable domain',
    url_surtkey String COMMENT 'Sort-friendly URI Reordering Transform of the URL: com,example)/path?query, lower-cased, www stripped' CODEC(ZSTD(3)),
    fetch_time DateTime('UTC') COMMENT 'When the URL was fetched',
    url String COMMENT 'The URL as fetched' CODEC(ZSTD(3)),
    url_host_name String COMMENT 'Host name of the URL' CODEC(ZSTD(3)),
    url_host_tld LowCardinality(Nullable(String)) COMMENT 'Last label of the host name',
    url_host_registry_suffix LowCardinality(Nullable(String)) COMMENT 'Public suffix (ICANN section of the Public Suffix List), e.g. co.uk',
    url_host_private_suffix LowCardinality(Nullable(String)) COMMENT 'Public suffix including the private section of the list, e.g. blogspot.com',
    url_host_private_domain Nullable(String) COMMENT 'Registered domain by the private section too, e.g. someone.blogspot.com' CODEC(ZSTD(3)),
    url_protocol LowCardinality(String) COMMENT 'http or https',
    url_port Nullable(Int32) COMMENT 'Explicit port in the URL, NULL when there is none',
    url_path String COMMENT 'Path of the URL' CODEC(ZSTD(3)),
    url_query Nullable(String) COMMENT 'Query string of the URL, without the ?' CODEC(ZSTD(3)),
    fetch_status UInt16 COMMENT 'HTTP status code of the fetch',
    fetch_redirect Nullable(String) COMMENT 'Location of a redirect (crawldiagnostics); from CC-MAIN-2019-47' CODEC(ZSTD(3)),
    content_digest Nullable(String) COMMENT 'SHA-1 of the payload, base32: equal digests are identical content' CODEC(ZSTD(3)),
    content_mime_type LowCardinality(Nullable(String)) COMMENT 'Content-Type as the server sent it',
    content_mime_detected LowCardinality(Nullable(String)) COMMENT 'MIME type detected from the content (Apache Tika)',
    content_charset LowCardinality(Nullable(String)) COMMENT 'Character set detected; from CC-MAIN-2018-39',
    content_languages LowCardinality(Nullable(String)) COMMENT 'Languages detected (ISO 639-3, comma separated, most prominent first); from CC-MAIN-2018-39',
    content_truncated LowCardinality(Nullable(String)) COMMENT 'Why the payload was cut short (length, time, disconnect); NULL when it was not, and before CC-MAIN-2019-47',
    warc_filename LowCardinality(String) COMMENT 'Path of the WARC file holding the record, relative to https://data.commoncrawl.org/',
    warc_record_offset UInt32 COMMENT 'Byte offset of the record in the WARC file',
    warc_record_length UInt32 COMMENT 'Compressed length of the record in bytes',
    warc_record_id Nullable(UUID) COMMENT 'WARC-Record-ID of the record (the urn:uuid); from CC-MAIN-2026-30',
    crawl LowCardinality(String) COMMENT 'Crawl identifier, e.g. CC-MAIN-2026-47',
    subset LowCardinality(String) COMMENT 'warc (successful fetches), robotstxt or crawldiagnostics (redirects, 404s and other non-200 answers)'
)
ENGINE = MergeTree
ORDER BY (url_host_registered_domain, url_surtkey, fetch_time)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

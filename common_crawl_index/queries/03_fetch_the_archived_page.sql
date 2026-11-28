-- Every capture of one URL, with the command that fetches the archived response itself. A row is
-- a pointer into Common Crawl's WARC files: the record is `length` bytes at `offset` in
-- `warc_filename`, gzipped on its own, so one HTTP range request returns the WARC headers, the
-- HTTP headers and the page exactly as the crawler saw them. Equal content_digest values are
-- byte-identical payloads, which makes "when did this page last change" a GROUP BY.
--
-- Naming the domain as well as the URL is what makes this fast: the URL alone is not in the
-- sort key, the domain is.
SELECT
    crawl,
    fetch_time,
    subset,
    fetch_status,
    content_digest,
    content_languages,
    format('curl -s -r {}-{} https://data.commoncrawl.org/{} | gzip -dc',
           warc_record_offset, warc_record_offset + warc_record_length - 1, warc_filename) AS fetch_command
FROM common_crawl_index
WHERE url_host_registered_domain = 'clickhouse.com'
  AND url_surtkey = 'com,clickhouse)/'
ORDER BY fetch_time;

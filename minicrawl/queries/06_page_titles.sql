-- Search the raw crawl: pages mentioning ClickHouse in their HTML.
SELECT domain, title FROM minicrawl_processed WHERE date = (SELECT max(date) FROM minicrawl_processed) AND positionCaseInsensitive(converted_content, 'clickhouse') > 0 ORDER BY rank LIMIT 1000;

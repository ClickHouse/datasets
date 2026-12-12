-- Rank history of a website.
SELECT date, rank FROM tranco WHERE domain = 'clickhouse.com' ORDER BY date
FORMAT Chart;

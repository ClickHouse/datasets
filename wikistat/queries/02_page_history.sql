-- Daily views of one page over the years (primary key lookup on path).
SELECT toDate(time) AS day, sum(hits) AS views FROM wikistat WHERE project = 'en' AND path = 'ClickHouse' GROUP BY day ORDER BY day
FORMAT Chart;

-- Rank history of one domain (primary key lookup).
SELECT date, rank FROM cisco_umbrella WHERE domain = 'clickhouse.com' ORDER BY date
FORMAT Chart;

-- Market share of web servers among the top million sites (latest crawl).
SELECT server, count() AS sites, round(sites / sum(sites) OVER () * 100, 2) AS percent FROM minicrawl WHERE date = (SELECT max(date) FROM minicrawl) AND success GROUP BY server ORDER BY sites DESC LIMIT 1000;

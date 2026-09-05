-- HTTPS, HSTS and HTTP/2 adoption by rank bucket.
SELECT pow(10, ceil(log10(rank))) AS rank_bucket, count() AS sites, round(avg(is_https) * 100, 1) AS https_percent, round(avg(has_hsts) * 100, 1) AS hsts_percent, round(countIf(http_version = '2') / count() * 100, 1) AS http2_percent
FROM minicrawl_processed WHERE date = (SELECT max(date) FROM minicrawl_processed) AND success GROUP BY rank_bucket ORDER BY rank_bucket;

-- Coverage: how much of each product's metric universe GLAM actually aggregates.
SELECT r.product, r.channel,
       count() AS metrics_asked,
       countIf(r.rows_loaded > 0) AS with_data,
       round(100 * countIf(r.rows_loaded > 0) / count(), 1) AS pct_aggregated,
       formatReadableQuantity(sum(r.rows_loaded)) AS rows
FROM glam_requests AS r FINAL
GROUP BY r.product, r.channel ORDER BY r.product, r.channel;

-- The images, mostly screenshots, by type. To save one: SELECT image ... FORMAT RawBLOB.
SELECT
    type,
    count() AS images,
    uniqExact(trace_id) AS traces,
    formatReadableSize(sum(bytes)) AS size,
    formatReadableSize(quantile(0.5)(bytes)) AS median_size
FROM commontraces_images
GROUP BY type
ORDER BY images DESC;

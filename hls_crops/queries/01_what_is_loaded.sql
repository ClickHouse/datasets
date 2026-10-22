-- What is in the table, and how much of it is imagery.
--
-- 3,854 chips, each a 224 x 224 pixel square of the United States at 30 m, seen three times in
-- 2022 - and beside each, a crop label for every one of its 50,176 pixels. The split is the
-- authors': 80% training, 20% validation.
SELECT
    split,
    count() AS chips,
    formatReadableSize(sum(length(image))) AS imagery,
    formatReadableSize(sum(length(mask))) AS labels,
    round(count() * 50176 * 0.09 / 100, 1) AS km2_covered,
    round(min(lat), 2) AS south,
    round(max(lat), 2) AS north,
    round(min(lon), 2) AS west,
    round(max(lon), 2) AS east
FROM hls_crops
GROUP BY split
ORDER BY chips DESC;

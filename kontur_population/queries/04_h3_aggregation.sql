-- Aggregate to coarser H3 resolution 4 using the H3 functions and find the most populated cells.
SELECT h3ToParent(h3_index, 4) AS parent, round(sum(population)) AS population, h3ToGeo(parent) AS center FROM kontur_population GROUP BY parent ORDER BY population DESC LIMIT 1000;

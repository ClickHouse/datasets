-- GNoME's discovery rounds. Each material's calculation directory names the generation campaign that
-- proposed it (structural substitutions, random structure search, later active-learning rounds), so the
-- yield of each pipeline can be read straight off the paths.
SELECT
    splitByChar('/', data_directory)[6] AS campaign,
    count() AS materials,
    countIf(e_above_hull = 0) AS on_hull,
    round(avg(nelements), 2) AS avg_elements,
    round(median(nsites), 1) AS median_sites
FROM datasets.gnome
WHERE data_directory != ''
GROUP BY campaign
ORDER BY materials DESC
LIMIT 1000;

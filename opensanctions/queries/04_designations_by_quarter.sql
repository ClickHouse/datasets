-- New sanctions designations each quarter since 2014, and the countries of those designated.
-- Every listing is a Sanction entity pointing at the listed entity; its listingDate (or its
-- startDate where there is none) is when the authority listed it.
--
-- Russia leads almost every quarter since Crimea in 2014, and the first quarter of 2022 is the
-- largest on record (7,056 designations), with a second wave at the end of the year. Only the
-- listings still in force are in the data, so earlier years are undercounted by everything that
-- has been delisted since; an empty country is an entity with none recorded.
WITH (SELECT groupArray(name) FROM opensanctions_datasets WHERE has(tags, 'list.sanction')) AS sanction_lists
SELECT
    toStartOfQuarter(listed) AS quarter,
    count() AS designations,
    topK(3)(country) AS mostly,
    bar(designations, 0, 7500, 40) AS chart
FROM
(
    SELECT
        toDate32OrNull(substring(arrayMin(arrayConcat(s.properties['listingDate'], s.properties['startDate'])), 1, 10)) AS listed,
        t.properties['country'][1] AS country
    FROM opensanctions_entities AS s
    JOIN opensanctions_entities AS t ON t.id = s.properties['entity'][1]
    WHERE s.schema = 'Sanction' AND hasAny(s.datasets, sanction_lists)
)
WHERE listed BETWEEN '2014-01-01' AND today()
GROUP BY quarter
ORDER BY quarter;

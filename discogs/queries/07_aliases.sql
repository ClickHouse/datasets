-- Artists with the most aliases. Dance music in particular is built on them - one producer, a dozen
-- names, each for a different label or sound.
SELECT
    name,
    length(aliases) AS aliases,
    length(groups) AS groups,
    arrayStringConcat(arrayMap(x -> x.2, arraySlice(aliases, 1, 8)), ', ') AS some_of_them
FROM discogs_artists
ORDER BY aliases DESC
LIMIT 30;

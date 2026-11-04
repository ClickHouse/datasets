-- Artists with the most aliases. Dance music in particular is built on them - one producer, a dozen
-- names, each for a different label or sound.
SELECT
    name,
    length(aliases) AS alias_count,
    length(groups) AS group_count,
    arrayStringConcat(arrayMap(x -> x.2, arraySlice(aliases, 1, 8)), ', ') AS some_of_them
FROM discogs_artists
ORDER BY alias_count DESC
LIMIT 1000;

-- 91,002 projects point at a homepage that no longer answers, and 44,478 of those point at
-- GitHub.
--
-- That is the single biggest fact about link rot in free software packaging, and it is not
-- what anyone expects: the dead links are not on abandoned university servers, they are on
-- the forge everybody moved to. A GitHub homepage returning 404 means the repository was
-- deleted or renamed and the packagers were not told.
--
-- `repology_problems` is Repology's own judgement rather than a raw status code, which is what
-- makes this worth asking of that table instead of `repology_links`: a forge that rate-limits
-- the checker produces thousands of non-200s and no rot at all, and the problem rows have had
-- that filtered out. The remaining negative codes are Repology's: -100 timeout, -201 domain
-- not found, -202 no address record.
--
-- `packages` is larger than `projects` because every distribution that still ships the thing
-- carries the same dead URL, and each of them gets a row - which is the useful shape, because
-- it is a list of who needs to fix it.
SELECT domain(JSONExtractString(data, 'url')) AS host,
       uniqExact(project) AS projects,
       count() AS packages,
       uniqExact(repo) AS repositories,
       topK(1)(JSONExtractInt(data, 'code'))[1] AS usual_code
FROM repology_problems
WHERE type = 'homepage_dead'
GROUP BY host
ORDER BY projects DESC
LIMIT 1000;

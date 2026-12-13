-- One repository, many modules.
--
-- Go lets any subdirectory with its own `go.mod` be an independent module, so a single
-- repository can publish dozens or hundreds of them, each versioned separately. That is why
-- the module count (about 2.47 million) is a poor proxy for the number of distinct projects.
--
-- Grouping by the first three path components - host, owner, repository - collapses them
-- back. The top of the list is the cloud SDKs and the Kubernetes ecosystem, where one repo
-- carries a module per service.
SELECT repository,
       count() AS modules,
       formatReadableQuantity(sum(lines)) AS total_lines,
       countIf(endsWith(version, '+incompatible')) AS incompatible,
       round(avg(lines)) AS mean_lines_per_module
FROM
(
    SELECT arrayStringConcat(arraySlice(splitByChar('/', name), 1, 3), '/') AS repository,
           lines, version
    FROM go_modules
)
GROUP BY repository
HAVING modules > 1
ORDER BY modules DESC
LIMIT 1000;

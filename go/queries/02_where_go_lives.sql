-- Go's namespace is the web, so the package index is a list of hostnames.
--
-- A module path IS a URL - `github.com/stretchr/testify` - which makes Go the only ecosystem
-- here with no central naming authority and no possibility of squatting a short name. It
-- also means the distribution of hosts is a map of where open-source Go actually lives, and
-- how concentrated that is on one company's servers.
--
-- The vanity domains are the interesting tail: `k8s.io`, `go.uber.org`, `gopkg.in` and the
-- rest are redirects to a repository somewhere else, bought so that the import path would
-- not have to name GitHub.
SELECT host,
       count() AS modules,
       round(100 * count() / (SELECT count() FROM go_modules), 2) AS pct,
       formatReadableQuantity(sum(lines)) AS total_lines,
       round(median(lines)) AS median_lines
FROM (SELECT splitByChar('/', name)[1] AS host, lines FROM go_modules)
GROUP BY host
ORDER BY modules DESC
LIMIT 1000;

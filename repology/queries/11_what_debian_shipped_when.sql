-- Every version of OpenSSL that Debian has carried, in each of its suites, with the dates.
--
-- This is what `repology_repo_versions` is for, and nothing else in the collection can answer
-- it: one row per (repository, package, version) with the interval it was the version that
-- repository shipped. Change the `trackname` and the `repo` pattern and it is the packaging
-- history of anything, anywhere.
--
-- Read down the `debian_unstable` rows and the release process is visible: 1.1.1e for thirteen
-- days, 1.1.1f for twenty-one, 1.1.1g for six months. `debian_testing` lags unstable by two to
-- twenty days, which is the migration delay. `debian_experimental` carries the 3.0.0 alphas
-- for a year before any of it reaches unstable.
--
-- `statuses` is the union of every verdict the version ever got, so `['newest','outdated']`
-- means it was current when it landed and was overtaken later - the normal case. `flags`
-- carrying `VULNERABLE` means a CVE was matched against that version at some point, which for
-- OpenSSL is most of them.
--
-- `trackname` is the repository's own name for the package, not the Repology project name.
-- `repology_packages` has both, which is how to look one up from the other.
SELECT repo,
       version,
       toDate(start_ts) AS shipped_from,
       toDate(end_ts) AS until,
       dateDiff('day', start_ts, ifNull(end_ts, now())) AS days,
       statuses,
       flags
FROM repology_repo_versions
WHERE trackname = 'openssl' AND repo LIKE 'debian_%'
ORDER BY start_ts, repo;

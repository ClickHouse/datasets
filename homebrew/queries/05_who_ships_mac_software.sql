-- Who the Mac desktop belongs to, by install count.
--
-- homebrew/cask is an unusually complete index of macOS applications: 7,847 of them, each
-- pointing at a vendor's own download, each with a count of how often it was installed. The
-- host of that download URL is a fair proxy for who publishes the software.
--
-- `github.com` dominating is the headline, and it is two different things in one row: real
-- open-source applications, and the release-hosting that commercial vendors use because it
-- is free. `auto_updates` separates them better than anything else here - an app that
-- updates itself is one its publisher expects to keep a relationship with.
SELECT domain,
       count() AS casks,
       formatReadableQuantity(sum(installs_365d)) AS installs,
       round(100 * countIf(auto_updates) / count(), 1) AS pct_self_updating,
       arrayStringConcat(arraySlice(arraySort(x -> -x.2,
           groupArray((token, installs_365d))).1, 1, 3), ', ') AS busiest
FROM
(
    SELECT token, installs_365d, auto_updates,
           domain(url) AS domain
    FROM homebrew_casks
    WHERE url != ''
)
GROUP BY domain
HAVING casks >= 10
ORDER BY sum(installs_365d) DESC
LIMIT 1000;

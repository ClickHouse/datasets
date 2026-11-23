-- How concentrated Homebrew's traffic is.
--
-- 267 million formula installs a year across 8,741 formulae, and the distribution is the one
-- every package manager has: a handful of libraries that end up on every machine, and
-- thousands of tools installed a few hundred times each.
--
-- The point of the cumulative column is the number it converges on. Open-source
-- infrastructure is paid for - in maintenance, not money - by people maintaining things in
-- the top rows, and the rest of the list is where almost all of the maintainers are.
SELECT band,
       formulae,
       formatReadableQuantity(installs) AS install_count,
       round(100 * installs / (SELECT sum(installs_365d) FROM homebrew_formulae), 2) AS pct_of_installs,
       round(100 * sum(installs) OVER (ORDER BY ord) /
             (SELECT sum(installs_365d) FROM homebrew_formulae), 2) AS cumulative_pct
FROM
(
    SELECT multiIf(rank <= 10, 'top 10',
                   rank <= 100, 'top 100',
                   rank <= 500, 'top 500',
                   rank <= 1000, 'top 1000',
                   rank <= 3000, 'top 3000',
                   'the other 5,741') AS band,
           multiIf(rank <= 10, 1, rank <= 100, 2, rank <= 500, 3,
                   rank <= 1000, 4, rank <= 3000, 5, 6) AS ord,
           count() AS formulae,
           sum(installs_365d) AS installs
    FROM (SELECT name, installs_365d,
                 row_number() OVER (ORDER BY installs_365d DESC) AS rank
          FROM homebrew_formulae)
    GROUP BY band, ord
)
ORDER BY ord;

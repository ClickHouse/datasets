-- What CRAN is licensed under, weighted by code rather than by package.
--
-- CRAN requires a licence and checks it against a list it maintains, but the field is prose, not
-- an identifier: "GPL-2 | GPL-3" means either, "GPL (>= 2)" means that or later, and
-- "MIT + file LICENSE" means the MIT text is in the package because MIT needs a copyright
-- holder named. So this groups the string as given; normalising it is a judgement call that the
-- dataset deliberately does not make for you.
--
-- Counting lines as well as packages changes the ranking. The GPL family dominates by package
-- count, as it has since CRAN started; MIT does much better per line, because the packages that
-- choose it tend to be the larger modern ones.
SELECT
    license,
    count() AS packages,
    sum(lines) AS lines,
    round(100 * count() / (SELECT count() FROM cran_packages), 1) AS pct_of_packages,
    round(100 * sum(lines) / (SELECT sum(lines) FROM cran_packages), 1) AS pct_of_lines
FROM cran_packages
GROUP BY license
ORDER BY packages DESC
LIMIT 25;

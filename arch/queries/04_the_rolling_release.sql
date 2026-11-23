-- How fast Arch actually moves.
--
-- Every package records when it was last built. A distribution with releases would show
-- clusters; Arch should show a continuous slope with a heavy recent tail, and the shape of
-- the tail is how long the oldest untouched corners have been sitting.
--
-- `pct_of_install_size` matters more than the package count: a thousand tiny fonts rebuilt
-- yesterday say less than one toolchain that has not been touched in three years.
SELECT age,
       count() AS packages,
       round(100 * count() / (SELECT count() FROM arch_packages), 1) AS pct_of_packages,
       formatReadableSize(sum(installed_size)) AS installed,
       round(100 * sum(installed_size) /
             (SELECT sum(installed_size) FROM arch_packages), 1) AS pct_of_install_size,
       arrayStringConcat(arraySlice(arraySort(x -> -x.2,
           groupArray((name, installed_size))).1, 1, 3), ', ') AS largest
FROM
(
    SELECT name, installed_size,
           multiIf(build_date > now() - INTERVAL 7 DAY,   'this week',
                   build_date > now() - INTERVAL 30 DAY,  'this month',
                   build_date > now() - INTERVAL 90 DAY,  'this quarter',
                   build_date > now() - INTERVAL 365 DAY, 'this year',
                   build_date > now() - INTERVAL 3 YEAR,  'one to three years',
                   'over three years') AS age,
           multiIf(build_date > now() - INTERVAL 7 DAY, 1,
                   build_date > now() - INTERVAL 30 DAY, 2,
                   build_date > now() - INTERVAL 90 DAY, 3,
                   build_date > now() - INTERVAL 365 DAY, 4,
                   build_date > now() - INTERVAL 3 YEAR, 5, 6) AS ord
    FROM arch_packages
)
GROUP BY age, ord
ORDER BY ord;

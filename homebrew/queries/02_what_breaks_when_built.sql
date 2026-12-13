-- The formulae that fail when they have to be compiled.
--
-- Almost every Homebrew install is a bottle - a prebuilt binary - so a formula is only built
-- from source when no bottle matches the platform, which is mostly older macOS, unusual
-- hardware, and Linux. That makes the build-error counts a census of what does not survive
-- being compiled outside the maintainers' CI.
--
-- `errors_per_1000` is the rate rather than the count: a formula installed five million times
-- will accumulate failures no matter how solid it is.
SELECT f.name,
       f.build_errors_30d AS errors,
       f.installs_30d AS installs,
       round(1000 * f.build_errors_30d / f.installs_30d, 2) AS errors_per_1000,
       length(f.dependencies) + length(f.build_dependencies) AS deps,
       substring(f.desc, 1, 40) AS what_it_is
FROM homebrew_formulae AS f
WHERE f.installs_30d > 2000 AND f.build_errors_30d > 0
ORDER BY errors_per_1000 DESC
LIMIT 1000;

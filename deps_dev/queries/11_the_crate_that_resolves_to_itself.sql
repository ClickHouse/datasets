-- The deepest dependency graph in crates.io, which is one crate and a joke.
--
-- `fibonacci-numbers` publishes version n as a crate depending on versions n-1 and n-2, so the
-- resolver walks the whole chain: version 186.0.0 resolves to 186 dependencies, all of them
-- itself, and the furthest is 93 levels down. Nothing else in Cargo reaches depth 17. It is
-- also a fair demonstration of what `minimum_depth` means - 186 versions but a depth of 93,
-- because each step back skips two.
SELECT
    version,
    count() AS resolved_dependencies,
    max(minimum_depth) AS deepest,
    uniqExact(dep_name) AS distinct_packages
FROM deps_dev_dependencies
WHERE system = 'CARGO' AND name = 'fibonacci-numbers'
GROUP BY version
ORDER BY resolved_dependencies DESC
LIMIT 1000;

-- The crates the Rust ecosystem cannot do without, counted honestly: distinct packages, not versions.
--
-- Counting rows would just reward packages with many releases. What matters is how many
-- *different* crates end up with this one in their graph, at any depth.
SELECT
    name,
    uniqExact(dependent_name) AS dependent_packages,
    count() AS edges_into_it
FROM deps_dev_dependents
WHERE system = 'CARGO'
GROUP BY name
ORDER BY dependent_packages DESC
LIMIT 1000;

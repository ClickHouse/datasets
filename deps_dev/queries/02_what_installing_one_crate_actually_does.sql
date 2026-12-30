-- Everything `cargo install ripgrep` resolves to, and which crate asked for each piece.
--
-- One row per edge of this root's resolved graph. The root is the sort key, so this reads a few
-- hundred rows out of nineteen billion. `requirement` is the range that chose the version -
-- note how often a caret range lands on something years newer than the crate that asked.
SELECT from_name, from_version, requirement, to_name, to_version
FROM deps_dev_dependency_graph_edges
WHERE system = 'CARGO' AND name = 'ripgrep' AND version = '13.0.0'
ORDER BY from_name, from_version, to_name
LIMIT 1000;

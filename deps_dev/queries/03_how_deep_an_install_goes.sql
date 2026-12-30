-- How far from the thing you asked for the average Rust dependency is.
--
-- `minimum_depth` 1 is what the manifest named; everything beyond it arrived uninvited, and
-- only 11% of what a crate resolves to is at depth 1. The tail past 15 is not a long tail at
-- all: it is one crate, `fibonacci-numbers`, every version of which depends on the two before
-- it, so it resolves to itself 93 levels down and nothing else in crates.io gets past 16.
SELECT minimum_depth AS depth, count() AS resolved_dependencies
FROM deps_dev_dependencies
WHERE system = 'CARGO'
GROUP BY depth
ORDER BY depth
FORMAT Chart;

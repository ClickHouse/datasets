-- What the rest of Homebrew is built on.
--
-- `dependencies` is the declared runtime list, so this is the graph as the recipes state it
-- rather than as linking discovers it. `dependents` counts formulae naming each one;
-- `installs_365d` counts actual installations. The two disagree in an informative way:
-- something with few dependents and enormous install counts is depended on by something
-- extremely popular.
--
-- `build_only` is the difference between the two kinds of dependency. A formula needed only
-- to build - pkgconf, cmake, a code generator - never ships in the bottle and is invisible
-- to anybody who only installs binaries.
SELECT d.dep AS name,
       d.dependents,
       d.build_only,
       formatReadableQuantity(f.installs_365d) AS installs,
       round(f.installs_on_request_365d / nullIf(f.installs_365d, 0), 3) AS requested_share,
       substring(f.desc, 1, 38) AS what_it_is
FROM
(
    SELECT dep, countIf(kind = 'runtime') AS dependents, countIf(kind = 'build') AS build_only
    FROM
    (
        SELECT arrayJoin(dependencies) AS dep, 'runtime' AS kind FROM homebrew_formulae
        UNION ALL
        SELECT arrayJoin(build_dependencies) AS dep, 'build' AS kind FROM homebrew_formulae
    )
    GROUP BY dep
) AS d
LEFT JOIN homebrew_formulae AS f ON f.name = d.dep
ORDER BY d.dependents + d.build_only DESC
LIMIT 1000;

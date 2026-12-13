-- What the official repositories are built on.
--
-- `depends` is the runtime list and `makedepends` is needed only to build. The gap between
-- the two columns is the part of Arch a user never installs: compilers, code generators and
-- documentation toolchains that exist on the build servers and nowhere else.
--
-- A name in `depends` can be a virtual provide rather than a real package - `sh`,
-- `libgl` - so the join to `arch_packages` finds nothing for those, and the empty
-- `installed_size` is how to spot them.
SELECT d.name,
       d.runtime_dependents,
       d.build_dependents,
       formatReadableSize(p.installed_size) AS installed,
       p.repo,
       substring(p.description, 1, 40) AS what_it_is
FROM
(
    SELECT dep AS name,
           countIf(kind = 'runtime') AS runtime_dependents,
           countIf(kind = 'build') AS build_dependents
    FROM
    (
        SELECT arrayJoin(depends) AS dep, 'runtime' AS kind FROM arch_packages
        UNION ALL
        SELECT arrayJoin(makedepends) AS dep, 'build' AS kind FROM arch_packages
    )
    GROUP BY dep
) AS d
LEFT JOIN arch_packages AS p ON p.name = replaceRegexpOne(d.name, '[<>=:].*$', '')
ORDER BY d.runtime_dependents + d.build_dependents DESC
LIMIT 1000;

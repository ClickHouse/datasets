-- The vocabulary of a build recipe.
--
-- A formula is a Ruby class with a small DSL, and the DSL methods a recipe reaches for say
-- what kind of build it is. `system "./configure"` is autotools; `cmake`, `meson`, `cargo
-- install`, `go build` are the others. `patch` means upstream did not build on macOS and
-- somebody fixed it here. `ENV` means somebody had to fight the compiler.
--
-- This counts the DSL calls across all 8,741 formulae. Build systems first, because the shape
-- of that distribution is the shape of the Unix software world.
SELECT verb,
       count() AS occurrences,
       uniqExact(path) AS formulae
FROM
(
    SELECT path,
           multiIf(match(line, '"\\./configure"'),            'autotools (./configure)',
                   match(line, '\\bcmake\\b'),                'cmake',
                   match(line, '\\bmeson\\b'),                'meson',
                   match(line, '\\b(cargo)\\b'),              'cargo (Rust)',
                   match(line, '\\bgo build\\b'),             'go build',
                   match(line, '\\b(python|pip)[0-9.]*\\b.*install'), 'python install',
                   match(line, '^\\s*patch\\b'),              'patch (upstream needed fixing)',
                   match(line, '^\\s*ENV\\b|ENV\\['),         'ENV (compiler had to be fought)',
                   match(line, '^\\s*depends_on\\b'),         'depends_on',
                   match(line, '^\\s*test do\\b'),            'test block',
                   match(line, '^\\s*service do\\b'),         'service block',
                   match(line, '^\\s*livecheck do\\b'),       'livecheck block',
                   '') AS verb
    FROM homebrew_lines
    WHERE tap = 'homebrew/core' AND endsWith(path, '.rb')
)
WHERE verb != ''
GROUP BY verb
ORDER BY formulae DESC;

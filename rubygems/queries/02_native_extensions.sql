-- The gems that are not really Ruby.
--
-- A gem with a native extension carries C (or C++, or Rust) and an `extconf.rb` that builds
-- it at install time. That is why installing some gems needs a compiler and a set of system
-- headers, and why `gem install` fails on a machine that has neither.
--
-- 4,539 of 198,049 gems are like this. They are a small share of the registry and a large
-- share of what it is used for: the database drivers, the XML and JSON parsers, the crypto,
-- and the image processing.
SELECT kind,
       count() AS gems,
       formatReadableQuantity(sum(g.lines)) AS total_lines,
       formatReadableQuantity(sum(ext.native_lines)) AS native_lines,
       round(100 * sum(ext.native_lines) / nullIf(sum(g.lines), 0), 1) AS pct_native
FROM rubygems_gems AS g
LEFT JOIN
(
    SELECT name,
           maxIf(1, endsWith(path, 'extconf.rb')) AS has_extconf,
           maxIf(1, endsWith(path, 'Cargo.toml')) AS has_cargo,
           sumIf(lines, language IN ('C', 'C++')) AS native_lines
    FROM rubygems_files
    GROUP BY name
    SETTINGS max_bytes_before_external_group_by = 2000000000
) AS ext ON ext.name = g.name
GROUP BY multiIf(ext.has_cargo > 0, 'a Rust extension',
                 ext.has_extconf > 0 AND ext.native_lines > 0, 'extconf.rb, and ships C',
                 ext.has_extconf > 0, 'extconf.rb, no C of its own',
                 ext.native_lines > 0, 'ships C without an extconf.rb',
                 'pure Ruby') AS kind
ORDER BY gems DESC;

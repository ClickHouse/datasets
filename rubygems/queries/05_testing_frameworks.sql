-- Which testing framework Ruby settled on, and whether it did.
--
-- Ruby's testing culture is unusually strong and unusually divided: RSpec's `describe/it`
-- against Minitest's `assert`, with Cucumber and the older Test::Unit still present. Because
-- gems ship their tests - unlike npm, where they are usually excluded from the published
-- package - the registry is a fair sample of how Ruby is actually tested.
--
-- `spec/` against `test/` is the directory convention each framework brought with it, and
-- the split between those two is nearly as informative as the framework counts.
SELECT framework,
       uniqExact(name) AS gems,
       round(100 * gems / (SELECT count() FROM rubygems_gems), 1) AS pct_of_gems,
       formatReadableQuantity(count()) AS lines
FROM
(
    SELECT name,
           multiIf(match(line, '^\\s*require\\s+[''"]rspec'),          'RSpec',
                   match(line, '^\\s*require\\s+[''"]minitest'),       'Minitest',
                   match(line, '^\\s*require\\s+[''"]test/unit'),      'Test::Unit',
                   match(line, '^\\s*require\\s+[''"]cucumber'),       'Cucumber',
                   match(line, '^\\s*require\\s+[''"]shoulda'),        'Shoulda',
                   '') AS framework
    FROM rubygems_lines
    WHERE match(line, '^\\s*require\\s+[''"](rspec|minitest|test/unit|cucumber|shoulda)')
)
WHERE framework != ''
GROUP BY framework
ORDER BY gems DESC;

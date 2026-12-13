-- What Ruby reaches for.
--
-- `require 'x'` is Ruby's import, and the argument is a path within the load path rather than
-- a package name - so `require 'net/http'` and `require 'json'` are both the standard
-- library, while `require 'rails'` is a gem. Only the first component is taken, so
-- `net/http` counts as `net`.
--
-- `require_relative` is excluded deliberately: it names a file inside the same gem and says
-- nothing about dependencies.
--
-- Counted by distinct gems rather than by line. A line is all this dataset knows, so a
-- `require` inside a comment or a conditional counts the same as one at the top of a file.
SELECT lib,
       uniqExact(name) AS gems,
       round(100 * gems / (SELECT count() FROM rubygems_gems), 1) AS pct_of_gems,
       count() AS require_lines
FROM
(
    SELECT name,
           splitByChar('/', extractGroups(line, '^\\s*require\\s+[''"]([^''"]+)[''"]')[1])[1] AS lib
    FROM rubygems_lines
    WHERE endsWith(path, '.rb') AND match(line, '^\\s*require\\s+[''"]')
)
WHERE lib != ''
GROUP BY lib
ORDER BY gems DESC
LIMIT 1000;

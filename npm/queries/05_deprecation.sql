-- What maintainers say when they give up.
--
-- npm has no yanking - `npm unpublish` is restricted to the first 72 hours and to packages
-- nothing depends on - so the only way to retire a package is to deprecate it, which leaves
-- the code installable and attaches a message. That message is a small corpus of its own:
-- four and a half million packages' worth of maintainers explaining themselves.
--
-- Grouping the messages by their shape rather than their text, because the interesting
-- question is what KIND of ending a package had: superseded, renamed, merged upstream,
-- security, or simply abandoned.
SELECT reason,
       count() AS packages,
       round(100 * count() / (SELECT countIf(deprecated != '') FROM npm_packages), 1) AS pct_of_deprecated,
       formatReadableQuantity(sum(lines)) AS lines_still_installable,
       any(substring(deprecated, 1, 70)) AS an_example
FROM
(
    SELECT name, lines, deprecated,
           multiIf(match(lower(deprecated), 'security|vulnerab|cve-'),      'security',
                   match(lower(deprecated), 'renamed|moved to|now (called|published)'), 'renamed or moved',
                   match(lower(deprecated), 'merged|now part of|included in'), 'merged into something else',
                   match(lower(deprecated), 'use .* instead|superseded|replaced by'), 'superseded, with a pointer',
                   match(lower(deprecated), 'no longer (maintained|supported)|unmaintained|abandoned'), 'unmaintained',
                   match(lower(deprecated), 'test|do not use|dummy|placeholder'), 'never meant to be used',
                   'something else') AS reason
    FROM npm_packages
    WHERE deprecated != ''
)
GROUP BY reason
ORDER BY packages DESC;

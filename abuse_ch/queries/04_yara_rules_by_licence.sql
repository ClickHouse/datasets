-- The licences YARAhub authors chose for their rules: most share them as CC0 (1,298) or CC BY
-- (661), and about a hundred rules from a handful of authors are non-commercial (CC BY-NC,
-- BY-NC-SA, BY-NC-ND). Check `license` before reusing a rule.
SELECT
    license,
    count() AS rules,
    uniqExact(author) AS authors,
    topKIf(3)(author, author != '') AS most_prolific
FROM datasets.abuse_ch_yara_rules
GROUP BY license
ORDER BY rules DESC

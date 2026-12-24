-- Who still pulls in each version of lodash, and whether they are anyone's current release.
--
-- `dependent_is_highest_release_with_resolution` is the difference between "something once
-- depended on this" and "something depends on this now". Old versions keep a long tail of
-- dependents that are themselves abandoned; the `current` column strips that away.
SELECT
    version,
    uniqExact(dependent_name) AS dependent_packages,
    uniqExactIf(dependent_name, dependent_is_highest_release_with_resolution) AS current
FROM deps_dev_dependents
WHERE system = 'NPM' AND name = 'lodash'
GROUP BY version
ORDER BY dependent_packages DESC
LIMIT 1000;

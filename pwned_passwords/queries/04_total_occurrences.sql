-- Unique hashes against total occurrences: the corpus counts every appearance, not every password.
SELECT
    formatReadableQuantity(count()) AS unique_hashes,
    formatReadableQuantity(sum(count)) AS total_occurrences,
    round(sum(count) / count(), 1) AS mean_reuse,
    formatReadableQuantity(countIf(count = 1)) AS seen_once
FROM pwned_passwords;

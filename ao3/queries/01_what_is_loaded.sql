-- What is here: works created per year, how long they are, and how many are finished.
--
-- The release was made on 2021-02-26, so 2021 is two months. AO3 opened to the public in
-- November 2009; earlier works were imported or posted during the closed beta.
SELECT
    toYear(creation_date) AS year,
    count() AS works,
    sum(word_count) AS words,
    median(word_count) AS median_words,
    round(countIf(complete) / count(), 3) AS complete_share,
    round(countIf(restricted) / count(), 3) AS restricted_share,
    uniqExact(language) AS languages
FROM ao3_works
GROUP BY year
ORDER BY year;

-- What is loaded, year by year. Each year is one of CMS's yearly files, and each holds about
-- fifty weekly copies of the whole price list.
--
-- The number of drug products priced has grown from about 22,000 in the first list to over
-- 30,000; `brand_share` is how many of them are brand drugs.
SELECT
    toYear(as_of_date) AS year,
    uniqExact(as_of_date) AS weekly_lists,
    count() AS prices,
    round(count() / uniqExact(as_of_date)) AS products_per_list,
    round(countIf(classification_for_rate_setting != 'G') / count(), 3) AS brand_share,
    min(as_of_date) AS first_list,
    max(as_of_date) AS last_list
FROM nadac
GROUP BY year
ORDER BY year;

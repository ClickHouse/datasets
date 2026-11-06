-- end_date is empty for a court that is still sitting, and toDate32OrZero turns that into
-- 1970-01-01 rather than something in the future. It is left as the zero date and the column
-- comment says so; a court abolished in 1970 would be indistinguishable, and there is not one.
SELECT
    id, full_name, short_name, citation_string, jurisdiction, url,
    toDate32OrZero(start_date) AS start_date,
    toDate32OrZero(end_date) AS end_date,
    in_use = 't' AS in_use,
    has_opinion_scraper = 't' AS has_opinion_scraper,
    has_oral_argument_scraper = 't' AS has_oral_argument_scraper,
    toFloat64OrZero(position) AS position,
    parent_court_id, fjc_court_id, pacer_court_id, notes,
    parseDateTimeBestEffortOrZero(date_modified) AS date_modified
FROM table

-- Declassification arrives in batches, not in a stream.
--
-- `released_at` is when the scan reached the Internet Archive, and it clusters hard - the
-- top twenty days are all within a few weeks of October 2023, at five to eight thousand
-- documents a day. That is the Archive working through the collection, not the CIA
-- releasing it: this column is the history of the mirror rather than of the declassification.
-- The `mean_year_of_the_documents` column shows the Archive scanning in roughly
-- chronological order while it did so.
SELECT toDate(released_at) AS released,
       count() AS documents,
       round(avg(toYear(doc_date))) AS mean_year_of_the_documents
FROM cia_documents
WHERE released_at > '1970-01-01' AND doc_date > '1900-01-01'
GROUP BY released
ORDER BY documents DESC
LIMIT 20;

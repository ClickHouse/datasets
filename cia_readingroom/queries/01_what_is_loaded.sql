-- A million declassified documents, by the decade they were written.
--
-- This is the Cold War drawn as a histogram: a trickle from the 1940s as the agency is
-- founded, 277,704 documents from the 1950s, 233,464 from the 1960s, and then a decline
-- that has as much to do with declassification policy as with how much was written.
-- Everything after 1990 is thin because release runs on a twenty-five-year clock.
SELECT intDiv(toYear(doc_date), 10) * 10 AS decade,
       count() AS documents,
       formatReadableSize(sum(item_size)) AS archive_size,
       min(doc_date) AS earliest,
       max(doc_date) AS latest
FROM cia_documents
WHERE doc_date > '1900-01-01'
GROUP BY decade
ORDER BY decade;

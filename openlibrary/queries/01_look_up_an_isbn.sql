-- Look a book up by ISBN, the way a catalogue or a barcode scanner would.
--
-- isbn_13 has a bloom-filter index, so this reads a few granules rather than the whole table. The
-- edition leads to its work and the work to its authors; 9780141439518 is the Penguin Classics
-- Pride and Prejudice. The cover image's URL is built from the first cover id; anything that is
-- not a column is in `doc`.
WITH
    edition AS (SELECT * FROM openlibrary_editions WHERE has(isbn_13, '9780141439518') LIMIT 1),
    work AS (SELECT * FROM openlibrary_works WHERE key IN (SELECT works[1] FROM edition))
SELECT
    e.key, e.title, e.publishers, e.publish_date, e.number_of_pages, e.physical_format,
    w.key AS work, w.title AS work_title, arraySlice(w.subjects, 1, 5) AS some_subjects,
    (SELECT groupArray(name) FROM openlibrary_authors
     WHERE key IN (SELECT arrayJoin(authors) FROM work)) AS authors,
    concat('https://covers.openlibrary.org/b/id/', toString(e.covers[1]), '-L.jpg') AS cover
FROM edition AS e
LEFT JOIN work AS w ON w.key = e.works[1]
FORMAT Vertical;

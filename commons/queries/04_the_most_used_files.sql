-- The Commons files that appear on the most pages across all the wikis.
--
-- Not photographs. The most-used files on Commons are the furniture of the projects - the
-- edit-pencil icon, the padlock on a protected page, the flags in a navigation box, the
-- loudspeaker beside a pronunciation. A single template puts one of them on millions of pages.
--
-- Scroll past them and the first real photographs are the ones in the infoboxes of countries
-- and of very famous people, which is the other way a file gets used ten thousand times.
SELECT u.file AS file,
       count() AS used_on_pages,
       uniqExact(u.wiki) AS wikis,
       any(f.media_type) AS media_type,
       formatReadableSize(any(f.size)) AS size
FROM commons_usage AS u
LEFT JOIN commons_files AS f ON u.file = f.name
GROUP BY file
ORDER BY used_on_pages DESC
LIMIT 1000;

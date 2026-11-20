-- How photographers licence their work. 0 is All Rights Reserved and dominates; 4 is CC BY and
-- 1-3 the non-commercial variants, which is the practical dividing line if you plan to use the
-- images rather than the metadata.
SELECT license,
       multiIf(license = 0, 'All Rights Reserved', license = 1, 'CC BY-NC-SA', license = 2, 'CC BY-NC',
               license = 3, 'CC BY-NC-ND', license = 4, 'CC BY', license = 5, 'CC BY-SA',
               license = 6, 'CC BY-ND', license = 7, 'No known restrictions',
               license = 8, 'US Government work', license IN (9, 10), 'Public domain', 'other') AS name,
       count() AS photos,
       round(100 * count() / sum(count()) OVER (), 2) AS pct
FROM flickr_photos
GROUP BY license
ORDER BY photos DESC;

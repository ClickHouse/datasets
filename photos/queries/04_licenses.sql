-- Flickr's license codes: 0 is All Rights Reserved, 4 is CC BY, 7 is No known copyright restrictions.
SELECT
    license,
    multiIf(license = 0, 'All Rights Reserved', license = 1, 'CC BY-NC-SA', license = 2, 'CC BY-NC',
            license = 3, 'CC BY-NC-ND', license = 4, 'CC BY', license = 5, 'CC BY-SA',
            license = 6, 'CC BY-ND', license = 7, 'No known copyright restrictions',
            license = 8, 'United States Government Work', license = 9, 'CC0', license = 10, 'Public Domain Mark',
            'unknown') AS name,
    count() AS photos
FROM photos
GROUP BY license, name
ORDER BY photos DESC;

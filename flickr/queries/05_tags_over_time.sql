-- A tag's life. `datetaken` is what the camera recorded, so it is the date of the photograph and
-- not of the upload - and it is also unreliable on cameras whose clock was never set, which is
-- why the range is bounded.
SELECT toStartOfYear(datetaken) AS year,
       countIf(has(tags, 'sunset')) AS sunset,
       countIf(has(tags, 'selfie')) AS selfie,
       countIf(has(tags, 'snow')) AS snow,
       count() AS all_photos
FROM flickr_photos
WHERE datetaken BETWEEN '2000-01-01' AND now()
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'sunset, selfie, snow';

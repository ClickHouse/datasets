-- Every camera that has ever uploaded to Wikimedia Commons, by how much it uploaded.
--
-- 28.3 million files carry a camera make, which makes this one of the largest public samples
-- of what people actually photograph with. The top is press and sports bodies - the Nikon D5
-- alone has a million files - because Commons is fed by photographers covering events, and
-- the medians give each body away: 28 mm at f/5 and ISO 1250 is a photojournalist indoors,
-- 5.7 mm at f/1.5 and ISO 50 is an iPhone outdoors.
--
-- `f_number`, `exposure_time` and `focal_length` are decoded from EXIF rationals - `12/5`
-- rather than `2.4` - so they can be averaged. `taken` is the camera's own clock and is only
-- as right as the photographer left it, which is why this takes the median year rather than
-- the earliest: a single camera with its clock at the factory default would otherwise date a
-- 2020 model to 1990.
SELECT camera_make AS make,
       camera_model AS model,
       count() AS photographs,
       round(median(nullIf(focal_length, 0)), 1) AS median_focal_mm,
       round(median(nullIf(f_number, 0)), 1) AS median_f,
       round(median(nullIf(iso, 0))) AS median_iso,
       round(median(nullIf(width, 0) * nullIf(height, 0)) / 1e6, 1) AS megapixels,
       toYear(toDateTime(quantile(0.5)(toUnixTimestamp(taken)))) AS median_year
FROM commons_files
WHERE camera_make != '' AND taken > '1990-01-01' AND taken < now()
GROUP BY make, model
ORDER BY photographs DESC
LIMIT 1000;

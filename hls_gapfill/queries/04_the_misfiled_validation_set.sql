-- The source misfiles its validation set by one position, and the data says so itself.
--
-- `chip_id` here is derived from each GeoTIFF's own tie point - the corner coordinates, which
-- land exactly on the authors' 6,720 m grid and therefore name the cell. `source_filename` is
-- the name the file is published under. They agree for all 6,231 training chips and for none of
-- the 1,620 validation ones.
--
-- Sort the validation ids and the pattern is exact: the file named v[i] holds the imagery of
-- v[i+1]. The query below shows it, and shows that each row's catalogue coordinates - which the
-- source publishes separately from the rasters - back the tie point rather than the filename.
--
-- The consequence is that chip_002_060's imagery is not in this dataset at all, and
-- chip_421_329's, which the source's catalogue lists with no file, is here under the name
-- before it.
SELECT
    source_filename AS published_as,
    chip_id AS actually_is,
    split,
    round(lat, 4) AS catalogue_lat,
    round(lon, 4) AS catalogue_lon,
    albers_x,
    albers_y,
    -- Where the filename claims the chip is, on the same grid.
    -2356095 + toUInt16(splitByChar('_', source_filename)[3]) * 6720 AS filename_implies_x,
    3172605 - toUInt16(splitByChar('_', source_filename)[2]) * 6720 AS filename_implies_y
FROM hls_gapfill_chips
WHERE source_filename != chip_id
ORDER BY source_filename
LIMIT 10;

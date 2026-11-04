-- 20,048 real cloud shapes, as binary rasters, to paste over clear imagery.
--
-- The other half of the cloud-gap-imputation task in [hls_gapfill_chips](../hls_gapfill/).
-- Those chips were chosen for being clear; these are the clouds, taken from HLS's own quality
-- flag over the same grid and published separately so that a training example is made by
-- pairing one with the other. A mask is 224 x 224 single-band, 1 where there was cloud and 0
-- where there was not.
--
--     -- Pick a cloud that covers about a third of a chip.
--     SELECT mask_id, cloud_pct FROM datasets.hls_gapfill_cloud_masks
--     WHERE cloud_pct BETWEEN 0.3 AND 0.35 ORDER BY rand() LIMIT 1
--
-- THE MASK IS UNCOMPRESSED: 50,588 bytes, of which 412 are TIFF header and 50,176 are one byte
-- per pixel. reinterpret(substring(mask, 413), 'Array(UInt8)') is the whole raster, and the
-- class of pixel (x, y) is at 1-based index y * 224 + x + 1.
--
-- THE NUMBER IN THE NAME IS NOT A TIME STEP, which is the natural reading and is wrong. It runs
-- 0 to 5 and only distinguishes masks drawn from the same grid cell from one another; the
-- source calls it T and says so in one line of its README. `variant` holds it under a name that
-- cannot be misread.
--
-- THESE MASKS ARE NOT MEANT TO STAY WHERE THEY CAME FROM. Each was observed over a particular
-- cell, which is why it has coordinates, but the training recipe is to pair masks with chips at
-- random. The position tells you where this cloud was, not where it belongs.
--
-- THE TRAINING DISTRIBUTION IS NOT THE VALIDATION DISTRIBUTION. `bin` is the source's own
-- decile of coverage. The validation set was deliberately equalised across the ten bins; the
-- training set was left as observed, and it is bimodal - 6,023 of these 20,048 masks blank 90%
-- of the chip or more, against 2,305 that blank under 10%, with a median of 0.57. So training
-- is weighted towards the hard end and the equalised validation set is not, which is why the
-- source warns that not balancing inflates validation accuracy. ONLY THE TRAINING MASKS WERE
-- PUBLISHED: the catalogue lists 1,600 validation masks that have no files, and they are not
-- in this table.
--
-- Clark University CGA, funded by NASA. CC-BY-4.0. doi:10.5281/zenodo.11281740.
ATTACH TABLE datasets.hls_gapfill_cloud_masks UUID 'e3c82d6e-a89d-5385-8de2-1f102e17cf14'
(
    -- 'chip_156_008_0_cmask', as the source names the file.
    mask_id String,
    -- The grid cell it was observed over: 'chip_156_008'. Joins hls_gapfill_chips and hls_crops,
    -- though pairing a mask with its own cell is not what the dataset is for.
    chip_id String,
    variant UInt8 COMMENT 'Distinguishes masks from the same cell, 0 to 5. NOT a time step',
    -- The fraction of the 50,176 pixels that are cloud, from the source catalogue, and the same
    -- thing counted out of the raster. The monitor requires them to agree.
    cloud_pct Float32,
    cloud_pixels UInt32,
    bin LowCardinality(String) COMMENT 'Coverage decile as the source bins it, e.g. 0.3-0.4',
    grid_row UInt16,
    grid_col UInt16,
    albers_x Int32,
    albers_y Int32,
    lat Float64,
    lon Float64,
    mask String COMMENT 'GeoTIFF, 1 band, uint8, 224x224, 0 or 1',
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * ((1 / 2) - ((log(tan(((least(greatest(lat, -85.0511), 85.0511) + 90) / 360) * pi())) / pi()) / 2)),
    INDEX idx_x mercator_x TYPE minmax,
    INDEX idx_y mercator_y TYPE minmax
)
ENGINE = MergeTree
-- No PARTITION BY. Every use of this table starts by choosing how cloudy a mask should be, so
-- the coverage leads the sort key and a range of cloud_pct reads a contiguous run of parts.
ORDER BY (cloud_pct, mask_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;

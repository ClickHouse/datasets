-- The fourteen crop and land-cover classes the hls_crops masks use, with a palette.
--
-- A lookup table for [hls_crops](../hls_crops/), whose `mask` holds one of these values per
-- pixel and whose `class_pixels` array is indexed by them: class_pixels[value + 1].
--
--     SELECT c.name, sum(h.class_pixels[c.value + 1]) * 0.09 AS hectares
--     FROM datasets.hls_crops AS h CROSS JOIN datasets.hls_crops_classes AS c
--     GROUP BY c.name ORDER BY hectares DESC
--
-- These are not CDL's classes. The USDA Crop Data Layer distinguishes over a hundred crops; the
-- authors collapsed them to the twelve that matter for this benchmark plus "Other", so `value`
-- here means nothing to a CDL raster and a CDL code means nothing here. The GeoTIFF masks still
-- carry CDL's original 256-colour palette, which is therefore wrong for them - these colours
-- are the ones to draw with.
--
-- Class 0 does not occur. "No Data" is in the source's table and the chips were filtered so that
-- none of them contain it; it is kept here so the value space is complete and so that a mask
-- that ever did carry a 0 would still resolve to a name.
ATTACH TABLE datasets.hls_crops_classes UUID '8fb68bc2-fc2c-5837-822c-1544f87ebdbf'
(
    value UInt8,
    name String,
    -- A palette for rendering the masks: CDL's own colour where the class survived the remapping
    -- recognisably (corn yellow, cotton red, water blue), chosen for contrast where it did not.
    r UInt8,
    g UInt8,
    b UInt8
)
ENGINE = MergeTree
ORDER BY value
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;

-- Render the same chip's crop labels, in the palette hls_crops_classes carries.
--
--     clickhouse client --database datasets --queries-file 07_render_its_labels.sql > mask.png
--
-- Put this beside the output of queries/06 and the two line up pixel for pixel: the river, the
-- lake, the roads and every field boundary are in the same places. That is the whole point of
-- the dataset - the imagery and the answer, on the same grid.
--
-- The palette comes from hls_crops_classes and not from the file. The mask GeoTIFFs carry the
-- USDA Crop Data Layer's own 256-entry colour table, but these fourteen classes are a remapping
-- of CDL's hundred-odd categories and the table was not remapped with them. A viewer that
-- honours the embedded palette paints "Natural Vegetation" in CDL's corn yellow and "Forest" in
-- CDL's cotton red.
--
-- One byte per pixel after a 1,948-byte header, so the class of pixel (x, y) is at index
-- y * 224 + x + 1.
WITH (SELECT groupArray(r) FROM (SELECT r FROM hls_crops_classes ORDER BY value)) AS palette_r,
     (SELECT groupArray(g) FROM (SELECT g FROM hls_crops_classes ORDER BY value)) AS palette_g,
     (SELECT groupArray(b) FROM (SELECT b FROM hls_crops_classes ORDER BY value)) AS palette_b
SELECT modulo(i - 1, 896) AS x,
       intDiv(i - 1, 896) AS y,
       palette_r[cls + 1] AS r,
       palette_g[cls + 1] AS g,
       palette_b[cls + 1] AS b
FROM (
    SELECT cs
    FROM (
        WITH 224 AS w, 4 AS zoom, 896 AS canvas,
             reinterpret(substring(mask, 1949), 'Array(UInt8)') AS pixels
        SELECT arrayMap(q -> pixels[intDiv(intDiv(q, canvas), zoom) * w
                                  + intDiv(modulo(q, canvas), zoom) + 1],
                        range(canvas * canvas)) AS cs
        FROM hls_crops
        WHERE chip_id = 'chip_003_062'
    )
)
ARRAY JOIN cs AS cls, arrayEnumerate(cs) AS i
SETTINGS output_format_image_width = 896, output_format_image_height = 896
FORMAT PNG;

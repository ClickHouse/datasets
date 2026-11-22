-- 256 patches in one image: a contact sheet of the dataset.
--
--     clickhouse client --database datasets --queries-file 07_contact_sheet.sql --format PNG > sheet.png
--
-- The arithmetic is tidy: FORMAT PNG draws on a fixed 1024 x 1024 canvas and a patch is
-- 64 x 64, so a 16 x 16 grid of them fills it exactly, with no scaling and nothing left over.
-- rowNumberInAllBlocks() gives each patch its cell, and the cell's position becomes the offset
-- added to the pixel's own coordinates.
--
-- Change the ORDER BY to change what you are looking at. By label and id, as here, the sheet
-- opens on 256 annual-crop patches and the field boundaries, pivot-irrigation circles and
-- strip cropping are plain. ORDER BY rand() gives a sample of the whole dataset instead; a
-- WHERE on label gives one class.
--
-- Each tile is stretched to its own band_min/band_max, so the colours are vivid and NOT
-- comparable between tiles - see queries/06.
WITH 748 AS base, 64 AS w, 13 AS nbands,
     (b) -> reinterpretAsUInt16(substring(image, base + ((sy * w) + sx) * nbands * 2 + (b - 1) * 2 + 1, 2)) AS raw,
     (b) -> toUInt8(greatest(0, least(255,
         (raw(b) - band_min[b]) * 255 / nullIf(band_max[b] - band_min[b], 0)))) AS stretched
SELECT (cell % 16) * 64 + sx AS x,
       intDiv(cell, 16) * 64 + sy AS y,
       stretched(4) AS r,
       stretched(3) AS g,
       stretched(2) AS b
FROM (
    SELECT image, band_min, band_max, rowNumberInAllBlocks() AS cell
    FROM (SELECT image, band_min, band_max FROM eurosat ORDER BY label, id LIMIT 256)
)
ARRAY JOIN range(64) AS sx
ARRAY JOIN range(64) AS sy
FORMAT PNG;

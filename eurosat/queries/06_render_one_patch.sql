-- Render a patch as a PNG, straight out of the stored GeoTIFF.
--
--     clickhouse client --database datasets --queries-file 06_render_one_patch.sql --format PNG > forest-1.png
--
-- The pixels are reachable by arithmetic because the files are uncompressed. 64 x 64 x 13
-- bands x 2 bytes is 106,496, the files are 107,244, and the remaining 748 bytes are the TIFF
-- header - so sample b of pixel (x, y) is a little-endian UInt16 at
--
--     748 + (y * 64 + x) * 13 * 2 + (b - 1) * 2
--
-- substring() is 1-indexed, hence the + 1. The samples are pixel-interleaved: all thirteen
-- bands of one pixel, then the next pixel.
--
-- True colour is bands 4, 3, 2 - Sentinel-2's red, green and blue. Swap in band 8 for the red
-- channel and you get the false-colour infrared image every remote sensing course starts with:
-- vegetation glows, because leaves reflect near infrared hard and visible red hardly at all.
--
-- The stretch uses the patch's own band_min/band_max, which is why this looks like a
-- photograph rather than the near-black image raw reflectance gives. It also means each patch
-- is normalised to itself: good for looking at one, misleading for comparing two. For
-- comparable colour use a fixed divisor - least(255, raw(b) * 255 / 3000) is a reasonable
-- Sentinel-2 stretch.
--
-- FORMAT PNG draws on a fixed 1024 x 1024 canvas and takes columns named x, y and r, g, b (or
-- v for greyscale, a for alpha). x and y are literal pixel positions, so a 64 x 64 patch drawn
-- at its own coordinates occupies one sixteenth of one side and the rest stays black. Hence
-- the zoom: every output pixel asks which source pixel it falls in.
WITH 748 AS base, 64 AS w, 13 AS nbands, 16 AS zoom,
     intDiv(px, zoom) AS sx, intDiv(py, zoom) AS sy,
     (b) -> reinterpretAsUInt16(substring(image, base + ((sy * w) + sx) * nbands * 2 + (b - 1) * 2 + 1, 2)) AS raw,
     (b) -> toUInt8(greatest(0, least(255,
         (raw(b) - band_min[b]) * 255 / nullIf(band_max[b] - band_min[b], 0)))) AS stretched
SELECT px AS x,
       py AS y,
       stretched(4) AS r,
       stretched(3) AS g,
       stretched(2) AS b
FROM eurosat
ARRAY JOIN range(1024) AS px
ARRAY JOIN range(1024) AS py
WHERE id = 'forest-1'
FORMAT PNG;

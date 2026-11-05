-- The season of each crop, measured pixel by pixel.
--
-- NDVI - (near infrared - red) / (near infrared + red) - is the standard measure of how much
-- living vegetation a pixel holds. Band 4 is the near infrared and band 3 the red of the first
-- observation; bands 10 and 9, and 16 and 15, are the same two bands at the second and third.
--
-- This has to be done per pixel, not per chip. `band_mean` is tempting and useless here: it is a
-- chip-wide average, and no chip is a monoculture. The median chip's commonest class covers only
-- 26% of its ground, and exactly one of the 3,854 reaches 70%, so averaging band_mean by
-- `dominant_class` would describe mixed farmland fourteen different ways. The mask is a label
-- for every pixel, so the honest version joins pixel to pixel - which is what this does, at the
-- cost of actually decoding the rasters.
--
-- One chip in twenty, about 190 of them and 9.7 million pixels, which takes a few seconds. Drop
-- the WHERE for all 193 million.
--
-- Winter wheat is the only class that goes backwards, and that is the crop calendar showing
-- through: it is sown in autumn, green by spring, and cut in midsummer - so it browns while
-- everything else is still greening. Corn and soybeans do the opposite, starting near-bare
-- ground in the first scene. Forest and wetland are high all season and barely move. Open water
-- is the only class that starts negative, because water absorbs infrared.
SELECT
    c.name AS class,
    count() AS pixels,
    round(avg(ne), 3) AS ndvi_early,
    round(avg(nm), 3) AS ndvi_mid,
    round(avg(nl), 3) AS ndvi_late,
    round(avg(nl) - avg(ne), 3) AS greening
FROM (
    SELECT cls, ne, nm, nl
    FROM (
        WITH 18 AS nbands, 224 * 224 AS npx,
             reinterpret(substring(image, 1839), 'Array(Int16)') AS samples,
             (p, nir, red) -> toFloat32((samples[p * nbands + nir] - samples[p * nbands + red])
                 / nullIf(samples[p * nbands + nir] + samples[p * nbands + red], 0)) AS ndvi
        SELECT reinterpret(substring(mask, 1949), 'Array(UInt8)') AS classes,
               arrayMap(p -> ndvi(p, 4, 3), range(npx)) AS es,
               arrayMap(p -> ndvi(p, 10, 9), range(npx)) AS ms,
               arrayMap(p -> ndvi(p, 16, 15), range(npx)) AS ls
        FROM hls_crops
        WHERE cityHash64(chip_id) % 20 = 0
    )
    ARRAY JOIN classes AS cls, es AS ne, ms AS nm, ls AS nl
) AS px
INNER JOIN hls_crops_classes AS c ON c.value = px.cls
GROUP BY c.name
ORDER BY greening DESC;

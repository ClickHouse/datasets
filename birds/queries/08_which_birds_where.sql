-- The same map by the kind of bird that is reported more often than in the rest of the world.
-- Songbirds are green, ducks and geese are blue, gulls and waders are cyan, herons, pelicans and
-- cormorants are magenta, birds of prey are red, albatrosses, petrels and penguins are white, and
-- parrots, hummingbirds and pigeons are yellow.
--
--     clickhouse client --database datasets --queries-file 08_which_birds_where.sql > kinds.png
--
-- More than half of all the sightings are songbirds, so the most frequent kind would paint every
-- continent green. The share of a kind in a pixel is divided by its share in the whole table, and the
-- largest ratio gives the colour. Ten sightings of the average mix are added to every pixel, so that a
-- single bird does not decide. The brightness is the logarithm of the number of sightings.
WITH 330 AS top,
     [(70, 200, 80), (60, 110, 255), (0, 220, 230), (235, 60, 200), (255, 70, 50), (255, 255, 255), (255, 215, 60)] AS colours,
     multiIf(`order` = 'Passeriformes', 1,
             `order` = 'Anseriformes', 2,
             `order` = 'Charadriiformes', 3,
             `order` IN ('Pelecaniformes', 'Suliformes', 'Ciconiiformes'), 4,
             `order` IN ('Accipitriformes', 'Falconiformes', 'Strigiformes'), 5,
             `order` IN ('Procellariiformes', 'Sphenisciformes'), 6,
             `order` IN ('Psittaciformes', 'Apodiformes', 'Columbiformes'), 7, 0) AS kind,
     (SELECT arrayMap(k -> countEqual(groupArray(kind), k) / count(), range(1, 8)) FROM birds_sample10 WHERE cityHash64(occurrenceid) % 100 = 0) AS world,
     pixels AS
     (
         SELECT bitShiftRight(mercator_x, 21) AS px, bitShiftRight(mercator_y, 21) AS py,
                count() AS c,
                [countIf(kind = 1), countIf(kind = 2), countIf(kind = 3), countIf(kind = 4),
                 countIf(kind = 5), countIf(kind = 6), countIf(kind = 7)] AS counts
         FROM birds
         WHERE bitShiftRight(mercator_y, 21) >= top AND bitShiftRight(mercator_y, 21) < top + 1024
         GROUP BY px, py
     )
SELECT toUInt16(px) AS x, toUInt16(py - top) AS y,
       toUInt8(light * colour.1) AS r, toUInt8(light * colour.2) AS g, toUInt8(light * colour.3) AS b
FROM
(
    SELECT px, py, least(1, 0.3 + log10(c) / 5) AS light,
           arrayMap((n, share) -> (n + 10 * share) / share, counts, world) AS ratios,
           colours[indexOf(ratios, arrayMax(ratios))] AS colour
    FROM pixels
)
SETTINGS output_format_image_width = 2048, output_format_image_height = 1024
FORMAT PNG;

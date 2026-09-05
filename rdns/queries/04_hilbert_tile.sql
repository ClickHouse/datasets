-- Density of named hosts in a tile of the Morton (Z-order) map of the IPv4 space, as used by adsb.exposed-style visualizations.
SELECT intDiv(x, 4096) AS tx, intDiv(y, 4096) AS ty, count() AS named FROM rdns WHERE time = (SELECT max(time) FROM rdns) AND domain != '' AND x < 16384 AND y < 16384 GROUP BY tx, ty ORDER BY tx, ty;

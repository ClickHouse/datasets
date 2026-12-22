-- A frame of the video the neurons responded to, as rows of gray levels: 256 x 144 pixels.
SELECT number AS y, arrayMap(v -> reinterpretAsUInt8(v), splitByString('', substring(image, number * 256 + 1, 256))) AS gray
FROM microns_stimulus
ARRAY JOIN range(144) AS number
WHERE frame = 1000
ORDER BY y;

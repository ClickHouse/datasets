-- A frame of the video the mouse was watching while its neurons were recorded: 256 x 144 pixels.
--
--     clickhouse client --database datasets --queries-file 04_draw_a_stimulus_frame.sql > frame.png
--
-- The neurons' responses to the same frame are in microns_unit_responses. Change the number to see another one, up to 74999.
SELECT toUInt16(i % 256) AS x, toUInt16(intDiv(i, 256)) AS y, reinterpretAsUInt8(substring(image, i + 1, 1)) AS v
FROM microns_stimulus
ARRAY JOIN range(256 * 144) AS i
WHERE frame = 1000
SETTINGS output_format_image_width = 256, output_format_image_height = 144
FORMAT PNG;

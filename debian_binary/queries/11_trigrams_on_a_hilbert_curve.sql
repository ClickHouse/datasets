-- The overlapping trigram colours of /usr/bin/ls again, laid along a Hilbert curve this time.
--     clickhouse client --database datasets --queries-file 11_trigrams_on_a_hilbert_curve.sql > ls-trigrams-hilbert.png
--
-- Query 10's colouring - offset i painted (byte i, byte i+1, byte i+2) - in query 08's
-- arrangement, so each section of the file is one compact region rather than a run of rows.
-- Put it beside 08 and the two read as a pair: 08 says what kind of bytes a region holds, this
-- says which bytes. The text region of 08's solid blue is grey here, with the texture of the
-- language in it; the code region turns to colour noise; the padding is the same black in both.
SELECT
    tupleElement(hilbertDecode(2, toUInt32(i - 1)), 1) AS x,
    tupleElement(hilbertDecode(2, toUInt32(i - 1)), 2) AS y,
    c0 AS r,
    c1 AS g,
    c2 AS b
FROM
(
    SELECT arraySlice(bytes, 1, length(bytes) - 2) AS t0,
           arraySlice(bytes, 2, length(bytes) - 2) AS t1,
           arraySlice(bytes, 3, length(bytes) - 2) AS t2
    FROM
    (
        SELECT reinterpret(content, 'Array(UInt8)') AS bytes
        FROM debian_binary_files
        WHERE package = 'coreutils' AND member = 'data' AND path = '/usr/bin/ls'
        LIMIT 1
    )
)
ARRAY JOIN t0 AS c0, t1 AS c1, t2 AS c2, arrayEnumerate(t0) AS i
SETTINGS output_format_image_width = 512, output_format_image_height = 512
FORMAT PNG;

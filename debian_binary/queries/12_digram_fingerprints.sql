-- Four files as digram plots: every pair of adjacent bytes (p, q) is a point at x = p, y = q.
--     clickhouse client --database datasets --queries-file 12_digram_fingerprints.sql > digrams.png
--
-- Greg Conti's dot plot, the picture behind ..cantor.dust.. and binvis's "byte pairs" view. It
-- throws away where in the file anything is and keeps only which byte follows which, and that
-- turns out to identify a format at a glance. Four panels, 512 x 512 each, every byte pair a 2 x 2
-- dot, brightness the log of how often it occurs in that file:
--
--   top left      libc for x86-64     /usr/lib/x86_64-linux-gnu/libc.so.6
--   top right     libc for AArch64    the same source, built by libc6-arm64-cross
--   bottom left   a JPEG              desktop-base's Plasma preview image
--   bottom right  plain English       the GPL, version 3
--
-- The two libcs are one program in two instruction sets, and the plots differ the way the
-- encodings do: x86's variable-length instructions fill the square with hot rows and columns at
-- its common opcode, prefix and ModRM bytes, while AArch64's fixed 32-bit words give a blockier
-- plot with its own set of hot lines and diagonal patches - two machines, one source, two
-- fingerprints. Both share the bright square in the middle: their strings. The JPEG is entropy-coded, so it is
-- an almost even haze - compressed data looks like noise by design. The text occupies one small
-- square, 0x20 to 0x7E against itself, with the grid of English letter pairs inside it.
--
-- y counts down the canvas, so it is 255 - q: small byte values at the bottom, as on paper.
SELECT
    panel % 2 * 512 + p * 2 + dx AS x,
    intDiv(panel, 2) * 512 + (255 - q) * 2 + dy AS y,
    toUInt8(255 * least(1., v * 1.6)) AS r,
    toUInt8(255 * least(1., greatest(0., v * 1.6 - 0.5))) AS g,
    toUInt8(255 * least(1., greatest(0., v * 1.6 - 1.0))) AS b
FROM
(
    SELECT panel, p, q, log(1 + c) / log(1 + max(c) OVER (PARTITION BY panel)) AS v
    FROM
    (
        SELECT panel, p, q, count() AS c
        FROM
        (
            SELECT
                indexOf([('libc6', '/usr/lib/x86_64-linux-gnu/libc.so.6'),
                         ('libc6-arm64-cross', '/usr/aarch64-linux-gnu/lib/libc.so.6'),
                         ('desktop-base', '/usr/share/plasma/look-and-feel/org.debian.desktop/contents/previews/fullscreenpreview.jpg'),
                         ('base-files', '/usr/share/common-licenses/GPL-3')],
                        (package, path)) - 1 AS panel,
                reinterpret(content, 'Array(UInt8)') AS bytes,
                arraySlice(bytes, 1, length(bytes) - 1) AS first,
                arraySlice(bytes, 2, length(bytes) - 1) AS second
            FROM debian_binary_files
            WHERE (package, path) IN (('libc6', '/usr/lib/x86_64-linux-gnu/libc.so.6'),
                                      ('libc6-arm64-cross', '/usr/aarch64-linux-gnu/lib/libc.so.6'),
                                      ('desktop-base', '/usr/share/plasma/look-and-feel/org.debian.desktop/contents/previews/fullscreenpreview.jpg'),
                                      ('base-files', '/usr/share/common-licenses/GPL-3'))
              AND member = 'data'
        )
        ARRAY JOIN first AS p, second AS q
        GROUP BY panel, p, q
    )
)
ARRAY JOIN [0, 1, 0, 1] AS dx, [0, 0, 1, 1] AS dy
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;

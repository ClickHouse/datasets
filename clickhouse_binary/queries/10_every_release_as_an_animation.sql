-- Ten years of the ClickHouse binary as an animation: every function and object of every release.
--     clickhouse client --database datasets --queries-file 10_every_release_as_an_animation.sql > releases.png
--
-- Query 08's picture for every major.minor version in turn - the last patch release of each,
-- amd64 - as one animated PNG, a third of a second a frame. Each pixel is the same number of file
-- bytes in every frame, set by the largest binary, so the binary grows along the Hilbert curve as
-- the years pass. Every pixel takes the symbol that covers most of its bytes and the colour that
-- symbol's name hashes to, so a function that lives through many releases keeps its colour while
-- the code around it moves. Mid-grey is part of the file no symbol names; the background is
-- past its end.
--
-- What to watch:
--  - the growth, from 213 MiB in 1.1 (the 2018 release) to 852 MiB in 26.10;
--  - until 23.7 the binary names only its exported, global symbols, so the code is patchy;
--    at 23.8 the full static symbol table arrives and the code becomes an even sand;
--  - the large solid block is ICU's data, one object of 26 to 32 MiB. It changes colour only
--    when ICU's version changes its name (icudt60_dat, icudt70_dat, icudt78_dat);
--  - the large grey regions are tables of names: the 67 MiB .dynstr at the start of the
--    dynamically exported releases, and from 23.8 the full .strtab after the code - 128 MiB in
--    26.10, gone in 26.11, when the compact .clickhouse.symbols replaced it and the binary
--    shrank to 697 MiB.
--
-- It reads clickhouse_binary_symbols, not the bytes: about 65 million symbols for 113 frames
-- instead of 49 billion bytes, which takes a minute or two. The result is about 20 MB.
WITH
    512 AS N,
    20 AS frame_time,  -- in sixtieths of a second
    -- the last patch release of every major.minor version, in order, with what the label shows
    (SELECT groupArray((version_major, version_minor, version_patch, version_addendum, file_size, symbols, symbol_source))
     FROM (SELECT * FROM clickhouse_binary_versions
           WHERE arch = 'amd64' AND (version_major, version_minor, version_patch, version_addendum) IN (
               SELECT version_major, version_minor, max((version_patch, version_addendum)).1, max((version_patch, version_addendum)).2
               FROM clickhouse_binary_versions WHERE arch = 'amd64' GROUP BY version_major, version_minor)
           ORDER BY version_major, version_minor)) AS frames,
    arrayMap(f -> (f.1, f.2, f.3, f.4), frames) AS releases,
    -- bytes per pixel: the largest of them fills the square
    toUInt64(intDiv(arrayMax(f -> f.5, frames) + N * N - 1, N * N)) AS k,
    [51, 231, 0, 210, 226, 10, 152, 235] AS R,
    [140, 102, 168, 142, 77, 172, 135, 98] AS G,
    [237, 36, 136, 5, 139, 35, 239, 99] AS B,
    reinterpret(unhex('000000000000000000000000000000000000000008080808080808000808000000002222222200000000000000000000000000001212127E24247E484848000000000000083E4948380E09493E08000000000000314A4A340808162929460000000000001C222214182945424639000000000808080800000000000000000000000000040808101010101010080804000000002010100808080808081010200000000000000008492A1C2A49080000000000000000000808087F080808000000000000000000000000000000180808100000000000000000003C000000000000000000000000000000000000181800000000000002020408081010204040000000000000182442464A52624224180000000000000818280808080808083E0000000000003C4242020C102040407E0000000000003C4242021C020242423C000000000000040C142444447E0404040000000000007E4040407C020202423C0000000000001C2040407C424242423C0000000000007E0202040404080808080000000000003C4242423C424242423C0000000000003C4242423E02020204380000000000000000181800000018180000000000000000001818000000180808100000000000000204081020100804020000000000000000007E0000007E0000000000000000004020100804081020400000000000003C4242020408080008080000000000001C224A565252524E201E00000000000018242442427E424242420000000000007C4242427C424242427C0000000000003C42424040404042423C000000000000784442424242424244780000000000007E4040407C404040407E0000000000007E4040407C40404040400000000000003C424240404E4242463A000000000000424242427E42424242420000000000003E08080808080808083E0000000000001F040404040404444438000000000000424448506060504844420000000000004040404040404040407E000000000000424266665A5A4242424200000000000042626252524A4A4646420000000000003C42424242424242423C0000000000007C4242427C40404040400000000000003C4242424242425A663C0300000000007C4242427C48444442420000000000003C424240300C0242423C0000000000007F0808080808080808080000000000004242424242424242423C00000000000041414122222214140808000000000000424242425A5A6666424200000000000042422424181824244242000000000000414122221408080808080000000000007E02020408102040407E00000000000E080808080808080808080E0000000000404020101008080402020000000000701010101010101010101070000000182442000000000000000000000000000000000000000000000000007F00002010080000000000000000000000000000000000003C42023E4242463A00000000004040405C6242424242625C00000000000000003C4240404040423C00000000000202023A4642424242463A00000000000000003C42427E4040423C00000000000C1010107C10101010101000000000000000023A44444438203C42423C0000004040405C624242424242420000000000080800180808080808083E00000000000404000C04040404040404483000000040404044485060504844420000000000180808080808080808083E0000000000000000764949494949494900000000000000005C6242424242424200000000000000003C4242424242423C00000000000000005C6242424242625C40400000000000003A4642424242463A02020000000000005C6242404040404000000000000000003C4240300C02423C0000000000001010107C10101010100C0000000000000000424242424242463A00000000000000004242422424241818000000000000000041494949494949360000000000000000424224181824424200000000000000004242424242261A02023C0000000000007E0204081020407E00000000000C10100808102010080810100C000008080808080808080808080808080000003008081010080408101008083000000031494600000000000000000000'), 'Array(UInt8)') AS font
SELECT x, y, t, c.1 AS r, c.2 AS g, c.3 AS b
FROM
(
    SELECT t, x, y, argMax(rgb, layer) AS c
    FROM
    (
        -- layer 0 and 1: every pixel of the square, grey inside the file and background past its
        -- end, and the label strip underneath
        SELECT toUInt32((i - 1) * frame_time) AS t,
            toUInt32(if(p < N * N, tupleElement(hilbertDecode(2, toUInt32(p)), 1), (p - N * N) % N)) AS x,
            toUInt32(if(p < N * N, tupleElement(hilbertDecode(2, toUInt32(p)), 2), N + intDiv(p - N * N, N))) AS y,
            toUInt8(p * k < frames[i].5) AS layer,
            if(layer = 1, (toUInt8(52), toUInt8(52), toUInt8(52)), (toUInt8(25), toUInt8(25), toUInt8(25))) AS rgb
        FROM (SELECT arrayJoin(arrayEnumerate(frames)) AS i)
        ARRAY JOIN range(N * (N + 40)) AS p

        UNION ALL
        -- layer 2: the symbols; each pixel takes the one that covers most of its bytes
        SELECT toUInt32(t), toUInt32(tupleElement(hilbertDecode(2, toUInt32(p)), 1)) AS x,
            toUInt32(tupleElement(hilbertDecode(2, toUInt32(p)), 2)) AS y, toUInt8(2) AS layer,
            (toUInt8(25 + (R[hh % 8 + 1] - 25) * l), toUInt8(25 + (G[hh % 8 + 1] - 25) * l),
             toUInt8(25 + (B[hh % 8 + 1] - 25) * l)) AS rgb
        FROM
        (
            SELECT t, p, argMax(h, least(o + size, (p + 1) * k) - greatest(o, p * k)) AS hh,
                0.55 + 0.15 * (intDiv(hh, 8) % 4) AS l
            FROM
            (
                SELECT (indexOf(releases, (version_major, version_minor, version_patch, version_addendum)) - 1) * frame_time AS t,
                       assumeNotNull(offset) AS o, size, cityHash64(symbol) AS h
                FROM clickhouse_binary_symbols
                WHERE (version_major, version_minor, version_patch, version_addendum) IN releases
                  AND arch = 'amd64' AND offset IS NOT NULL AND size > 0
            )
            ARRAY JOIN range(toUInt64(intDiv(o, k)), toUInt64(least(intDiv(o + size - 1, k) + 1, N * N))) AS p
            GROUP BY t, p
        )

        UNION ALL
        -- layer 3: the label, X11 "fixed" 8x16 glyphs as in the noaa_gml charts; the version
        -- twice the size of the rest
        SELECT toUInt32(t), toUInt32(s.2 + u) AS x, toUInt32(N + 4 + s.3 + v) AS y, toUInt8(3) AS layer,
            (toUInt8(s.5.1), toUInt8(s.5.2), toUInt8(s.5.3)) AS rgb
        FROM
        (
            SELECT (i - 1) * frame_time AS t, frames[i] AS f,
                arrayJoin([
                    (concat(toString(f.1), '.', toString(f.2)), 8, 0, 2, (230, 230, 230)),
                    (concat(formatReadableSize(f.5), ', ', formatReadableQuantity(f.6), ' symbols'), 112, 0, 1, (200, 200, 200)),
                    (concat('from ', f.7), 112, 16, 1, (140, 140, 140))]) AS s
            FROM (SELECT arrayJoin(arrayEnumerate(frames)) AS i)
        )
        ARRAY JOIN range(length(s.1) * 8 * s.4) AS u
        ARRAY JOIN range(16 * s.4) AS v
        WHERE bitTest(font[(ascii(substring(s.1, intDiv(u, 8 * s.4) + 1, 1)) - 32) * 16 + intDiv(v, s.4) + 1],
                      7 - intDiv(u % (8 * s.4), s.4))
    )
    GROUP BY t, x, y
)
SETTINGS output_format_image_width = 512, output_format_image_height = 552
FORMAT PNG;

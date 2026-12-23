-- How fast the stories on the front page collect points, as a heatmap. Each row is a story and each cell is an hour of
-- the last two days; the server renders the PNG, text included.
--
--     clickhouse client --database datasets --queries-file 12_score_heatmap.sql > heatmap.png
--
-- The colour is the number of points gained in that hour: black for none, red up to 10, yellow up to 60, white from 300.
-- The first cell of a story is where it was noticed, and the fading tail is how long the interest lasted.
--
-- The stories are the 60 with the most points among the up to 500 in the latest snapshot of the ranking. The score of an
-- hour is the highest one observed in it, an hour without observations keeps the previous one, and the gain is the
-- difference between neighbours. The points a story had before the first hour are subtracted, not shown as a gain.
--
-- It is the picture from https://github.com/ClickHouse/ClickHouse/issues/59020, which draws the cells in a terminal with
-- ANSI escape sequences: format('\x1b[38;2;{};{};{}m█\x1b[0m', r, g, b).
--
-- The text is the public-domain X11 "fixed" 8x16 font (Uni2-Fixed16 from console-setup): the 95 printable ASCII glyphs as
-- 16 bytes each, one byte per row, the most significant bit leftmost.
WITH
    60 AS stories, 48 AS hours, 80 AS title_length,
    16 AS row_height, 8 AS cell_width, 32 AS top,             -- the first 32 pixels are the header
    800 AS heat_left,
    (SELECT max(update_time) FROM hackernews_top WHERE type = 'top') AS latest,
    (SELECT argMax(ids, update_time) FROM hackernews_top WHERE type = 'top' AND update_time >= latest) AS front_page,
    toStartOfHour(latest) - INTERVAL hours - 1 HOUR AS since,
    x -> toUInt8(255 * sqrt(least(greatest(x, 0), 1))) AS channel,
    points -> (channel(points / 10), channel((points - 10) / 50), channel((points - 50) / 250)) AS heat,
    (200, 200, 200) AS grey, (255, 255, 255) AS white,

    lines AS
    (
        SELECT row_number() OVER (ORDER BY points DESC, id) - 1 AS line, *
        FROM
        (
            SELECT id, argMax(score, update_time) AS points, argMax(descendants, update_time) AS comments,
                   argMax(title, update_time) AS title,
                   maxIf(score, update_time < since) AS before,
                   maxResample(0, 48, 1)(score, if(update_time < since, -1, dateDiff('hour', since, update_time))) AS observed,
                   arrayFill(s -> s != 0, arrayPushFront(observed, before)) AS scores,
                   arrayPopFront(arrayDifference(scores)) AS gains
            FROM hackernews_changes
            WHERE id IN (SELECT arrayJoin(front_page))
            GROUP BY id
            ORDER BY points DESC, id LIMIT 60
        )
    ),
    -- Strings to draw: (text, x, y, colour). The font is ASCII, so typographic characters are replaced with plain ones.
    texts AS
    (
        SELECT arrayJoin([
            (leftPad(toString(points), 5), 8, top + line * row_height, white),
            (leftPad(toString(comments), 5), 64, top + line * row_height, grey),
            (substring(replaceRegexpAll(replaceAll(replaceAll(translateUTF8(title, '–—−‘’“”', '---\'\'""'), '…', '...'), '€', 'EUR'),
                                        '[^ -~]', '?'), 1, title_length), 128, top + line * row_height, white)]) AS t
        FROM lines
        UNION ALL
        SELECT arrayJoin([('points', 0, 8, grey), ('replies', 56, 8, grey), ('story', 128, 8, grey)])
        UNION ALL
        SELECT (formatDateTime(since + INTERVAL h HOUR, '%d %b %H:%i'), heat_left + h * cell_width, 8, grey)
        FROM (SELECT arrayJoin([0, 16, 32]) AS h)
    ),
    reinterpret(unhex('000000000000000000000000000000000000000008080808080808000808000000002222222200000000000000000000000000001212127E24247E484848000000000000083E4948380E09493E08000000000000314A4A340808162929460000000000001C222214182945424639000000000808080800000000000000000000000000040808101010101010080804000000002010100808080808081010200000000000000008492A1C2A49080000000000000000000808087F080808000000000000000000000000000000180808100000000000000000003C000000000000000000000000000000000000181800000000000002020408081010204040000000000000182442464A52624224180000000000000818280808080808083E0000000000003C4242020C102040407E0000000000003C4242021C020242423C000000000000040C142444447E0404040000000000007E4040407C020202423C0000000000001C2040407C424242423C0000000000007E0202040404080808080000000000003C4242423C424242423C0000000000003C4242423E02020204380000000000000000181800000018180000000000000000001818000000180808100000000000000204081020100804020000000000000000007E0000007E0000000000000000004020100804081020400000000000003C4242020408080008080000000000001C224A565252524E201E00000000000018242442427E424242420000000000007C4242427C424242427C0000000000003C42424040404042423C000000000000784442424242424244780000000000007E4040407C404040407E0000000000007E4040407C40404040400000000000003C424240404E4242463A000000000000424242427E42424242420000000000003E08080808080808083E0000000000001F040404040404444438000000000000424448506060504844420000000000004040404040404040407E000000000000424266665A5A4242424200000000000042626252524A4A4646420000000000003C42424242424242423C0000000000007C4242427C40404040400000000000003C4242424242425A663C0300000000007C4242427C48444442420000000000003C424240300C0242423C0000000000007F0808080808080808080000000000004242424242424242423C00000000000041414122222214140808000000000000424242425A5A6666424200000000000042422424181824244242000000000000414122221408080808080000000000007E02020408102040407E00000000000E080808080808080808080E0000000000404020101008080402020000000000701010101010101010101070000000182442000000000000000000000000000000000000000000000000007F00002010080000000000000000000000000000000000003C42023E4242463A00000000004040405C6242424242625C00000000000000003C4240404040423C00000000000202023A4642424242463A00000000000000003C42427E4040423C00000000000C1010107C10101010101000000000000000023A44444438203C42423C0000004040405C624242424242420000000000080800180808080808083E00000000000404000C04040404040404483000000040404044485060504844420000000000180808080808080808083E0000000000000000764949494949494900000000000000005C6242424242424200000000000000003C4242424242423C00000000000000005C6242424242625C40400000000000003A4642424242463A02020000000000005C6242404040404000000000000000003C4240300C02423C0000000000001010107C10101010100C0000000000000000424242424242463A00000000000000004242422424241818000000000000000041494949494949360000000000000000424224181824424200000000000000004242424242261A02023C0000000000007E0204081020407E00000000000C10100808102010080810100C000008080808080808080808080808080000003008081010080408101008083000000031494600000000000000000000'), 'Array(UInt8)') AS font

SELECT x, y, c.1 AS r, c.2 AS g, c.3 AS b
FROM
(
    -- Heatmap cells.
    SELECT toInt32(heat_left + hour * cell_width + u) AS x, toInt32(top + line * row_height + v) AS y, heat(gain) AS c
    FROM (SELECT line, gain, hour FROM lines ARRAY JOIN gains AS gain, range(48) AS hour)
    ARRAY JOIN range(cell_width) AS u
    ARRAY JOIN range(row_height) AS v

    UNION ALL
    -- Text, one row per lit pixel.
    SELECT toInt32(t.2 + u), toInt32(t.3 + v), t.4
    FROM texts
    ARRAY JOIN range(toUInt32(length(t.1) * 8)) AS u
    ARRAY JOIN range(16) AS v
    WHERE bitTest(font[(ascii(substring(t.1, intDiv(u, 8) + 1, 1)) - 32) * 16 + v + 1], 7 - u % 8)
)
SETTINGS output_format_image_width = 1192, output_format_image_height = 1000
FORMAT PNG;

-- Monthly views of one page as a bar chart, drawn by the server as a transparent PNG.
--
--     clickhouse client --database datasets --queries-file 06_monthly_trend.sql > trend.png
--
-- Each data point lands in one of the w pixel columns. Where several land in the same column, the
-- column becomes a quantile chart: a pixel's opacity is the fraction of points that reach its height.
WITH 1600 AS w, 1024 AS h,
  data AS (SELECT toStartOfMonth(time) AS k, sum(hits) AS v FROM wikistat WHERE project = 'en' AND path = 'ClickHouse' GROUP BY k),
  columns AS (SELECT least(w - 1, toUInt32(floor((k - min(k) OVER ()) / (max(k) OVER () - min(k) OVER ()) * w))) AS x, v / max(v) OVER () AS fv FROM data),
  bars AS (SELECT x, groupArray(fv) AS fvs FROM columns GROUP BY x),
  number MOD w AS px, number DIV w AS py,
  (h - py) / h AS level,
  if(empty(fvs), 0, arrayCount(f -> f >= level, fvs) / length(fvs)) AS s
  SELECT px AS x, py AS y,
         0x1f::UInt8 AS r,
         0x77::UInt8 AS g,
         0xb4::UInt8 AS b,
         toUInt8(round(s * 255)) AS a
  FROM numbers(w * h) AS nums
  LEFT JOIN bars ON nums.number MOD w = bars.x
  SETTINGS output_format_image_width = 1600, output_format_image_height = 1024
  FORMAT PNG

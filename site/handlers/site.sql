-- The website, as SQL-defined HTTP handlers.
--
-- There is no backend. Every page is one query against the metadata tables, which hold the
-- repository's own prose, and against system.tables, which holds the live sizes. The browser
-- then talks to the same server directly - the plain HTTP interface for running a query, and the
-- file-like /<db>/<table>.<format> endpoint for downloads - so nothing else has to exist.
--
-- Install with site/install-handlers.sh, which runs this against whichever server should serve
-- the site. Handlers are server-local objects, not data, so they are not published - and neither
-- are the static files they serve: the installer loads site/static/* into a local `site.assets`
-- table on the same server. Only the metadata (datasets.site_datasets / site_tables /
-- site_queries) comes from the published database, so a change to the stylesheet or the front end
-- is an install, not a republish of 500 tables.
--
-- __V__ is the version stamp in the asset URLs - /static/<hash>/play.js - a hash of the content
-- of every file in site.assets. The pages are not cached but the files they pull are, so without
-- it a browser holding yesterday's play.js would run it against today's app.js, which is exactly
-- how a newly exported function came to be missing and the list page rendered no rows at all.
-- With the hash in the URL the pair can never be mismatched, and the files can be cached hard.
--
-- The stamp is a path segment rather than a ?v= parameter because ClickHouse reads an unknown
-- query-string parameter as a setting and answers UNKNOWN_SETTING. Each handler's regexp simply
-- ignores the segment; the files are the same whatever it says, and a stale one cannot be
-- requested because no page ever names it.
--
-- __ST_ROWS__, __ST_BYTES__ and __ST_BYTES_U__ are filled in by the installer: the matching
-- site_tables columns where
-- the server has those columns, and 0 where it does not. A published schema only changes when
-- the whole database is republished, so a handler that referenced the columns unconditionally
-- broke every page on any server that had not caught up yet.
--
-- __STATS__ is the same idea for datasets.table_stats, the writer's hourly snapshot of when
-- every table last received rows and how big it is (infra/writer/table_stats.sql): the latest
-- snapshot where the server has the table, and an empty relation of the same shape where it
-- does not, so the pages show no update times rather than fail. It is the only source of the
-- update time - a reader has no way to see it for itself - and the preferred source of the
-- recorded sizes, being an hour old at most where site_tables' are as old as the last
-- `site populate`. Both come out of the published data, so the site needs nothing from the
-- writer but the bucket.
--
-- __STARS__ is the same again for datasets.dataset_stars (infra/writer/dataset_stars.sql): the
-- latest daily snapshot of each dataset's star count, or an empty relation of the same shape.

DROP HANDLER IF EXISTS site_index;
DROP HANDLER IF EXISTS site_dataset;
DROP HANDLER IF EXISTS site_css;
DROP HANDLER IF EXISTS site_js;
DROP HANDLER IF EXISTS site_play_css;
DROP HANDLER IF EXISTS site_play_js;
DROP HANDLER IF EXISTS site_image;
DROP HANDLER IF EXISTS site_favicon_svg;
DROP HANDLER IF EXISTS site_favicon_png;
DROP HANDLER IF EXISTS site_favicon_ico;
DROP HANDLER IF EXISTS site_apple_icon;
DROP HANDLER IF EXISTS site_font;
DROP HANDLER IF EXISTS site_font_license;
DROP HANDLER IF EXISTS site_font_licence;  -- the name before 2026-12-03; drops the old handler on reinstall

-- The static files. One handler each rather than one parameterised handler, because the
-- Content-Type has to be a constant: http_response_headers is a setting, and a setting cannot
-- read a column.
--
-- play.css and play.js are the ClickHouse Play UI's own stylesheet and components, sliced out of
-- the server's /play by site/extract-play.py; play.js is about 400 KB, nearly all of it the two
-- custom elements and the WASM SQL lexer, so it is cached for a day rather than five minutes.
CREATE HANDLER site_css URL REGEXP '/static/[0-9a-f]+/style[.]css' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT body FROM site.assets FINAL WHERE path = 'style.css'
SETTINGS http_response_headers = {'Content-Type': 'text/css; charset=UTF-8',
                                  'Cache-Control': 'max-age=31536000, immutable'}
FORMAT RawBLOB;

CREATE HANDLER site_js URL REGEXP '/static/[0-9a-f]+/app[.]js' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT body FROM site.assets FINAL WHERE path = 'app.js'
SETTINGS http_response_headers = {'Content-Type': 'application/javascript; charset=UTF-8',
                                  'Cache-Control': 'max-age=31536000, immutable'}
FORMAT RawBLOB;

CREATE HANDLER site_play_css URL REGEXP '/static/[0-9a-f]+/play[.]css' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT body FROM site.assets FINAL WHERE path = 'play.css'
SETTINGS http_response_headers = {'Content-Type': 'text/css; charset=UTF-8',
                                  'Cache-Control': 'max-age=31536000, immutable'}
FORMAT RawBLOB;

-- A README's figures, stored by the installer as `images/<dataset>/<file>`. One handler for all
-- of them: unlike the files above, the path is not a constant, so it is captured and looked up -
-- and the Content-Type can stay constant because only PNG is served.
CREATE HANDLER site_image URL REGEXP '/static/[0-9a-f]+/images/(?P<ds>[A-Za-z0-9_-]+)/(?P<img>[A-Za-z0-9_.-]+[.]png)' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT body FROM site.assets FINAL
WHERE path = concat('images/', {ds:String}, '/', {img:String})
SETTINGS http_response_headers = {'Content-Type': 'image/png',
                                  'Cache-Control': 'max-age=31536000, immutable'}
FORMAT RawBLOB;

-- The favicon: Play's ClickHouse mark with a red infinity across it. Four files and four handlers,
-- because two of the paths cannot carry the version stamp - a browser asks for /favicon.ico and
-- /apple-touch-icon.png at the root whatever the page says, so those two are cached for a day
-- rather than for ever, and the hashed pair the <link> points at are immutable like everything
-- else under /static/.
--
-- /favicon.ico is answered with a PNG. Every browser that is still asking for a .ico by that
-- name accepts one, and an actual ICO would mean a second format for the same drawing.
CREATE HANDLER site_favicon_svg URL REGEXP '/static/[0-9a-f]+/favicon[.]svg' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT body FROM site.assets FINAL WHERE path = 'favicon.svg'
SETTINGS http_response_headers = {'Content-Type': 'image/svg+xml',
                                  'Cache-Control': 'max-age=31536000, immutable'}
FORMAT RawBLOB;

CREATE HANDLER site_favicon_png URL REGEXP '/static/[0-9a-f]+/favicon[.]png' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT body FROM site.assets FINAL WHERE path = 'favicon.png'
SETTINGS http_response_headers = {'Content-Type': 'image/png',
                                  'Cache-Control': 'max-age=31536000, immutable'}
FORMAT RawBLOB;

CREATE HANDLER site_favicon_ico URL REGEXP '/favicon[.]ico' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT body FROM site.assets FINAL WHERE path = 'favicon.png'
SETTINGS http_response_headers = {'Content-Type': 'image/png', 'Cache-Control': 'max-age=86400'}
FORMAT RawBLOB;

CREATE HANDLER site_apple_icon URL REGEXP '/apple-touch-icon(-precomposed)?[.]png' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT body FROM site.assets FINAL WHERE path = 'apple-touch-icon.png'
SETTINGS http_response_headers = {'Content-Type': 'image/png', 'Cache-Control': 'max-age=86400'}
FORMAT RawBLOB;

-- Ioskeley Mono, self-hosted. The page has always asked for a monospace stack, but it named
-- fonts it did not ship - IBM Plex Mono, Hack - so what a visitor actually saw was whichever of
-- them they happened to have, and usually the browser's default. Four faces, 408 KB, under the
-- SIL Open Font License 1.1; the license text is served beside them because the license asks
-- for it to travel with the font.
--
-- One handler for the four, with the face captured from the path: the Content-Type is the same
-- for all of them, so it can stay the constant that http_response_headers requires.
CREATE HANDLER site_font URL REGEXP '/static/[0-9a-f]+/(?P<face>IoskeleyMono-[A-Za-z]+)[.]woff2' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT body FROM site.assets FINAL WHERE path = concat({face:String}, '.woff2')
SETTINGS http_response_headers = {'Content-Type': 'font/woff2',
                                  'Cache-Control': 'max-age=31536000, immutable'}
FORMAT RawBLOB;

CREATE HANDLER site_font_license URL REGEXP '/static/[0-9a-f]+/IoskeleyMono-LICENSE[.]txt' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT body FROM site.assets FINAL WHERE path = 'IoskeleyMono-LICENSE.txt'
SETTINGS http_response_headers = {'Content-Type': 'text/plain; charset=UTF-8',
                                  'Cache-Control': 'max-age=31536000, immutable'}
FORMAT RawBLOB;

CREATE HANDLER site_play_js URL REGEXP '/static/[0-9a-f]+/play[.]js' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT body FROM site.assets FINAL WHERE path = 'play.js'
SETTINGS http_response_headers = {'Content-Type': 'application/javascript; charset=UTF-8',
                                  'Cache-Control': 'max-age=31536000, immutable'}
FORMAT RawBLOB;

-- The list page. The template is a file in the repository; this fills in its four placeholders.
--
-- Sizes come from system.tables rather than from the metadata, because they change hourly and a
-- stored copy would be wrong by the time anyone read it. A dataset's size is the sum over the
-- tables it declares, so a table that has not been published yet simply contributes nothing.
-- The list page lives at /datasets rather than /, because config-file handlers are matched
-- before SQL-defined ones and ClickHouse's built-in set claims / for its health check. The
-- reader's config.d redirects / here; see site/README.md.
--
-- The query is a view because a server that has a name of its own for the site can serve this page
-- at / too, without a redirect, and that takes a rule in the configuration file, which runs as the
-- visitor. The view runs as the definer, so the visitor needs a grant on nothing else.
-- See "The list page at /" in site/README.md.
CREATE OR REPLACE VIEW site.index_page DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
WITH
    (SELECT body FROM site.assets FINAL WHERE path = 'index.html') AS tpl,
    -- See the note on __V__ at the top. Sorted, so the hash does not depend on the order
    -- groupArray happens to see the rows in.
    (SELECT lower(hex(cityHash64(arraySort(groupArray(cityHash64(body))))))
     FROM site.assets FINAL) AS ver,

    -- A live size if the reader has one, the recorded size otherwise. The published database is
    -- attached with lazy_load_tables = true, so system.tables.total_rows is NULL for every table
    -- nobody has touched - which is nearly all of them - and reading it alone showed zeroes on
    -- every row. site_tables carries the figure measured on the writer at refresh time.
    sizes AS
    (
        SELECT st.dataset                              AS name,
               sum(ifNull(t.total_rows,  if(u.table != '', u.rows, __ST_ROWS__)))  AS rows,
               sum(ifNull(t.total_bytes, if(u.table != '', u.bytes, __ST_BYTES__))) AS bytes,
               sum(ifNull(t.total_bytes_uncompressed,
                          if(u.table != '', u.bytes_uncompressed, __ST_BYTES_U__))) AS bytes_uncompressed,
               -- When rows last arrived in any of its tables. See __STATS__ at the top.
               max(toUInt32(u.last_update))            AS last_update,
               count()                                 AS n_tables
        FROM datasets.site_tables AS st FINAL
        LEFT JOIN system.tables AS t ON t.database = 'datasets' AND t.name = st.name
        LEFT JOIN __STATS__ AS u ON u.table = st.name
        GROUP BY st.dataset
    ),
    rows AS
    (
        SELECT tuple(d.name, d.title, d.summary,
                     -- The search index. The whole README goes in: searching "documentation"
                     -- has to mean the documentation, not just the title.
                     d.readme,
                     d.tags, ifNull(s.rows, 0), ifNull(s.bytes, 0),
                     ifNull(s.bytes_uncompressed, 0), ifNull(s.n_tables, 0),
                     ifNull(s.last_update, 0), k.stars
               )::Tuple(name String, title String, summary String, doc String,
                        tags Array(String), rows UInt64, bytes UInt64,
                        bytes_uncompressed UInt64, tables UInt64, updated UInt32,
                        stars UInt64) AS r
        FROM datasets.site_datasets AS d FINAL
        LEFT JOIN sizes AS s ON s.name = d.name
        -- See __STARS__ at the top. A dataset nobody has starred has no row: 0.
        LEFT JOIN __STARS__ AS k ON k.dataset = d.name
        -- An empty dataset is not listed: one that is defined but not loaded yet, or whose
        -- tables are all empty, is a row of zeroes that promises data a visitor cannot query.
        -- Its own page stays reachable at /dataset/<name>; only the list leaves it out.
        WHERE ifNull(s.rows, 0) > 0
        ORDER BY d.name
    ),
    (SELECT toJSONString(groupArray(r)) FROM rows) AS data,
    -- The headline count is of the datasets listed, so it agrees with the list under it.
    (SELECT count() FROM rows) AS n,
    (SELECT sum(rows) FROM sizes)  AS all_rows,
    (SELECT sum(bytes) FROM sizes) AS all_bytes,
    (SELECT sum(bytes_uncompressed) FROM sizes) AS all_bytes_uncompressed
-- The data goes in last, and the order is not arbitrary. The JSON carries every README
-- verbatim, and a README is perfectly entitled to contain the text __COUNT__; substituting the
-- data first and the counters afterwards would rewrite the inside of somebody's documentation.
-- replaceAll rather than replaceOne because the templates use a placeholder more than once.
SELECT replaceOne(replaceAll(replaceAll(replaceAll(replaceAll(replaceAll(
           tpl,
           '__V__',     ver),
           '__COUNT__', toString(n)),
           '__ROWS__',  formatReadableQuantity(all_rows)),
           '__BYTES__', formatReadableSize(all_bytes)),
           '__BYTES_U__', formatReadableSize(all_bytes_uncompressed)),
           '__DATA__',  data) AS body;

CREATE HANDLER site_index URL '/datasets' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT body FROM site.index_page
-- The metadata tables are on R2 with no cache in front of them, so building a page fetches them
-- (56 GETs, 28 MB for a dataset page, ~0.6 s). The finished page is therefore kept in the query
-- cache for five minutes (keyed by the query text and the {ds} parameter), and a repeat view
-- does no work at all (3 ms). The live sizes from system.tables may be up to five minutes old -
-- they are hourly figures anyway - hence query_cache_system_table_handling = 'save', without
-- which the query cache refuses the query. (The userspace page cache cannot help here: see
-- infra/reader/config.d/site-cache-and-log.yaml.)
SETTINGS http_response_headers = {'Content-Type': 'text/html; charset=UTF-8'},
         enable_http_compression = 1,
         use_query_cache = 1,
         query_cache_ttl = 300,
         query_cache_system_table_handling = 'save'
FORMAT RawBLOB;

-- A dataset page. The name is a path segment, captured by the regexp and used as a query
-- parameter, so it is bound rather than interpolated and cannot be made to mean anything else.
CREATE HANDLER site_dataset URL REGEXP '/dataset/(?P<ds>[A-Za-z0-9_]+)' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
WITH
    (SELECT body FROM site.assets FINAL WHERE path = 'dataset.html') AS tpl,
    -- See the note on __V__ at the top. Sorted, so the hash does not depend on the order
    -- groupArray happens to see the rows in.
    (SELECT lower(hex(cityHash64(arraySort(groupArray(cityHash64(body))))))
     FROM site.assets FINAL) AS ver,

    tbls AS
    (
        SELECT tuple(st.name,
                     ifNull(t.total_rows,  if(u.table != '', u.rows, __ST_ROWS__)),
                     ifNull(t.total_bytes, if(u.table != '', u.bytes, __ST_BYTES__)),
                     ifNull(t.total_bytes_uncompressed,
                            if(u.table != '', u.bytes_uncompressed, __ST_BYTES_U__)),
                     toUInt32(u.last_update), st.attach_sql)
               ::Tuple(name String, rows UInt64, bytes UInt64, bytes_uncompressed UInt64,
                       updated UInt32, create String) AS r
        FROM datasets.site_tables AS st FINAL
        LEFT JOIN system.tables AS t ON t.database = 'datasets' AND t.name = st.name
        LEFT JOIN __STATS__ AS u ON u.table = st.name
        WHERE st.dataset = {ds:String}
        ORDER BY st.name
    ),
    qs AS
    (
        SELECT tuple(title, note, sql)::Tuple(title String, note String, sql String) AS r
        FROM datasets.site_queries FINAL
        WHERE dataset = {ds:String}
        ORDER BY seq, file
    ),
    (SELECT toJSONString(groupArray(r)) FROM tbls) AS tables_json,
    (SELECT toJSONString(groupArray(r)) FROM qs)   AS queries_json,
    -- Every dataset's name, so the page can tell a README link that points at a sibling dataset
    -- (`../cve/`) from one that points at a file in the repository (`../lib/common.sh`). A
    -- hundred-odd short strings; the page is already hundreds of times that.
    (SELECT toJSONString(groupArray(name)) FROM
        (SELECT name FROM datasets.site_datasets FINAL ORDER BY name)) AS names_json,
    page AS
    (
        SELECT toJSONString(tuple(d.name, d.title, d.tags, d.update_mode, d.schedule,
                                  k.stars, d.readme)
               ::Tuple(name String, title String, tags Array(String),
                       update_mode String, schedule String, stars UInt64, readme String)) AS j
        FROM datasets.site_datasets AS d FINAL
        LEFT JOIN __STARS__ AS k ON k.dataset = d.name
        WHERE d.name = {ds:String}
    ),
    ifNull((SELECT any(title) FROM datasets.site_datasets FINAL WHERE name = {ds:String}), '')
        AS page_title
-- The <title> is the name and the README's title, as "cpp: C and C++ on GitHub - ...", so a
-- tab, a bookmark or a search result says what the dataset is. It goes in first, as a README
-- title is entitled to contain __NAME__; escaped, being text inside an element. A dataset with
-- no row (or an empty title) gets the bare name.
-- The name is substituted next and everywhere (it appears in the heading),
-- the data last - the README in that data may itself contain the text __NAME__.
--
-- The page object is three queries stitched together: the dataset's own row, its tables and its
-- examples. Stitching the JSON rather than building one nested value keeps each part a plain,
-- readable SELECT.
SELECT replaceOne(replaceAll(replaceAll(replaceOne(
           tpl,
           '__TITLE__', encodeXMLComponent(concat({ds:String}, if(page_title = '', '',
                                                     concat(': ', page_title))))),
           '__V__',    ver),
           '__NAME__', {ds:String}),
           '__DATA__',
           concat(substring((SELECT j FROM page), 1, length((SELECT j FROM page)) - 1),
                  ',"tables":', tables_json, ',"queries":', queries_json,
                  ',"datasets":', names_json, '}'))
-- The metadata tables are on R2 with no cache in front of them, so building a page fetches them
-- (56 GETs, 28 MB for a dataset page, ~0.6 s). The finished page is therefore kept in the query
-- cache for five minutes (keyed by the query text and the {ds} parameter), and a repeat view
-- does no work at all (3 ms). The live sizes from system.tables may be up to five minutes old -
-- they are hourly figures anyway - hence query_cache_system_table_handling = 'save', without
-- which the query cache refuses the query. (The userspace page cache cannot help here: see
-- infra/reader/config.d/site-cache-and-log.yaml.)
SETTINGS http_response_headers = {'Content-Type': 'text/html; charset=UTF-8'},
         enable_http_compression = 1,
         use_query_cache = 1,
         query_cache_ttl = 300,
         query_cache_system_table_handling = 'save'
FORMAT RawBLOB;

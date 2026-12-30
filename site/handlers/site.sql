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
--
-- __SITE__ is the address the site calls its own, https://trillionrows.com unless SITE_CANONICAL
-- says otherwise. The same pages are served under several names, so every page names this one as
-- canonical, whichever it was requested from, and search engines count them as one site.
-- In the templates it is __URL__, which the queries replace with it.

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
DROP HANDLER IF EXISTS site_card;
DROP HANDLER IF EXISTS site_robots;
DROP HANDLER IF EXISTS site_sitemap;
DROP HANDLER IF EXISTS site_llms;
DROP HANDLER IF EXISTS site_search;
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

-- A live size if the reader has one, the recorded size otherwise. The published database is
-- attached with lazy_load_tables = true, so system.tables.total_rows is NULL for every table
-- nobody has touched - which is nearly all of them - and reading it alone showed zeroes on
-- every row. site_tables carries the figure measured on the writer at refresh time.
CREATE OR REPLACE VIEW site.dataset_sizes DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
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
GROUP BY st.dataset;

-- The summaries as plain text. They are markdown in the READMEs, so links are reduced to their
-- text and the emphasis is dropped.
CREATE OR REPLACE VIEW site.summaries DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT name,
       trim(replaceRegexpAll(replaceRegexpAll(replaceRegexpAll(summary,
           '!?\\[([^\\]]*)\\]\\([^)]*\\)', '\\1'), '[`*]', ''), '\\s+', ' ')) AS plain
FROM datasets.site_datasets FINAL;

-- The datasets the site lists: what the sitemap, llms.txt and the preview cards (site/cards.py)
-- are made from.
CREATE OR REPLACE VIEW site.listing DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT d.name AS name, if(d.title = '', d.name, d.title) AS title, d.tags AS tags,
       s.rows AS rows, s.bytes AS bytes, s.last_update AS last_update
FROM datasets.site_datasets AS d FINAL
INNER JOIN site.dataset_sizes AS s ON s.name = d.name
WHERE s.rows > 0;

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

    sizes AS (SELECT * FROM site.dataset_sizes),
    rows AS
    (
        -- Not the README: the page fetches those separately, see site_search.
        SELECT tuple(d.name, d.title, d.tags, ifNull(s.rows, 0), ifNull(s.bytes, 0),
                     ifNull(s.bytes_uncompressed, 0), ifNull(s.n_tables, 0),
                     ifNull(s.last_update, 0), k.stars
               )::Tuple(name String, title String,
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
    -- The list as HTML, which the script replaces with the full one. It is what a visitor sees
    -- before the script runs, and all that a crawler sees if it runs no scripts.
    (SELECT arrayStringConcat(groupArray(concat(
         '<tr class="top"><td colspan="8"><a class="dsname" href="/dataset/', r.name, '">', r.name,
         '</a></td></tr><tr class="desc"><td colspan="8">', encodeXMLComponent(r.title),
         '</td></tr>')), '\n') FROM rows) AS list_html,
    (SELECT sum(rows) FROM sizes)  AS all_rows,
    (SELECT sum(bytes) FROM sizes) AS all_bytes,
    (SELECT sum(bytes_uncompressed) FROM sizes) AS all_bytes_uncompressed
-- The data goes in last, and the order is not arbitrary. The JSON carries the titles of
-- the READMEs verbatim, and a title is perfectly entitled to contain the text __COUNT__;
-- substituting the data first and the counters afterwards would rewrite it.
-- replaceAll rather than replaceOne because the templates use a placeholder more than once.
SELECT replaceOne(replaceOne(replaceAll(replaceAll(replaceAll(replaceAll(replaceAll(replaceAll(
           tpl,
           '__URL__',   '__SITE__'),
           '__V__',     ver),
           '__COUNT__', toString(n)),
           '__ROWS__',  formatReadableQuantity(all_rows)),
           '__BYTES__', formatReadableSize(all_bytes)),
           '__BYTES_U__', formatReadableSize(all_bytes_uncompressed)),
           '__LIST__',  list_html),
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

-- The text the search box looks through, as {"<dataset>": "<README>"}. The whole README goes in:
-- searching "documentation" has to mean the documentation, not just the title. It is fifteen times
-- the rest of the list page, so the page fetches it after it has loaded.
CREATE HANDLER site_search URL '/search.json' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT toJSONString(mapFromArrays(groupArray(name), groupArray(readme)))
FROM (SELECT name, readme FROM datasets.site_datasets FINAL ORDER BY name)
SETTINGS http_response_headers = {'Content-Type': 'application/json; charset=UTF-8',
                                  'Cache-Control': 'max-age=300'},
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
    -- Read once and used several times: each reading is a round of requests to the bucket.
    (SELECT groupArray(r) FROM tbls) AS tables,
    toJSONString(tables) AS tables_json,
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
    -- An aggregate, so that there is a row even for a dataset that does not exist.
    (SELECT tuple(any(title), any(readme), any(tags))
     FROM datasets.site_datasets FINAL WHERE name = {ds:String}) AS own,
    own.1 AS page_title,
    own.2 AS page_readme,
    (SELECT any(plain) FROM site.summaries WHERE name = {ds:String}) AS summary,
    arraySum(t -> t.rows, tables) AS total_rows,
    arrayMax(t -> t.updated, tables) AS last_update,
    if(total_rows = 0, '', concat(formatReadableQuantity(total_rows), ' rows, ',
                                  formatReadableSize(arraySum(t -> t.bytes, tables)),
                                  ' compressed, in ', toString(length(tables)),
                                  if(length(tables) = 1, ' table', ' tables'))) AS size_text,
    if(ifNull(summary, '') != '', assumeNotNull(summary),
       concat(if(page_title = '', {ds:String}, page_title),
              ': a public dataset to query or attach in ClickHouse. ', size_text)) AS about,
    -- A search result shows about 160 characters and a preview about 200, so it is cut at a word.
    if(lengthUTF8(about) <= 200, about,
       concat(replaceRegexpOne(substringUTF8(about, 1, 199), '[\\s,;:]+\\S*$', ''), '…'))
        AS description,
    -- Only what one request can deliver in full; a larger table has to be attached.
    arrayFilter(t -> t.rows BETWEEN 1 AND 100000000 AND t.bytes <= 100000000, tables) AS downloads,
    -- schema.org annotations, which is what Google Dataset Search indexes. Every slash comes out
    -- of toJSONString escaped, so no text can close the <script> element. The license and the
    -- creator are left out: they are in the README, as prose, and a guess would be worse.
    concat('{"@context":"https://schema.org","@graph":[{"@type":"Dataset"',
           ',"@id":', toJSONString(concat('__SITE__/dataset/', {ds:String})),
           ',"url":', toJSONString(concat('__SITE__/dataset/', {ds:String})),
           ',"name":', toJSONString(if(page_title = '', {ds:String}, page_title)),
           ',"alternateName":', toJSONString({ds:String}),
           -- Google wants 50 to 5000 characters.
           ',"description":', toJSONString(substringUTF8(concat(about,
               ' Public dataset for ClickHouse', if(size_text = '', '', ': '), size_text, '.'),
               1, 5000)),
           ',"keywords":', toJSONString(own.3),
           ',"isAccessibleForFree":true',
           ',"image":', toJSONString(concat('__SITE__/og/', {ds:String}, '.png')),
           if(size_text = '', '', concat(',"size":', toJSONString(size_text))),
           if(last_update = 0, '', concat(',"dateModified":"', toString(toDate(last_update, 'UTC')), '"')),
           ',"includedInDataCatalog":{"@type":"DataCatalog","name":"ClickHouse datasets"',
           ',"url":"__SITE__/"}',
           if(downloads = [], '', concat(',"distribution":[', arrayStringConcat(arrayMap(t ->
                concat('{"@type":"DataDownload","name":', toJSONString(t.name),
                       ',"encodingFormat":"application/vnd.apache.parquet","contentUrl":',
                       toJSONString(concat('__SITE__/datasets/', t.name, '.parquet__USER_ARG__')), '}'),
                downloads), ','), ']')),
           '},{"@type":"BreadcrumbList","itemListElement":[',
           '{"@type":"ListItem","position":1,"name":"datasets","item":"__SITE__/"},',
           '{"@type":"ListItem","position":2,"name":', toJSONString({ds:String}), '}]}]}')
        AS json_ld,
    -- Everything but the README and the data, in two halves around the README.
    splitByString('__README__',
        replaceOne(replaceAll(replaceAll(replaceAll(replaceAll(replaceAll(replaceOne(
           tpl,
           '__TITLE__', encodeXMLComponent(concat({ds:String}, if(page_title = '', '',
                                                     concat(': ', page_title))))),
           '__HEADLINE__', encodeXMLComponent(if(page_title = '', {ds:String}, page_title))),
           '__DESCRIPTION__', encodeXMLComponent(description)),
           '__URL__',  '__SITE__'),
           '__V__',    ver),
           '__NAME__', {ds:String}),
           '__JSON_LD__', json_ld)) AS parts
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
SELECT concat(parts[1], encodeXMLComponent(page_readme), replaceOne(parts[2], '__DATA__',
           concat(substring((SELECT j FROM page), 1, length((SELECT j FROM page)) - 1),
                  ',"tables":', tables_json, ',"queries":', queries_json,
                  ',"datasets":', names_json, '}')))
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

-- ---------- for crawlers ----------

-- The preview cards, drawn by the installer into a table of their own: they are not in
-- site.assets because their figures change with every install, and that would change __V__ and
-- drop everybody's cached play.js. A dataset without one, being newer than the last install,
-- gets the card of the collection.
CREATE HANDLER site_card URL REGEXP '/og/(?P<card>[A-Za-z0-9_]+)[.]png' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT body FROM site.cards WHERE name IN ({card:String}, 'index')
ORDER BY name = {card:String} DESC LIMIT 1
SETTINGS http_response_headers = {'Content-Type': 'image/png', 'Cache-Control': 'max-age=86400'}
FORMAT RawBLOB;

-- What is kept from crawlers is the data: /datasets/<table>.<format> is a whole table, up to
-- terabytes, and /?query= runs a query. `$` ends a path, so the list itself is not affected.
CREATE HANDLER site_robots URL '/robots.txt' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT 'User-agent: *
Allow: /datasets$
Disallow: /datasets/
Disallow: /?
Disallow: /query

Sitemap: __SITE__/sitemap.xml
'
SETTINGS http_response_headers = {'Content-Type': 'text/plain; charset=UTF-8',
                                  'Cache-Control': 'max-age=86400'}
FORMAT RawBLOB;

CREATE HANDLER site_sitemap URL '/sitemap.xml' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT concat('<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
<url><loc>__SITE__/</loc></url>
', arrayStringConcat(groupArray(concat('<url><loc>__SITE__/dataset/', name, '</loc>',
    if(last_update = 0, '', concat('<lastmod>', toString(toDate(last_update, 'UTC')), '</lastmod>')),
    '</url>')), '\n'), '
</urlset>
')
FROM (SELECT name, last_update FROM site.listing ORDER BY name)
SETTINGS http_response_headers = {'Content-Type': 'application/xml; charset=UTF-8'},
         enable_http_compression = 1,
         use_query_cache = 1,
         query_cache_ttl = 300,
         query_cache_system_table_handling = 'save'
FORMAT RawBLOB;

-- The list for a language model (llmstxt.org): what is here and how to query it, in markdown.
CREATE HANDLER site_llms URL '/llms.txt' DEFINER = CURRENT_USER SQL SECURITY DEFINER AS
SELECT concat('# ClickHouse datasets

> ', toString(count()), ' public datasets, ', formatReadableQuantity(sum(rows)), ' rows, that any ClickHouse 26.11+ can attach and query in place, with no account and no credentials.

Attach the whole collection (metadata only, nothing is downloaded), then query `datasets.<table>`:

```sql
ATTACH DATABASE datasets UUID ''e053c139-f7b8-4c82-acb7-6b259c5b19e8'' ENGINE = Atomic
SETTINGS disk = disk(type = ''s3_plain_rewritable'',
                     endpoint = ''https://data.clickhouse.com/public-datasets/db/'',
                     no_sign_request = true, readonly = true),
         lazy_load_tables = true;
```

The page of a dataset has its tables, example queries and documentation, including its license.

## Datasets

', arrayStringConcat(groupArray(concat('- [', name, '](__SITE__/dataset/', name, '): ', title,
    ' (', formatReadableQuantity(rows), ' rows)')), '\n'), '
')
FROM (SELECT name, title, rows FROM site.listing ORDER BY name)
SETTINGS http_response_headers = {'Content-Type': 'text/plain; charset=UTF-8'},
         enable_http_compression = 1,
         use_query_cache = 1,
         query_cache_ttl = 300,
         query_cache_system_table_handling = 'save'
FORMAT RawBLOB;

-- The website's static files, stored in the database so the server can serve them.
--
-- The site has no backend other than ClickHouse, so its stylesheet, script and HTML templates
-- have to live somewhere ClickHouse can read: here. They are loaded from site/static/ by the
-- same populate that fills the metadata, so editing a file in the repository and re-running it
-- is the whole deployment.
--
--     SELECT path, content_type, length(body) FROM datasets.site_assets ORDER BY path
ATTACH TABLE datasets.site_assets UUID 'b1a34b78-0a21-58c8-b49e-cfb2a4501d30'
(
    path String COMMENT 'Filename as served under /static/, or a template name',
    content_type String,
    body String,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY path
SETTINGS disk = 'datasets', refresh_parts_interval = 300;

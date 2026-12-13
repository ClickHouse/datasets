-- Plain full-text filtering still works: articles mentioning ClickHouse or column stores.
SELECT id, title, substring(text, 1, 200) FROM dbpedia WHERE text ILIKE '%column-oriented%' LIMIT 1000;

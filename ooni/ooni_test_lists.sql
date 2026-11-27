-- The Citizen Lab test lists: the URLs OONI Probe tests for web censorship, a global list and one
-- per country, each URL with a category - news, human rights, LGBTQ+, circumvention tools and 26
-- more. The current state of github.com/citizenlab/test-lists, reloaded whole on every update.
-- Join ooni_fastpath.input to url to break web_connectivity results down by category.
-- CC BY-NC-SA 4.0, like the measurements; see LICENSE-ooni.md.
ATTACH TABLE datasets.ooni_test_lists UUID '0efd5230-c38f-54ed-8562-8c22270bbf41'
(
    list LowCardinality(String) COMMENT '''global'', ''cis'', or the ISO 3166-1 alpha-2 code of the country, lower case',
    url String,
    category_code LowCardinality(String) COMMENT 'NEWS, HUMR, LGBT, ANON, POLR, COMT, ...',
    category_description LowCardinality(String),
    date_added Nullable(Date),
    source LowCardinality(String) COMMENT 'Who contributed the URL',
    notes String
)
ENGINE = MergeTree
ORDER BY (list, url)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

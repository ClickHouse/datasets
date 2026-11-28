-- One row per distribution file ever uploaded to PyPI - every wheel and sdist of every release -
-- with the metadata the uploader declared. ClickPy's `pypi.projects`, which ClickPy reloads daily
-- from bigquery-public-data.pypi.distribution_metadata; replaced here in full every day.
--
-- Despite the name it is not one row per project: a release with wheels for twenty platforms is
-- twenty rows. `name` is as uploaded, so the same project can appear under different spellings
-- (Foo_Bar, foo-bar); clickpy_pypi.project is the normalised name. `description` is the README and
-- is almost all of the table's size.
ATTACH TABLE datasets.clickpy_projects UUID 'f2256cbd-9a57-5c5a-bf2a-b742b301243f'
(
    metadata_version String,
    name String,
    version String,
    summary String,
    description String,
    description_content_type String,
    author String,
    author_email String,
    maintainer String,
    maintainer_email String,
    license String,
    keywords String,
    classifiers Array(String),
    platform Array(String),
    home_page String,
    download_url String,
    requires_python String,
    requires Array(String),
    provides Array(String),
    obsoletes Array(String),
    requires_dist Array(String),
    provides_dist Array(String),
    obsoletes_dist Array(String),
    requires_external Array(String),
    project_urls Array(String),
    uploaded_via String,
    upload_time DateTime64(3),
    filename String,
    size Int64,
    path String,
    python_version String,
    packagetype String,
    comment_text String,
    has_signature Bool,
    md5_digest String,
    sha256_digest String,
    blake2_256_digest String
)
ENGINE = MergeTree
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

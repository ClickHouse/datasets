-- Every public Docker Hub repository as of early May 2020: 3,364,529 of them, from Lin, Nadi and
-- Khazaei's ICSME 2020 data set (the `image` table of their dump; CC BY 4.0, see README.md).
--
-- One row per repository, keyed by its name. Docker Hub calls a repository an "image"; so does the
-- source, and so does this table. The counts (stars, pulls, tags, builds) are one reading taken
-- when the crawl visited the repository, between late 2019 and May 2020.
--
-- 5,121 rows carry only the name, publisher, dates and descriptions: every other column is NULL in
-- the source, as if the crawler's request for the repository's details failed.
--
-- What is not here: `affiliation`, NULL in every row of the source.
ATTACH TABLE datasets.docker_hub_2020_images UUID '81ae6138-325e-5dc2-b6c7-5a0cab9d911d'
(
    image_name String COMMENT 'namespace/repository, e.g. library/nginx; the key',
    publisher LowCardinality(String) COMMENT 'Docker Hub user or organisation that owns it; docker_hub_2020_users.username',
    created_at DateTime64(6, 'UTC'),
    updated_at DateTime64(6, 'UTC') COMMENT 'last push, as Docker Hub reported it',
    short_description String COMMENT ''''' on 2,500,024 repositories',
    source LowCardinality(String) COMMENT 'community on all but 501: store (286) and external (215) are Docker Store listings, which have no details',
    certification_status LowCardinality(String),
    repository_type LowCardinality(Nullable(String)) COMMENT 'image where set; NULL on 736,763',
    status Nullable(Int16) COMMENT 'Docker Hub''s repository status: 1 on 3,003,155, 0 on 356,253',
    is_private Nullable(Bool),
    is_automated Nullable(Bool) COMMENT 'built by Docker Hub''s automated builds from a linked repository',
    star_count Nullable(UInt32),
    pull_count Nullable(UInt64),
    is_migrated Nullable(Bool),
    has_starred Nullable(Bool) COMMENT 'whether the crawling account had starred it; false throughout',
    full_description Nullable(String) COMMENT 'the repository''s README on Docker Hub; NULL where it was not fetched, '''' where it is empty',
    tags_count Nullable(UInt32),
    tags Array(UInt32) COMMENT 'ids of its rows in docker_hub_2020_tags; [] where the details are missing',
    builds_count Nullable(UInt32),
    builds Array(UInt32) COMMENT 'ids of its rows in docker_hub_2020_builds',
    latest_dockerfile Nullable(String) COMMENT 'the Dockerfile Docker Hub shows for automated builds; '''' on 2,987,998',
    source_repo_id Nullable(UInt32) COMMENT 'docker_hub_2020_repositories.repo_id of the git repository it was matched to',
    source_repo Nullable(String) COMMENT 'owner/name of that git repository',
    source_repo_location LowCardinality(Nullable(String)) COMMENT 'GitHub or Bitbucket',
    source_repo_source LowCardinality(Nullable(String)) COMMENT 'how the match was made: CI (Docker Hub''s build link) or NameMatch'
)
ENGINE = MergeTree
ORDER BY image_name
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

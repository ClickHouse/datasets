# Docker Hub in May 2020 — every repository, its tags, and the git history behind it

Every public repository on Docker Hub as of 3 May 2020 — 3,364,529 of them — with all 30.9 million
tags (one row per platform), 2.95 million automated builds, and, for the 378,615 GitHub and
Bitbucket repositories the images were built from, 23.4 million commits, 124 million changed files
and every version of every Dockerfile. Collected by Changyuan Lin, Sarah Nadi and Hamzeh Khazaei for
[A Large-scale Data Set and an Empirical Study of Docker Images Hosted on Docker Hub](https://github.com/pacslab/publications/raw/master/pdf/lin2020docker.pdf)
(ICSME 2020), and published on Zenodo.

- Source: [`docker_dataset.sql`](https://zenodo.org/record/3862987) — one 39.4 GB PostgreSQL
  dump; schema, miners and the paper's notebooks in
  [linncy/icsme2020-docker-study](https://github.com/linncy/icsme2020-docker-study)
- Coverage: Docker Hub repositories created 2013-04-30 to 2020-05-03; the authors put it at 98.38%
  of the repositories Docker Hub had on 3 May 2020
- Updates: none — the record is frozen (see [`update/README.md`](update/README.md)). A collection
  of our own from Docker Hub is a separate dataset.
- License: **CC BY 4.0** — see [License and attribution](#license-and-attribution)

## Tables

| Table | Rows | Description |
|---|---|---|
| `docker_hub_2020_images` | 3,364,529 | one Docker Hub repository: publisher, dates, stars, pulls, README, its git source |
| `docker_hub_2020_tags` | 30,896,696 | one platform of one tag: architecture, OS, digest, size, last push |
| `docker_hub_2020_builds` | 2,952,148 | one Docker Hub automated build |
| `docker_hub_2020_users` | 1,273,336 | the Docker Hub accounts that publish them |
| `docker_hub_2020_repositories` | 378,615 | the GitHub / Bitbucket repository an image was built from |
| `docker_hub_2020_commits` | 23,376,349 | every commit of those repositories |
| `docker_hub_2020_changed_files` | 124,192,028 | every file each commit changed; patches for Dockerfiles only |
| `docker_hub_2020_dockerfiles` | 1,920,195 | every committed version of every Dockerfile, whole, with its diff |
| `docker_hub_2020_github_users` | 144,294 | owners of the GitHub repositories |
| `docker_hub_2020_bitbucket_users` | 2,601 | owners of the Bitbucket repositories |

`docker_hub_2020_images.image_name` joins to `tags`, `builds` and `dockerfiles`;
`images.source_repo_id` to `repositories.repo_id`, which joins to `commits`, `changed_files` and
`dockerfiles`. `images.publisher` is `users.username`.

## Things to know

- **One reading, mid-crawl.** Stars, pulls, tag lists and sizes are what Docker Hub returned when
  the crawler reached that repository, between late 2019 and 3 May 2020 — not one instant.
- **Docker Hub's word for a repository is "image".** The source keeps it (`image`, `image_name`),
  and so do these tables. A *tag* row is one platform of one tag: a multi-arch tag has a row each
  for amd64, arm/v7, arm64 and so on, with its own digest and size.
- **5,121 repositories have only a name.** Publisher, dates and descriptions are there; status,
  counts and tag and build lists are NULL in the source, as if the request for their details failed.
  501 of them are Docker Store listings (`source` = `store` or `external`).
- **Pull counts top out at 2,147,483,647.** The source stored them as a 32-bit integer, and three
  repositories (portainer/portainer, v2tec/watchtower, cfcommunity/slack-notification-resource)
  sit exactly at the limit: they had more pulls than that, and how many more is lost.
- **Sizes are compressed bytes, as Docker Hub reports them.** `full_size` and `image_size` are
  `-1` on 165 tag rows (Docker Hub did not know) and `full_size` is 0 on 6,608,088.
- **The id lists are the source's, and not quite complete.** `images.tags` names 30,896,423 of the
  30,896,696 tag rows and `images.builds` 2,952,002 of 2,952,148: 273 tags and 146 builds belong to
  an image whose list leaves them out. Join on `image_name` rather than through the lists.
  `repositories.commits` and `commits.changed_files` are complete.
- **The git data is every commit, not just Dockerfile commits.** `changed_files.patch` is kept only
  for Dockerfiles (NULL on 122,174,900 rows); `dockerfiles` has each version in full.
  `commit_sha` is not unique — 23.4 M commits carry 17.1 M distinct hashes, because forks of one
  project share history and each is mined separately.
- **Git dates are the committer's clock.** 280 commits are at the epoch, 1970-01-01 00:00:00 UTC
  (git's zero date), and five are after the crawl, up to 2030.
- **The source matched images to git repositories two ways** (`source_repo_source`): `CI`, from
  Docker Hub's automated-build link, and `NameMatch`, by name. 440,057 images have a source
  repository.
- **Personal data.** The user tables hold what account holders put on their public profiles,
  including 45,942 public GitHub profile emails, as published by the authors.
- **Columns left out:** `image.affiliation` and `tag.tag_id`, NULL in every row of the source.
  Everything else is here; JSON arrays became ClickHouse arrays and maps, and the timestamps, which
  the dump writes in its server's local time (`-06`/`-07`), are stored in UTC.

## How it is loaded

[`populate/run.sh`](populate/run.sh) downloads the dump with eight connections (Zenodo serves one at
about 1 MB/s) and checks the MD5 Zenodo publishes; [`split.awk`](split.awk) cuts it into its ten
COPY blocks, keeping each block's column list and row count; and each block is read by
clickhouse-local as TSV — PostgreSQL's COPY text format uses the same escapes — and converted with
casts that fail on anything unexpected: a negative number in an unsigned column, a timestamp that
does not parse, invalid JSON. Each table goes through a staging table that must hold exactly the
block's row count. The whole load is about an hour, most of it the download.

## License and attribution

The data set is published on Zenodo under the
[Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/)
license. Cite it as:

> Changyuan Lin, Sarah Nadi and Hamzeh Khazaei. A Large-scale Data Set and an Empirical Study of
> Docker Images Hosted on Docker Hub. In *Proceedings of the 36th IEEE International Conference on
> Software Maintenance and Evolution (ICSME)*, 2020.
> Data: [doi:10.5281/zenodo.3862987](https://doi.org/10.5281/zenodo.3862987)

Changes made here: the tables are converted from PostgreSQL to ClickHouse and renamed, JSON arrays
became typed arrays, timestamps are in UTC, and two columns that are NULL throughout were dropped.

## See also

- [`debian_binary`](../debian_binary/) — every file of every Debian package, the layer most images
  start from
- [`github_events`](../github_events/) — the GitHub event stream the source repositories live in

# Join Order Benchmark — 113 queries over a real, highly correlated IMDb snapshot

113 analytical queries over a real, highly correlated dataset (a 2013 snapshot of IMDb, 74 million rows
in 21 tables) that stress the query optimizer: cardinality estimation and join ordering. The de facto
standard optimizer benchmark since Leis et al., "How Good Are Query Optimizers, Really?" (VLDB 2015).

- Source: https://github.com/gregrahn/join-order-benchmark (data: `imdb.tgz`); raw mirrored at `raw/job/imdb.tgz`
- Updates: none

## Tables

21 tables prefixed `job_`: `job_title` (2.5 M), `job_name` (4.2 M), `job_cast_info` (36 M), `job_movie_info` (14.8 M),
`job_movie_keyword`, `job_movie_companies`, `job_person_info`, `job_char_name`, `job_aka_name`, `job_aka_title`,
`job_company_name`, `job_complete_cast`, `job_movie_info_idx`, `job_movie_link`, `job_keyword`, `job_info_type`,
`job_kind_type`, `job_link_type`, `job_role_type`, `job_company_type`, `job_comp_cast_type`.

## Queries

The 113 queries (33 families, `1a` .. `33c`) are in [`queries/`](queries/) with table names prefixed `job_`.

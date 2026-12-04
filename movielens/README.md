# movielens — every MovieLens release, 122 million ratings

The ratings benchmark of recommender-systems research, every release of it: GroupLens's samples of
the [MovieLens](https://movielens.org) film-recommendation service, from ml-100k (1998) to ml-32m
(2023), with the tags, film metadata, links to IMDb and TMDB, demographics where they exist, the
tag genome, and the trailers.

- Source: [GroupLens Research](https://grouplens.org/datasets/movielens/), University of Minnesota —
  `https://files.grouplens.org/datasets/movielens/`
- License: the MovieLens usage licence (below) — research use; no commercial use without permission;
  redistribution allowed under the same conditions. Catalogued here under those conditions.
- Size: 122,033,823 ratings, 5.99 M tag applications, 45.8 M genome scores across eight releases;
  926 MiB stored

## Tables

| Table | Rows | Description |
|---|---|---|
| `movielens_ratings` | 122,033,823 | one rating: release, user, film, stars, time; ml-100k's split membership |
| `movielens_tags` | 5,986,574 | one free-text tag applied by a user to a film (ml-10m and after) |
| `movielens_movies` | 289,811 | one film of one release: title, name and year split out, genres |
| `movielens_links` | 273,565 | IMDb and TMDB ids (ml-20m and after) |
| `movielens_users` | 6,983 | demographics: ml-100k's and ml-1m's, the only releases with any |
| `movielens_genome_tags` | 3,384 | the 1,128 tags of the tag genome, per release |
| `movielens_genome_scores` | 45,766,344 | how strongly each genome tag applies to each film, 0 to 1 |
| `movielens_trailers` | 25,623 | a YouTube trailer id for ml-20m's films (ml-20m-youtube) |

## The releases

| `release` | Ratings | Users | Films | Period | Notes |
|---|---|---|---|---|---|
| `ml-100k` | 100,000 | 943 | 1,682 | 1997-09 – 1998-04 | demographics; the u1–u5, ua, ub splits; own movie ids |
| `ml-1m` | 1,000,209 | 6,040 | 3,883 | 2000-04 – 2003-02 | demographics as codes; users who joined in 2000 |
| `ml-10m` | 10,000,054 | 69,878 | 10,681 | 1995-01 – 2009-01 | first with tags and half stars |
| `ml-20m` | 20,000,263 | 138,493 | 27,278 | 1995-01 – 2015-03 | first with links and the tag genome |
| `ml-25m` | 25,000,095 | 162,541 | 62,423 | 1995-01 – 2019-11 | the current stable benchmark |
| `ml-32m` | 32,000,204 | 200,948 | 87,585 | 1995-01 – 2023-10 | the newest stable benchmark; no genome |
| `ml-latest` | 33,832,162 | 330,975 | 86,537 | 1995-01 – 2023-07 | "latest", frozen since 2023-07-20 |
| `ml-latest-small` | 100,836 | 610 | 9,742 | 1996-03 – 2018-09 | for teaching |

Users are those with ratings — ml-10m's README counts 71,567 because it selected users for tags
separately, and 1,689 of them only tagged. The films column is the release's movie list; some films
have no ratings. `release` leads every
sort key, and nearly every question should name one: the releases are overlapping samples of the
same service, so one person's rating of one film can appear in five of them. **User ids are per
release** — each sample was anonymised on its own — while movie ids are shared by every release from
ml-1m on (Toy Story is 1, The Matrix 2571). ml-100k numbers its films separately, so always join on
`(release, movie_id)`.

```sql
SELECT release, count() AS ratings, uniqExact(user_id) AS users, round(avg(rating), 3) AS mean
FROM datasets.movielens_ratings GROUP BY release ORDER BY ratings
```

## Things to know

**Half stars arrived on 2003-02-18.** ml-100k and ml-1m are whole stars, 1 to 5; every later release
has half stars from 0.5. Within a year 44% of ratings were halves and the share of fives fell from a
fifth to under a tenth — people who would have given a 5 gave a 4.5 (`queries/02`).

**ml-100k's evaluation splits are in the table.** The archive ships seven train/test splits as
separate files — u1 to u5 for five-fold cross-validation, ua and ub with ten held-out ratings per user
— and results are quoted on them by name. `splits` lists every file a rating appears in, so the split
papers use is `has(splits, 'u1.base')`. `queries/07` trains the standard bias baseline on u1.base and
scores it on u1.test entirely in SQL: RMSE 0.9628, against 1.1537 for the global mean.

**The anonymisation does not survive across releases.** Joining ml-1m to ml-32m on (film, stars,
second) links 5,759 of ml-1m's 6,040 users to a single ml-32m user each, by at least 90% of their
ratings, and 3,919 by all of them (`queries/05`). ml-1m's demographics therefore attach to years of
those people's later ratings.

**Titles.** `title` is the release's string, `name` and `year` are split from its final
parenthesised year. Titles follow IMDb's old library style ('Matrix, The (1999)'); 1,680 of the
289,811 have no year, mostly in the later releases, and get `year` NULL. ml-100k and ml-1m spell the
genre "Children's", later releases "Children"; IMAX is a genre from ml-10m on; '(no genres listed)'
is an empty array.

**Demographics.** ml-100k gives age in years; ml-1m gives a bracket coded by its lower bound
(1 = under 18, 18 = 18–24, … 56 = 56+), spelled out in `age_range`. ml-1m's occupation codes are
decoded with its README's table and kept in `occupation_code`.

**The tag genome** (ml-20m, ml-25m, ml-latest) is dense: 1,128 scores for every film it covers,
10,381 films in ml-20m, 13,816 in ml-25m, 16,376 in ml-latest. Ordered by tag id it is a
1,128-dimensional vector per film, and `queries/06` uses it for nearest neighbours by cosine distance.

## How it is loaded

`populate` downloads the eight archives plus ml-20m-youtube, checks each against the MD5 GroupLens
publishes beside it, and rebuilds every table through a staging table, refusing the swap unless each
release's rows equal its source file's records. The monitor then checks the counts against the
numbers each release's README states.

- **The server's certificate chain is incomplete.** files.grouplens.org ends its chain at a
  cross-signed "emSign Root TLS CA - G1"; the root, emSign Root CA - G1, is in Mozilla's bundle but
  not in Ubuntu's, so plain curl fails with *unable to get local issuer certificate*. The loader
  fetches Mozilla's bundle from curl.se — over a connection the system store verifies — and passes it
  as `--cacert`. Nothing is fetched unverified.
- **Four formats.** ml-100k is tab- and pipe-separated, with genres as nineteen 0/1 columns (its
  README calls `u.item` tab-separated; it is pipe-separated). ml-1m and ml-10m use `::`, which no
  ClickHouse format reads, so `convert.py` turns those into TSV. ml-20m and later are CSV with CRLF
  line endings, read directly.
- **Latin-1.** ml-100k's `u.item` and ml-1m's `movies.dat` are Latin-1 (12 and 62 non-ASCII bytes);
  everything else is UTF-8. Both are decoded.
- **A `::` in the data.** ml-10m has a user who tagged a film `:-)` — the line is
  `30210::3977:::-)::1141863662` — so a `::` line is split on its first and last separators, not on
  every one.
- **Double-encoded tags.** A few hundred tags in every release from ml-10m on were UTF-8 encoded
  twice before GroupLens got them ('GarcÃ­a MÃ¡rquez'): 78 in ml-10m, 581 in ml-20m, 610 in
  ml-latest. They are kept as published.
- **One malformed trailer id**: `XEH06oFfJSY/` with a trailing slash, stripped.

**Not included.** `ml-20mx16x32` — Google's synthetic fractal expansion of ml-20m, 1.2 billion
binarised interactions — ships only as Python pickles, and unpickling downloaded data executes
whatever it contains. `ml_belief_2024`, `tag-genome-2021` and the HetRec 2011 sets are separate
GroupLens datasets with their own READMEs, not MovieLens releases.

## License and citation

The MovieLens usage licence, as each release's README states it:

> Neither the University of Minnesota nor any of the researchers involved can guarantee the
> correctness of the data, its suitability for any particular purpose, or the validity of results
> based on the use of the data set. The data set may be used for any research purposes under the
> following conditions:
>
> - The user may not state or imply any endorsement from the University of Minnesota or the
>   GroupLens Research Group.
> - The user must acknowledge the use of the data set in publications resulting from the use of
>   the data set (see below for citation information).
> - The user may redistribute the data set, including transformations, so long as it is
>   distributed under these same license conditions.
> - The user may not use this information for any commercial or revenue-bearing purposes without
>   first obtaining permission from a faculty member of the GroupLens Research Project at the
>   University of Minnesota.

These tables are such a redistribution, under the same conditions. Cite:

> F. Maxwell Harper and Joseph A. Konstan. 2015. The MovieLens Datasets: History and Context. ACM
> Transactions on Interactive Intelligent Systems (TiiS) 5, 4: 19:1–19:19.
> https://doi.org/10.1145/2827872

The tag genome: Jesse Vig, Shilad Sen and John Riedl. 2012. The Tag Genome: Encoding Community
Knowledge to Support Novel Interaction. ACM TiiS 2, 3: 13:1–13:44.

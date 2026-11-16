# ClickHouse public datasets

Public example datasets, shared and continuously updated in ClickHouse.

Every dataset is one or a few MergeTree tables stored on Cloudflare R2 as a
[`plain_rewritable`](https://clickhouse.com/docs/operations/storing-data) disk. Anyone can attach a
single table, or the whole collection as a database, to their own ClickHouse server and query it in
place: there is nothing to download or import, and the tables follow the source data as it is updated.

This repository holds, for each dataset, its description, the table definitions to attach, example
queries, and the scripts that populate, update and monitor it. The scripts run on a fresh Ubuntu machine
(they install what they need), either anywhere ("inline") or on a shared EC2 machine that is created on
demand; some scripts may launch fleets of additional instances.

## Attaching the data

You need ClickHouse 26.11 or newer and nothing else — no credentials, no account, and no
configuration file. The bucket is served at **https://data.clickhouse.com/public-datasets** as an
anonymous S3 endpoint, and every statement below carries its storage inline.

26.11 is worth having rather than merely tolerated: it reads each dataset's layout from a compact
snapshot the writer maintains, instead of listing the metadata directory and reading a marker per
directory. Attaching `cve` and counting it takes **0.46 s**, against **5.7 s** on a build from
three days earlier that predates the feature — the same data, the same bucket. The gain is
largest on datasets with many parts and smallest on those that are a few big ones
(`elevation` 2.9 s → 1.3 s, `wspr_spots` 2.5 s → 1.1 s).

**The whole collection as a database** ([`infra/reader/attach-database.sql`](infra/reader/attach-database.sql),
which `./attach.sh database` prints):

```sql
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = disk(type = 's3_plain_rewritable',
                     endpoint = 'https://data.clickhouse.com/public-datasets/db/',
                     no_sign_request = true, readonly = true),
         lazy_load_tables = true;

SELECT count() FROM datasets.menus_menu_item_denorm;
```

That disk holds only the database's metadata — the table definitions, a few dozen small objects. Each
table inside it carries its own disk, pointing at that dataset's own prefix, so `lazy_load_tables` means
attaching the database opens nothing else: a dataset's storage is read when one of its tables is first
queried, and never for the datasets you do not touch. Attaching and listing the collection takes about
half a second no matter how large it grows.

**A single table**, without attaching anything else. `./attach.sh table <dataset> [<table>]` prints it:

```sql
ATTACH TABLE default.menus_menu UUID 'a4865f3b-c6b9-53e6-adbe-a0c4871cff1d' (...) ENGINE = MergeTree ORDER BY id
SETTINGS disk = disk(type = 's3_plain_rewritable',
                     endpoint = 'https://data.clickhouse.com/public-datasets/data/menus/',
                     no_sign_request = true, readonly = true),
         refresh_parts_interval = 60;
```

The raw source files that some datasets mirror are under the same bucket and can be downloaded directly,
for example `https://data.clickhouse.com/public-datasets/raw/menus/2021_08_01_07_01_17_data.tgz`.

**Why the disks turn off adaptive timeouts.** With `s3_use_adaptive_timeouts` on — the default — the
first two attempts of every request get a 200 ms budget for the first byte. That number is a
compile-time constant (`ConnectionTimeouts::getAdaptiveTimeouts`), and the configured timeout can only
lower it, never raise it. The bucket is in ENAM and these objects are not cached at the Cloudflare edge,
so every read reaches North America: measured from the bucket's own region, the first byte takes 83 ms
at the median, 170 ms at the 90th percentile and 345 ms at the 99th, and 6% of requests already miss the
budget. A reader in Europe or Asia adds a transcontinental round trip to all of that and would miss it
most of the time, spending 2 x 200 ms of dead time and three requests to R2 on every read. The disk
definitions therefore carry `use_adaptive_timeouts = false` with `request_timeout_ms = 10000`, which
keeps a genuinely stuck request bounded — the job the adaptive timeout was doing.

**Why the parts used to be Compact, and are not any more.** Every table used to set
`min_bytes_for_wide_part = '1Gi'` — a gibibyte; ClickHouse reads a bare `G` as a decimal gigabyte and
only `Gi` as the binary one. A Wide part keeps one object per column stream, a Compact part one for
the whole part, and at the time everything about this storage was priced in objects rather than
bytes: a swap copied every file and a drop deleted them one at a time. Reloading `menus` with it took
its prefix from 369 objects to 99 for the same 1.3 M rows.

Both of those are gone — ClickHouse#123303 stopped the copy, and `lib/bulk-delete.py` plus the
per-path locks of #118490 handle the drop. The third reason never held: the path map costs about two
requests per *directory*, a directory is a part, and a Wide part is still one directory, so Wide was
never slower to attach. What stayed was the bill, and it is charged to the reader. A query naming one
column of a Compact part downloads the whole part, and any table that settled under a gibibyte was a
single Compact part — a column scan of `nypd_complaints` moved all 273 MiB of it. That is the
opposite of what a columnar store is for, so the threshold is back to the ClickHouse default of
10 MiB and new parts are Wide.

The parts already written stay as they are; converting them would mean rewriting the collection to
buy back bytes nobody is currently paying for. That makes one setting permanent rather than
transitional. A vertical merge makes a pass per column, and on a Compact part every column lives in
the same object, so each pass re-reads the whole part — cheap at a 10 MiB part, ruinous at a
gibibyte. Reading one column out of a 192 MiB Compact part of `openintel_fdns` (104 columns) pulled
373 MiB from R2 to deliver 2.68 MiB. With the merge pool full of these the writer took 1,441 MB/s off
R2 to feed merges consuming 79 MB/s — the machine's whole 12.4 Gbit/s link, 93% of it wasted, while
the CPU sat 84% idle and each merge advanced 0.007 MB/s. The writer therefore sets
`allow_vertical_merges_from_compact_to_wide_parts: 0`, which sends those merges down the horizontal
path: one read of each input part, one buffer per part rather than one per column per part. A single
horizontal merge outperformed all 56 vertical ones put together, 4.59 MB/s against 0.42. Because the
old gibibyte-sized Compact parts are kept, this has to stay set for as long as they exist.

**Why one disk per dataset.** A `plain_rewritable` disk builds its whole path map when it is created,
with about two S3 requests per directory — one `ListObjects`, then one `GetObject` for the `prefix.path`
whose body holds the logical name. A directory is every table and every part under the disk's prefix.
With the collection on one disk that was 1,514 requests and 2.3 seconds before you could type anything,
and it grew with every dataset added. Per dataset, attaching the database and querying one table is
about 30 requests and 1.4 seconds, and it stays that way.

If a long-running server attaches the same datasets over and over, `./attach.sh reader-config <dataset>...`
prints a `config.d` file declaring them as *named* disks instead. That is worth doing for a dataset with
many tables: an inline disk is built per table, so twenty-four tables of one dataset read that dataset's
path map twenty-four times, while a named disk reads it once.

Attached tables are read-only and follow the writer: `refresh_parts_interval` makes the server pick up
new parts without re-attaching. A refresh is a listing against the bucket, made by every reader that has
the table attached, so the interval follows how often the data actually changes — a minute for the
continuous streams, five for the hourly datasets, an hour for the daily ones, six for the weekly ones, a
day for the monthly ones, and nothing at all for the static ones, which is the ClickHouse default.
`lib/refresh-intervals.sh` derives all of that from the `# schedule:` headers and rewrites the table
definitions; `--check` reports drift without writing.

A reader is therefore always working from a part list the writer has already moved past, and a reader
part-way through a long query is reading parts the writer may have just merged away. The writer sets
`old_parts_lifetime` to 24 hours for that reason (`infra/writer/config.d/writer.yaml`), which covers the
longest refresh interval; the default of eight minutes covers none of them, and a part vanishing under a
reader is a query that fails rather than a query that is merely stale.

Tables *added* to the collection after your server started are found by dropping the disk's metadata
cache and re-attaching the database, which is cheap because that disk holds nothing but metadata. Two
things to know: the cache survives `DETACH DATABASE`, so a `DETACH` and `ATTACH` on its own will not
pick them up; and `SYSTEM DROP DISK METADATA CACHE` needs the disk named, which for an inline disk is
generated, so look it up first.

```sql
DETACH DATABASE datasets;
SELECT name FROM system.disks WHERE type = 'ObjectStorage';  -- __tmp_internal_6740253206599577...
SYSTEM DROP DISK METADATA CACHE '__tmp_internal_6740253206599577...';
ATTACH DATABASE datasets UUID '...' ENGINE = Atomic SETTINGS disk = disk(...), lazy_load_tables = true;
```

Restarting the server does the same thing with less ceremony.

The same data can be attached by any number of readers at the same time; only the writer machine of
this project writes to the bucket.


## Datasets

<!-- generated by lib/list-datasets.sh -->
| Dataset | Description | Tables | Updates |
|---|---|---|---|
| [acs_pums](acs_pums/) | ACS PUMS — the microdata almost every American statistic comes from | `acs_pums_files`, `acs_pums_household`, `acs_pums_labels`, `acs_pums_person`, `acs_pums_variables` | cron `25 9 * * 4` |
| [adsb](adsb/) | ADS-B aircraft positions (adsb.exposed) | `planes`, `planes_sample10`, `planes_sample100` | cron `0 */6 * * *` |
| [ais](ais/) | Ship positions (AIS, MarineCadastre) | `ais_positions` | cron `0 13 * * *` |
| [amazon_reviews](amazon_reviews/) | Amazon customer reviews | `amazon_reviews` | static |
| [amplab](amplab/) | AMPLab Big Data Benchmark | `amplab_rankings_1node`, `amplab_rankings_5nodes`, `amplab_rankings_tiny`, `amplab_uservisits_1node`, `amplab_uservisits_5nodes`, `amplab_uservisits_tiny` | static |
| [arxiv](arxiv/) | arXiv | `arxiv_papers`, `arxiv_tarballs`, `arxiv_text` | cron `15 3 * * *` |
| [asos](asos/) | asos — every hour at every American airfield since 1940 | `asos_observations`, `asos_stations` | static |
| [baci](baci/) | BACI — reconciled bilateral trade, every country pair and every product | `baci`, `baci_countries`, `baci_products`, `baci_years` | cron `20 6 1 * *` |
| [backblaze](backblaze/) | Backblaze Drive Stats | `backblaze_drive_stats`, `backblaze_files` | cron `0 7 5 2,5,8,11 *` |
| [bgp](bgp/) | BGP | `bgp_collectors`, `bgp_files`, `bgp_ribs`, `bgp_updates` | cron `15 2 * * *` |
| [birds](birds/) | Birds | `birds`, `birds_sample10`, `birds_vernacular_names` | cron `0 5 15 * *` |
| [bluesky](bluesky/) | Bluesky firehose | `bluesky` | continuous |
| [bluesky_car](bluesky_car/) | Bluesky repositories (CAR) | `bluesky_car_records`, `bluesky_car_repos` | static |
| [caida](caida/) | CAIDA | `caida_as_organizations`, `caida_as_relationships`, `caida_facilities`, `caida_facility_organizations`, `caida_files`, `caida_ixp_facilities`, `caida_ixp_members`, `caida_ixps`, `caida_locations`, `caida_organizations`, `caida_prefix2as` | cron `20 9 * * *` |
| [celestrak](celestrak/) | CelesTrak orbital elements | `celestrak_gp`, `celestrak_satcat` | cron `10 */6 * * *` |
| [cell_towers](cell_towers/) | Cell towers (OpenCelliD) | `cell_towers` | static |
| [census2012](census2012/) | Internet Census 2012 | `census2012_files`, `census2012_hostprobes`, `census2012_icmp_ping`, `census2012_ip_id_sequence`, `census2012_rdns`, `census2012_serviceprobes`, `census2012_syncscan`, `census2012_tcpip_fingerprints`, `census2012_traceroute` | static |
| [cisco_umbrella](cisco_umbrella/) | Cisco Umbrella Popularity List | `cisco_umbrella` | cron `0 * * * *` |
| [clickhouse_git](clickhouse_git/) | ClickHouse git history | `clickhouse_commits`, `clickhouse_file_changes`, `clickhouse_files`, `clickhouse_line_changes` | cron `0 1 * * *` |
| [coffeeshop](coffeeshop/) | Coffee shop benchmark | `coffeeshop_dim_locations`, `coffeeshop_dim_products`, `coffeeshop_fact_sales_1b`, `coffeeshop_fact_sales_500m`, `coffeeshop_fact_sales_5b` | static |
| [companies](companies/) | Companies | `companies` | static |
| [courtlistener](courtlistener/) | American case law | `courtlistener_citation_map`, `courtlistener_citations`, `courtlistener_clusters`, `courtlistener_courts`, `courtlistener_dockets`, `courtlistener_opinions` | cron `0 5 12 1,4,7,10 *` |
| [covid19](covid19/) | COVID-19 Open Data | `covid19` | static |
| [cricsheet](cricsheet/) | Cricsheet | `cricsheet_deliveries`, `cricsheet_matches` | cron `0 5 * * *` |
| [criteo](criteo/) | Criteo 1 TB click logs | `criteo` | static |
| [crossref](crossref/) | Crossref | `crossref_references`, `crossref_works` | cron `0 5 * * *` |
| [crux](crux/) | CrUX — the Chrome User Experience Report | `crux_months`, `crux_origins` | cron `30 4 15 * *` |
| [cve](cve/) | cve — every CVE ever issued, and whether anyone is actually using it | `cve`, `cve_affected`, `cve_epss`, `cve_kev`, `cve_metrics`, `cve_references` | cron `25 * * * *` |
| [dbpedia](dbpedia/) | DBpedia with OpenAI embeddings | `dbpedia` | static |
| [discogs](discogs/) | Discogs | `discogs_artists`, `discogs_labels`, `discogs_masters`, `discogs_releases`, `discogs_tracks` | cron `0 7 3 * *` |
| [edgar_logs](edgar_logs/) | SEC EDGAR access logs | `edgar_logs`, `edgar_logs_days` | static |
| [eia930](eia930/) | EIA-930 — how the US grid actually ran, hour by hour | `eia930`, `eia930_series` | cron `20 11 * * *` |
| [elevation](elevation/) | elevation — the height of every point on Earth | `elevation_files`, `elevation_tiles` | static |
| [energy_charts](energy_charts/) | Energy-Charts — European electricity, and the continent's heartbeat | `energy_charts`, `energy_charts_cross_border`, `energy_charts_frequency`, `energy_charts_installed`, `energy_charts_loaded`, `energy_charts_price`, `energy_charts_series` | cron `35 5 * * *` |
| [enron](enron/) | Enron — half a million real corporate emails | `enron_emails`, `enron_files` | static |
| [environmental_sensors](environmental_sensors/) | Sensor.Community environmental sensors | `sensors` | cron `0 14 * * *` |
| [epc](epc/) | epc — every Energy Performance Certificate in England and Wales, mapped | `epc` | static |
| [epstein_files](epstein_files/) | Epstein files — the DOJ production, OCR'd | `epstein_files`, `epstein_files_sources` | static |
| [eubucco](eubucco/) | eubucco — 200 million European buildings, with height, age and use | `eubucco` | static |
| [eurosat](eurosat/) | eurosat — 27,000 labelled satellite patches, imagery included | `eurosat` | static |
| [f1db](f1db/) | Formula One | `f1db_circuits`, `f1db_constructor_standings`, `f1db_constructors`, `f1db_driver_standings`, `f1db_drivers`, `f1db_pit_stops`, `f1db_qualifying_results`, `f1db_race_results`, `f1db_races` | cron `0 4 * * 2` |
| [fcc_amateur](fcc_amateur/) | FCC amateur radio licences — every US callsign, with the addresses truncated | `fcc_amateur_files`, `fcc_amateur_history`, `fcc_amateur_licenses` | cron `15 14 * * 1` |
| [foursquare_places](foursquare_places/) | Foursquare Open Source Places | `foursquare_categories`, `foursquare_places` | cron `0 10 * * 5` |
| [gaia](gaia/) | Gaia DR3 | `gaia_files`, `gaia_source` | static |
| [gbif](gbif/) | GBIF species occurrences | `gbif_occurrences`, `gbif_occurrences_sample10` | cron `0 6 3 * *` |
| [gdelt](gdelt/) | GDELT | `gdelt_events`, `gdelt_files`, `gdelt_gkg`, `gdelt_gkg_v1`, `gdelt_mentions` | cron `25 * * * *` |
| [geonames](geonames/) | GeoNames — 13.5 million named places on Earth | `geonames`, `geonames_admin_divisions`, `geonames_alternate_names`, `geonames_countries`, `geonames_feature_codes`, `geonames_hierarchy` | cron `50 4 * * 3` |
| [github_api](github_api/) | GitHub repository and user metadata (REST API snapshots) | `github_repos`, `github_users` | cron `0 2 * * *` |
| [github_events](github_events/) | GitHub events — an archive for the past, a collector for the present | `github_events`, `github_events_firehose`, `github_events_hours` | continuous |
| [github_repositories](github_repositories/) | GitHub repository archives | `github_repositories`, `github_repository_files` | cron `0 3 1 * *` |
| [glam](glam/) | GLAM — aggregated Firefox telemetry | `glam_metrics`, `glam_requests` | cron `40 7 * * *` |
| [goes_glm](goes_glm/) | GOES GLM lightning | `glm_lightning` | cron `10 * * * *` |
| [gtfs](gtfs/) | GTFS-Realtime vehicle positions | `gtfs_vehicle_positions` | continuous |
| [gutenberg](gutenberg/) | Project Gutenberg | `gutenberg_books` | cron `0 4 * * 2` |
| [hackernews](hackernews/) | `hackernews`: `text`, `title` |
| [hackernews](hackernews/) | Hacker News | `hackernews`, `hackernews_changes`, `hackernews_parent_links`, `hackernews_parents`, `hackernews_top`, `hackernews_users` | continuous |
| [hls_crops](hls_crops/) | hls_crops — satellite imagery with the right answer attached | `hls_crops`, `hls_crops_classes` | static |
| [hls_gapfill](hls_gapfill/) | hls_gapfill — satellite imagery with holes in it, and the answer underneath | `hls_gapfill_chips`, `hls_gapfill_cloud_masks` | static |
| [iex](iex/) | IEX — every trade on a US stock exchange, for a decade, nanosecond-stamped | `iex_days`, `iex_events`, `iex_trades` | cron `40 10 * * *` |
| [inaturalist](inaturalist/) | iNaturalist observations | `inaturalist_observations`, `inaturalist_taxa` | cron `0 7 * * 1` |
| [ip2asn](ip2asn/) | IP to AS | `ip2asn_dbip`, `ip2asn_files`, `ip2asn_prefixes`, `ip2asn_ranges` | cron `30 6 * * *` |
| [job](job/) | Join Order Benchmark (JOB) | `job_aka_name`, `job_aka_title`, `job_cast_info`, `job_char_name`, `job_comp_cast_type`, `job_company_name`, `job_company_type`, `job_complete_cast`, `job_info_type`, `job_keyword`, `job_kind_type`, `job_link_type`, `job_movie_companies`, `job_movie_info`, `job_movie_info_idx`, `job_movie_keyword`, `job_movie_link`, `job_name`, `job_person_info`, `job_role_type`, `job_title` | static |
| [jpl_horizons](jpl_horizons/) | JPL Horizons spacecraft trajectories | `jpl_horizons_spacecraft`, `jpl_horizons_vectors` | cron `30 5 * * *` |
| [jpl_sbdb](jpl_sbdb/) | JPL Small-Body Database | `jpl_sbdb_bodies` | cron `40 3 * * 1` |
| [jsonbench](jsonbench/) | JSONBench | `jsonbench` | static |
| [kontur_population](kontur_population/) | Kontur population | `kontur_population` | static |
| [laion_400m](laion_400m/) | LAION-400M | `laion_400m` | static |
| [laion_5b_100m](laion_5b_100m/) | LAION-5B (100 M subset) | `laion_5b_100m` | static |
| [lichess](lichess/) | Lichess | `lichess_games` | cron `0 7 8 * *` |
| [lodes](lodes/) | LODES — every commute in America, 2002 to 2023 | `lodes_files`, `lodes_od`, `lodes_rac`, `lodes_wac`, `lodes_xwalk` | cron `10 8 * * 2` |
| [london_smart_meters](london_smart_meters/) | Low Carbon London — 167 million half hours of what London households actually did | `london_smart_meters`, `london_smart_meters_files`, `london_smart_meters_tariff` | cron `15 6 * * 1` |
| [mawi](mawi/) | MAWI | `mawi_files`, `mawi_packet_sizes`, `mawi_protocols`, `mawi_traces` | cron `50 12 * * *` |
| [mediawiki_history](mediawiki_history/) | MediaWiki history | `mediawiki_history`, `mediawiki_history_files` | cron `0 3 10 * *` |
| [menus](menus/) | New York Public Library "What's on the Menu?" | `menus_dish`, `menus_menu`, `menus_menu_item`, `menus_menu_item_denorm`, `menus_menu_page` | static |
| [metrica](metrica/) | Anonymized web analytics (Yandex.Metrica) | `metrica_hits`, `metrica_hits_100m`, `metrica_visits` | static |
| [mgbench](mgbench/) | MgBench (Brown University Benchmark) | `mgbench_logs1`, `mgbench_logs2`, `mgbench_logs3` | static |
| [microsoft_buildings](microsoft_buildings/) | Microsoft building footprints — ~1.4 billion buildings, as polygons | `microsoft_buildings`, `microsoft_buildings_files` | cron `40 3 * * 6` |
| [minicrawl](minicrawl/) | Mini-crawl of the top million websites | `minicrawl`, `minicrawl_processed` | cron `30 0 * * *` |
| [mlab](mlab/) | M-Lab | `mlab_daily_stats`, `mlab_files` | cron `0 13 * * 1` |
| [mongodb_samples](mongodb_samples/) | MongoDB sample databases | `mongodb_samples` | static |
| [movebank](movebank/) | Movebank animal tracking | `movebank_events`, `movebank_studies` | cron `0 4 20 * *` |
| [musicbrainz](musicbrainz/) | MusicBrainz | `musicbrainz_area`, `musicbrainz_area_type`, `musicbrainz_artist`, `musicbrainz_artist_alias`, `musicbrainz_artist_credit`, `musicbrainz_artist_credit_name`, `musicbrainz_artist_tag`, `musicbrainz_artist_type`, `musicbrainz_gender`, `musicbrainz_l_artist_artist`, `musicbrainz_l_artist_release_group`, `musicbrainz_l_recording_work`, `musicbrainz_label`, `musicbrainz_label_tag`, `musicbrainz_label_type`, `musicbrainz_language`, `musicbrainz_link`, `musicbrainz_link_type`, `musicbrainz_medium`, `musicbrainz_medium_format`, `musicbrainz_recording`, `musicbrainz_recording_tag`, `musicbrainz_release`, `musicbrainz_release_country`, `musicbrainz_release_group`, `musicbrainz_release_group_primary_type`, `musicbrainz_release_group_secondary_type`, `musicbrainz_release_group_secondary_type_join`, `musicbrainz_release_group_tag`, `musicbrainz_release_label`, `musicbrainz_release_packaging`, `musicbrainz_release_status`, `musicbrainz_release_unknown_country`, `musicbrainz_script`, `musicbrainz_tag`, `musicbrainz_track`, `musicbrainz_work`, `musicbrainz_work_type` | cron `0 6 * * 4` |
| [mylnikov](mylnikov/) | Mylnikov Geo-Location | `mylnikov_cells`, `mylnikov_wifi` | static |
| [nasa_firms](nasa_firms/) | NASA FIRMS active fires | `firms` | cron `0 11 * * 0` |
| [ncbi_genomes](ncbi_genomes/) | NCBI genomes | `ncbi_ani`, `ncbi_assemblies`, `ncbi_checkm`, `ncbi_fcs`, `ncbi_species_genome_size`, `ncbi_taxonomy` | cron `40 5 * * *` |
| [ndbc_buoys](ndbc_buoys/) | NOAA buoys | `ndbc_observations`, `ndbc_stations` | cron `0 8 * * 2` |
| [neso](neso/) | NESO — Great Britain's grid, half hour by half hour since 2001 | `neso_demand`, `neso_generation_mix`, `neso_loaded` | cron `50 7 * * *` |
| [nflverse](nflverse/) | nflverse | `nflverse_plays` | cron `0 9 * * 3` |
| [noaa](noaa/) | NOAA Global Historical Climatology Network Daily (GHCN-D) | `noaa`, `noaa_stations` | cron `0 5 * * *` |
| [noaa_ghcnh](noaa_ghcnh/) | NOAA GHCNh: global hourly weather observations | `ghcnh` | cron `0 4 * * *` |
| [noaa_isd](noaa_isd/) | NOAA ISD: Integrated Surface Database archive (1901-2025) | `isd`, `isd_stations` | static |
| [nyc_taxi](nyc_taxi/) | New York City taxi and for-hire vehicle trips | `nyc_taxi_fhvhv`, `nyc_taxi_green`, `nyc_taxi_trips`, `nyc_taxi_yellow`, `nyc_taxi_zones` | cron `0 8 * * *` |
| [nypd_complaints](nypd_complaints/) | NYPD complaint data | `nypd_complaints` | cron `0 6 * * 1` |
| [oeis](oeis/) | OEIS — the Online Encyclopedia of Integer Sequences | `oeis`, `oeis_bfiles`, `oeis_bfiles_loaded`, `oeis_keywords`, `oeis_sequences` | cron `30 6 * * *` |
| [omdb](omdb/) | OMDB | `omdb_album_relation`, `omdb_albums`, `omdb_artist_album`, `omdb_artist_track`, `omdb_artists`, `omdb_features_track`, `omdb_playbacks`, `omdb_tracks` | static |
| [one_billion_row_challenge](one_billion_row_challenge/) | The One Billion Row Challenge | `one_billion_row_challenge`, `one_billion_row_challenge_stations` | static |
| [one_trillion_row_challenge](one_trillion_row_challenge/) | The One Trillion Row Challenge | `one_trillion_row_challenge`, `one_trillion_row_challenge_stations` | static |
| [ontime](ontime/) | OnTime: US airline on-time performance | `ontime` | cron `0 2 * * *` |
| [ookla](ookla/) | Ookla Speedtest open data | `ookla_files`, `ookla_performance` | cron `0 9 20 1,4,7,10 *` |
| [openalex](openalex/) | OpenAlex — the scholarly record as a graph | `openalex_abstracts`, `openalex_authors`, `openalex_authorships`, `openalex_files`, `openalex_funders`, `openalex_institutions`, `openalex_publishers`, `openalex_references`, `openalex_sources`, `openalex_topics`, `openalex_works` | cron `30 5 * * 2` |
| [opsd](opsd/) | Open Power System Data — European electricity, hourly | `opsd`, `opsd_columns` | cron `40 4 * * 3` |
| [osm](osm/) | OpenStreetMap nodes | `osm_nodes`, `osm_nodes_history`, `osm_nodes_sample10`, `osm_nodes_sample100` | cron `0 12 * * 3` |
| [overture](overture/) | Overture Maps buildings | `overture_buildings`, `overture_buildings_sample10` | cron `0 9 * * 4` |
| [peeringdb](peeringdb/) | PeeringDB | `peeringdb_campuses`, `peeringdb_carrier_facilities`, `peeringdb_carriers`, `peeringdb_facilities`, `peeringdb_files`, `peeringdb_ix_facilities`, `peeringdb_ix_prefixes`, `peeringdb_ixlans`, `peeringdb_ixps`, `peeringdb_net_facilities`, `peeringdb_net_ixlans`, `peeringdb_networks`, `peeringdb_organizations` | cron `35 10 * * *` |
| [photos](photos/) | Photos | `photos` | static |
| [pwned_passwords](pwned_passwords/) | Pwned passwords | `pwned_passwords` | cron `0 2 5 * *` |
| [rbn](rbn/) | Reverse Beacon Network — who was on the air, heard by whom, since 2009 | `rbn_files`, `rbn_spots` | cron `50 6 * * *` |
| [rdns](rdns/) | Reverse DNS of the IPv4 address space | `rdns` | cron `0 0 1 */6 *` |
| [redset](redset/) | Redset — Amazon Redshift query metadata | `redset_queries` | static |
| [retrosheet](retrosheet/) | Baseball | `retrosheet_ejections`, `retrosheet_games`, `retrosheet_parks`, `retrosheet_people`, `retrosheet_plays`, `retrosheet_teams` | cron `0 6 3 * *` |
| [ripe_atlas](ripe_atlas/) | RIPE Atlas | `atlas_anchor_measurements`, `atlas_anchors`, `atlas_connections`, `atlas_files`, `atlas_measurements`, `atlas_probes` | cron `10 11 * * *` |
| [rir_delegations](rir_delegations/) | RIR delegated statistics | `rir_delegation_files`, `rir_delegations` | cron `40 7 * * *` |
| [rpki](rpki/) | RPKI | `rpki_files`, `rpki_roas` | cron `50 8 * * *` |
| [rum_archive](rum_archive/) | RUM Archive | `rum_archive_days`, `rum_archive_page_loads`, `rum_archive_resources` | cron `20 6 * * *` |
| [sec_financials](sec_financials/) | SEC Financial Statement Data Sets — every number in every US public company's filings | `sec_financials`, `sec_financials_presentation`, `sec_financials_quarters`, `sec_financials_submissions`, `sec_financials_tags` | cron `10 7 * * 2` |
| [sfpd_incidents](sfpd_incidents/) | SFPD incidents | `sfpd_incidents` | cron `0 9 * * *` |
| [site](site/) | site — the website, served by ClickHouse itself | `site_datasets`, `site_queries`, `site_tables` | static |
| [snowset](snowset/) | Snowset — Snowflake query statistics | `snowset_queries`, `snowset_query_seconds` | static |
| [soccer](soccer/) | Soccer match events | `soccer_competitions`, `soccer_events`, `soccer_matches`, `soccer_players`, `soccer_tags`, `soccer_teams` | cron `0 6 1 * *` |
| [spot_prices](spot_prices/) | Spot instance prices | `spot_placement_scores`, `spot_prices`, `spot_prices_sources` | cron `*/5 * * * *` |
| [ssb](ssb/) | Star Schema Benchmark (SSB, scale factor 100) | `ssb_customer`, `ssb_date`, `ssb_lineorder`, `ssb_lineorder_flat`, `ssb_part`, `ssb_supplier` | static |
| [stackoverflow](stackoverflow/) | Stack Overflow | `stackoverflow_badges`, `stackoverflow_comments`, `stackoverflow_posthistory`, `stackoverflow_postlinks`, `stackoverflow_posts`, `stackoverflow_users`, `stackoverflow_votes` | cron `0 3 1 * *` |
| [stocks](stocks/) | Stock market data, collected by Andy Pavlo | `stocks_daily`, `stocks_intraday`, `stocks_intraday_symbols`, `stocks_listings`, `stocks_symbols` | static |
| [tennis](tennis/) | Tennis | `tennis_matches`, `tennis_players`, `tennis_rankings` | cron `20 6 * * *` |
| [textbench](textbench/) | TextBench — fifty billion log lines, full-text indexed | `textbench`, `textbench_files` | static |
| [textusenet](textusenet/) | textusenet — a news spool of the text hierarchies | `textusenet_articles`, `textusenet_groups` | static |
| [tpcds_sf1](tpcds_sf1/) | TPC-DS, scale factor 1 | `tpcds_sf1_call_center`, `tpcds_sf1_catalog_page`, `tpcds_sf1_catalog_returns`, `tpcds_sf1_catalog_sales`, `tpcds_sf1_customer`, `tpcds_sf1_customer_address`, `tpcds_sf1_customer_demographics`, `tpcds_sf1_date_dim`, `tpcds_sf1_household_demographics`, `tpcds_sf1_income_band`, `tpcds_sf1_inventory`, `tpcds_sf1_item`, `tpcds_sf1_promotion`, `tpcds_sf1_reason`, `tpcds_sf1_ship_mode`, `tpcds_sf1_store`, `tpcds_sf1_store_returns`, `tpcds_sf1_store_sales`, `tpcds_sf1_time_dim`, `tpcds_sf1_warehouse`, `tpcds_sf1_web_page`, `tpcds_sf1_web_returns`, `tpcds_sf1_web_sales`, `tpcds_sf1_web_site` | static |
| [tpcds_sf10](tpcds_sf10/) | TPC-DS, scale factor 10 | `tpcds_sf10_call_center`, `tpcds_sf10_catalog_page`, `tpcds_sf10_catalog_returns`, `tpcds_sf10_catalog_sales`, `tpcds_sf10_customer`, `tpcds_sf10_customer_address`, `tpcds_sf10_customer_demographics`, `tpcds_sf10_date_dim`, `tpcds_sf10_household_demographics`, `tpcds_sf10_income_band`, `tpcds_sf10_inventory`, `tpcds_sf10_item`, `tpcds_sf10_promotion`, `tpcds_sf10_reason`, `tpcds_sf10_ship_mode`, `tpcds_sf10_store`, `tpcds_sf10_store_returns`, `tpcds_sf10_store_sales`, `tpcds_sf10_time_dim`, `tpcds_sf10_warehouse`, `tpcds_sf10_web_page`, `tpcds_sf10_web_returns`, `tpcds_sf10_web_sales`, `tpcds_sf10_web_site` | static |
| [tpcds_sf100](tpcds_sf100/) | TPC-DS, scale factor 100 | `tpcds_sf100_call_center`, `tpcds_sf100_catalog_page`, `tpcds_sf100_catalog_returns`, `tpcds_sf100_catalog_sales`, `tpcds_sf100_customer`, `tpcds_sf100_customer_address`, `tpcds_sf100_customer_demographics`, `tpcds_sf100_date_dim`, `tpcds_sf100_household_demographics`, `tpcds_sf100_income_band`, `tpcds_sf100_inventory`, `tpcds_sf100_item`, `tpcds_sf100_promotion`, `tpcds_sf100_reason`, `tpcds_sf100_ship_mode`, `tpcds_sf100_store`, `tpcds_sf100_store_returns`, `tpcds_sf100_store_sales`, `tpcds_sf100_time_dim`, `tpcds_sf100_warehouse`, `tpcds_sf100_web_page`, `tpcds_sf100_web_returns`, `tpcds_sf100_web_sales`, `tpcds_sf100_web_site` | static |
| [tpch_sf1](tpch_sf1/) | TPC-H, scale factor 1 | `tpch_sf1_customer`, `tpch_sf1_lineitem`, `tpch_sf1_nation`, `tpch_sf1_orders`, `tpch_sf1_part`, `tpch_sf1_partsupp`, `tpch_sf1_region`, `tpch_sf1_supplier` | static |
| [tpch_sf10](tpch_sf10/) | TPC-H, scale factor 10 | `tpch_sf10_customer`, `tpch_sf10_lineitem`, `tpch_sf10_nation`, `tpch_sf10_orders`, `tpch_sf10_part`, `tpch_sf10_partsupp`, `tpch_sf10_region`, `tpch_sf10_supplier` | static |
| [tpch_sf100](tpch_sf100/) | TPC-H, scale factor 100 | `tpch_sf100_customer`, `tpch_sf100_lineitem`, `tpch_sf100_nation`, `tpch_sf100_orders`, `tpch_sf100_part`, `tpch_sf100_partsupp`, `tpch_sf100_region`, `tpch_sf100_supplier` | static |
| [tranco](tranco/) | Tranco top sites ranking | `tranco` | cron `30 * * * *` |
| [tw_weather](tw_weather/) | Taiwan historical weather | `tw_weather` | static |
| [uk_postcodes](uk_postcodes/) | UK postcodes — the ONS Postcode Directory | `uk_postcodes` | cron `15 5 8 * *` |
| [uk_price_paid](uk_price_paid/) | UK property prices (HM Land Registry Price Paid Data) | `uk_price_paid` | cron `0 4 * * 2` |
| [us_wind_turbines](us_wind_turbines/) | US wind turbines — every utility-scale turbine in the United States | `us_wind_turbines` | cron `30 5 12 * *` |
| [usa_structures](usa_structures/) | usa_structures — every building in America over 450 square feet | `usa_structures` | static |
| [usenet](usenet/) | Usenet — the first decade, 1982–1991 | `usenet_articles`, `usenet_tapes` | static |
| [usgs_earthquakes](usgs_earthquakes/) | USGS earthquakes | `usgs_earthquakes` | cron `40 * * * *` |
| [wikipedia_edits](wikipedia_edits/) | Wikipedia recent changes | `wikipedia_edits` | continuous |
| [wikistat](wikistat/) | Wikipedia pageviews (WikiStat) | `wikistat` | cron `15 * * * *` |
| [world_bank_wdi](world_bank_wdi/) | World Development Indicators — the World Bank's cross-country panel | `world_bank_wdi`, `world_bank_wdi_countries`, `world_bank_wdi_notes`, `world_bank_wdi_series` | cron `40 5 * * 1` |
| [wspr](wspr/) | WSPR — eighteen years of measured radio propagation | `wspr_files`, `wspr_spots` | cron `20 6 * * *` |
| [youtube_dislikes](youtube_dislikes/) | YouTube dislikes | `youtube` | static |

The `datasets.monitoring` table records the result of every dataset's quality monitor (`lib/monitor-all.sh --record`),
so freshness and health can be checked from any attached server.

## Full-text search

The columns that hold real text carry a ClickHouse **text index**, so finding the rows that
contain a word does not have to read the column. On `arxiv_text.source` - 149 GiB compressed,
759 GiB of LaTeX - a word search goes from reading every granule to reading none.

Searching is case-insensitive and the column is left exactly as it is. The index declares a
`preprocessor`, which is applied to each token as it is stored **and** to the search term at
query time, so the folding happens inside the index:

```sql
SELECT id, title FROM arxiv_text WHERE hasToken(source, 'ClickHouse');
```

finds `clickhouse`, `ClickHouse` and `CLICKHOUSE` alike, and reads no granules that cannot
contain the word.

**Which functions use the index**

Three functions read the index, and nothing else does. Measured with `EXPLAIN indexes = 1`
against ClickHouse 26.11.1, not taken from the documentation:

| Written as | Uses the index | Finds |
|---|---|---|
| `hasToken(col, 'word')` | yes | that whole word, in any case |
| `hasAllTokens(col, ['a', 'b'])` | yes | rows containing every word |
| `hasAnyTokens(col, ['a', 'b'])` | yes | rows containing any of them |
| `col LIKE '%Fragment%'` | no | reads the column whole |
| `col ILIKE '%fragment%'` | no | reads the column whole |
| `position(col, 'Fragment') > 0` | no | reads the column whole |
| `match(col, 'regex')`, `multiSearchAny(...)` | no | reads the column whole |

So a substring search is still a scan. An index of whole tokens cannot answer a question about
part of one — `%ouse%` could be inside any token at all, and there is no way to know which
without looking. Searching for a **phrase** is a question the index can help with, though not
answer: narrow to the rows holding every word and then recheck that they are adjacent.

```sql
SELECT count() FROM govinfo_bill_text
WHERE hasAllTokens(text, ['artificial', 'intelligence'])      -- the index does this
  AND position(lower(text), 'artificial intelligence') > 0;   -- this only runs on what is left
```

`hasToken` matches a whole word, so it finds `awful` and not `awfully`; that is usually what was
meant, but it is a different question from the substring search it replaces. The index can never
change an answer, only the work needed to reach one.

And it only saves work where it can skip granules — which means in a `WHERE`. A query that
counts several phrases at once, like `govinfo/queries/07`, has no `WHERE` narrowing it to any of
them and has to read every row whatever is written inside the `countIf`; putting `hasAllTokens`
there adds work rather than removing it. That query is deliberately left as a scan.

**What the tokenizer does.** It splits on anything that is not a letter or a digit, and it is
UTF-8 aware, so `Zürich` and `Привет` are single tokens and are folded by `lowerUTF8`. Chinese
and Japanese are the exception: with no spaces to split on, a run of characters becomes one
token, and word search in those scripts would need an `ngrams` tokenizer instead.

What the index costs depends on how varied the text is, not just on how much of it there is:
`cve.record` is repetitive JSON and its index is 2.1% of the column, while `arxiv_papers.abstract`
is dense prose and takes 15% and `textusenet_articles.body` — thirty years of typos, quoted
replies and signatures — takes 13.6%, which is 301 GiB on its own.

One text column has no index: `openintel_rir_whois.descr`. A text index addresses rows with 32
bits, so ClickHouse will not build one on a part of more than 4,294,967,295 rows, and that table
holds 5.77 billion of its 8.88 billion rows in a single part. Search it with `ILIKE`.

**Where they are**

| Dataset | Indexed columns |
|---|---|
| [amazon_reviews](amazon_reviews/) | `amazon_reviews`: `review_body`, `product_title`, `review_headline` |
| [arxiv](arxiv/) | `arxiv_papers`: `abstract`<br>`arxiv_text`: `source` |
| [chronicling_america](chronicling_america/) | `chronicling_america_pages`: `text` |
| [commons](commons/) | `commons_captions`: `caption`<br>`commons_pages`: `title`<br>`commons_usage`: `title` |
| [courtlistener](courtlistener/) | `courtlistener_clusters`: `headmatter`, `summary`<br>`courtlistener_dockets`: `case_name`<br>`courtlistener_opinions`: `text` |
| [crossref](crossref/) | `crossref_references`: `article_title`<br>`crossref_works`: `abstract`, `title` |
| [cve](cve/) | `cve`: `record` |
| [discogs](discogs/) | `discogs_releases`: `notes`<br>`discogs_tracks`: `title` |
| [fourchan_pol](fourchan_pol/) | `fourchan_pol_entities`: `text` |
| [fourplebs](fourplebs/) | `fourplebs_posts`: `comment` |
| [github_events](github_events/) | `github_events`: `body`, `title` |
| [govinfo](govinfo/) | `govinfo_fr_documents`: `text` |
| [gutenberg](gutenberg/) | `gutenberg_books`: `text` |
| [hackernews](hackernews/) | `hackernews`: `text` |
| [hansard](hansard/) | `hansard_speeches`: `text` |
| [nara](nara/) | `nara_descriptions`: `scope_and_content`, `title` |
| [omdb](omdb/) | `omdb_tracks`: `title` |
| [openalex](openalex/) | `openalex_abstracts`: `inverted_index`<br>`openalex_authors`: `display_name`<br>`openalex_works`: `title` |
| [openintel](openintel/) | `openintel_rir_whois`: `descr` |
| [pubchem](pubchem/) | `pubchem_compounds`: `title`<br>`pubchem_synonyms`: `synonym` |
| [pubmed](pubmed/) | `pubmed`: `abstract`, `title` |
| [ripe_atlas](ripe_atlas/) | `atlas_measurements`: `description` |
| [stackoverflow](stackoverflow/) | `stackoverflow_comments`: `Text`<br>`stackoverflow_posthistory`: `Text`<br>`stackoverflow_posts`: `Body` |
| [textusenet](textusenet/) | `textusenet_articles`: `body`, `subject` |
| [usenet](usenet/) | `usenet_articles`: `body` |
| [wikidata](wikidata/) | `wikidata_entities`: `label`, `description` |
| [wikipedia](wikipedia/) | `wikipedia`: `text`, `comment`, `title` |

## Layout of the bucket

```
BUCKET/
  db/                      one plain_rewritable disk holding the published `datasets` database: the table
                           definitions readers attach, and nothing else. Written by lib/publish.sh.
  data/<dataset>/          one plain_rewritable disk per dataset, holding that dataset's tables. Object keys
                           are opaque; ClickHouse keeps the path mapping under <prefix>/__meta/
  data/monitoring/         the datasets.monitoring health table
  raw/<dataset>/...        original source files where they are worth keeping (gharchive hours, pageview dumps,
                           TLC parquet, repository archives, ...), as plain files readable with s3()
```

## Layout of the repository

```
config.env.example         credentials and endpoints (copy to config.env; never committed)
attach.sh                  prints the attach statements a third-party reader needs (no configuration required)
lib/                       shared shell library and tooling
  common.sh                config, logging, locking, prerequisites, ClickHouse and R2 helpers, monitoring asserts
  run.sh                   runs <dataset> populate|update|monitor locally or on the shared machine
  cron.sh                  generates /etc/cron.d/datasets from the script headers
  ec2.sh                   the shared EC2 machine (create/resize/exec via SSM), IAM bootstrap, spot fleets
  monitor-all.sh           runs all monitors, records results into datasets.monitoring
  verify.sh                attaches a dataset anonymously in a throwaway clickhouse-local and runs its queries
  table-uuid.sh            deterministic UUID for a table name
  writer-disks.sh          generates the writer's config.d: one writable disk per dataset
  publish.sh               writes the reader-facing database metadata into the bucket
  refresh-intervals.sh     sets each table's refresh_parts_interval from its dataset's update cadence
docs/                      notes worth keeping: plain-rewritable-commit-lock.md on why writes to one disk
                           serialise, adaptive-timeouts-tunable.md on the 200 ms first-attempt budget
infra/writer/              installation of the single writer ClickHouse server (config.d/users.d YAML, database)
infra/reader/              attach-database.sql: the statement a third-party reader runs
infra/aws/                 IAM policy and cloud-init for the machine
<dataset>/
  README.md                what the data is, where it comes from, license, update cadence, table sizes
  <table>.sql              one ATTACH TABLE statement per table (with UUID, disk and refresh settings)
  queries/NN_name.sql      commented example queries
  populate/run.sh          initial load (idempotent / resumable)
  update/run.sh            keeps the data current (cron or daemon); absent for static datasets
  monitor/run.sh           quality checks: non-zero exit and a message when the data is stale or wrong
  lib.sh                   functions shared by populate and update (optional)
```

## Running the scripts

```bash
cp config.env.example config.env      # fill in R2, writer ClickHouse, AWS
lib/run.sh menus populate             # runs where you are (runner: inline)
lib/run.sh adsb populate              # runner: machine -> creates/uses the shared EC2 machine and runs there
lib/run.sh wikistat update            # one update step (cron does this on the machine)
lib/run.sh hackernews update          # a daemon; cron restarts it if it dies
lib/run.sh menus monitor              # quality checks; exit code != 0 means a problem
lib/monitor-all.sh                    # all of them
lib/verify.sh menus                   # what a third-party reader gets: attach anonymously, run every query
```

Each script starts with a header that `lib/run.sh` and `lib/cron.sh` read:

```
# runner: inline | machine    where it may run
# cpu: 16  # memory: 64G  # disk: 500G     minimum machine size (machine runner)
# mode: once | cron | daemon  # schedule: 0 * * * *
# aws-role: worker | fleet    needs AWS permissions (fleet = may launch more instances)
# timeout: 6h
```

Scripts keep state in `.state/<dataset>/` (locks, working files) but always derive their progress from the
tables themselves (e.g. `max(time)`, existing partitions), so they can be restarted anywhere.

### The writer and the machine

Exactly one ClickHouse server, the writer, holds the collection in read-write mode
(`infra/writer/install.sh` sets it up from `config.env`), with one writable disk per dataset generated by
`lib/writer-disks.sh`. Its own table metadata is local, not in the bucket: a table definition can name
only one disk, and the writer's is credentialed and writable while a reader's must be anonymous and
read-only, so the two renderings cannot be the same file. `lib/publish.sh` writes the reader's one — the
same tables with inline public disks — into the bucket prefix `db/`, from a throwaway `clickhouse-local`
that has that prefix writable. It rebuilds that metadata from scratch each time, so what readers attach
always matches this repository, and it never touches any table's data.

All populate/update scripts insert through the writer;
`plain_rewritable` disks support inserts, merges, moving parts between tables and renames but not mutations or
replication, so tables are updated by appending, or through a staging table: a chunk (a month of files, a day of
traces) is loaded into a staging table and moved into the target atomically (`append_from_staging` in
`lib/common.sh`), or the whole table is rebuilt in staging and swapped in (`replace_from_staging`). Tables that
must be reloaded in place (e.g. the current year of a weather dataset) are ReplacingMergeTree. No table has a
partition key. Schema changes require recreating the table (its UUID is fixed in this repository, so readers keep
working) — and because the UUID is fixed, `DROP TABLE` must be `DROP TABLE ... SYNC`: an Atomic database
holds a dropped table's UUID for `database_atomic_delay_before_drop_table_sec` (eight minutes by
default), and recreating it before then fails with "Mapping for table with UUID=... already exists".

Moving or replacing a partition is not a rename here: on `plain_rewritable` the object key encodes the
directory, so both `MOVE PARTITION` and `REPLACE PARTITION` copy every file of every part, one CopyObject
at a time. The cost is therefore (number of parts x files per part) and hardly depends on how much data
there is: 22 M rows of a 22-column table in 21 parts took 11 minutes to swap, the same data in a single
part takes well under one. Raw throughput is not the limit - the same bucket takes 300 MB in under two
seconds from this machine.

It is worse than slow, it is exclusive: the metadata layer of the disk takes one lock per server, and a
swap holds it for its whole duration, so while it runs every merge on every other table waits to commit
(visible as a merge stuck at `progress = 1` in `system.merges`). Keep the number of parts in a swap small.
`append_from_staging` and `replace_from_staging` therefore call `compact_staging` first, which merges the
staging table into a single part, and `replace_from_staging` moves rather than copies a partition the
target does not have yet. A loader that produces many small parts pays for it, and so does everything
else running at the time.

The same lock bounds deletion. Every file removal is one metadata transaction, so removals are neither
batched nor parallel: the writer sustains roughly five to ten object deletions per second, while the same
bucket deletes a hundred objects in 1.3 seconds through one `DeleteObjects` call. Merging away 50 parts of
a large table therefore leaves an hour of background cleanup behind it, during which everything else on
the writer is slow. **The currency of this disk is object operations, not bytes**: a load is fast when it
produces few, large parts, and slow when it produces many small ones, whatever its size.

The shared machine is an EC2 instance managed by `lib/ec2.sh`: created from the Ubuntu AMI with the IAM role,
security group and cloud-init in `infra/aws/`, resized when a script needs more, reached through AWS Systems
Manager (no SSH). It hosts the writer and the cron schedule. `lib/ec2.sh push-config` stores `config.env` in
SSM Parameter Store, from where the machine and fleet instances fetch it.

All ClickHouse server configuration in this repository is YAML, installed as drop-in files under
`/etc/clickhouse-server/config.d/` and `users.d/`.

Two settings there are not optional on R2. `strict_upload_part_size` on the disk (and the matching
`s3_strict_upload_part_size` in the profile, for the scripts that write objects with `s3()`) is required
because R2 rejects a multipart upload whose parts are not all exactly the same size, with
`400 InvalidPart` — without it every merge and every insert larger than 32 MiB fails. `async_insert: 0`
keeps inserts synchronous: the scripts batch their own writes, and the async queue only turns them into
small parts and adds a 120-second wait timeout.

## Credentials

Most datasets need none. Two — `crux` and `rum_archive` — read Google BigQuery, and
[docs/bigquery-credentials.md](docs/bigquery-credentials.md) has the gcloud commands that produce
the credentials and the variables to set in `config.env`:

| variable | what it is |
|---|---|
| `BQ_SA_KEY_FILE` | path to the service-account JSON |
| `BQ_BILLING_PROJECT` | the project extract jobs run in |
| `GCS_STAGING_BUCKET` | bucket the exports are staged through, deleted as they are read |
| `GCS_HMAC_ACCESS_KEY_ID`, `GCS_HMAC_SECRET` | HMAC for the S3-compatible GCS endpoint |

`lib/bigquery-credentials.sh` installs them; `--check` verifies each step and names the command
that fixes whatever failed. A service account, not an interactive login: `gcloud auth login`'s
token expired inside 24 hours here and stalled the CrUX backfill every day.

The one role that is easy to miss is `roles/bigquery.user`. Reading a public table's *data* needs
no role, but an extract is a **job**, and jobs are created in your project.

## Adding a dataset

1. Create `<dataset>/` with `README.md`, one `<table>.sql` per table (use `lib/table-uuid.sh <table>` for the
   UUID; keep `SETTINGS disk = 'datasets'`, and then `lib/refresh-intervals.sh` for
   `refresh_parts_interval`), `queries/`, `populate/run.sh`,
   `monitor/run.sh`, and `update/run.sh` if the source changes.
2. Only MergeTree-family tables (and plain views) belong in the shared database: materialized views,
   dictionaries, queues and refreshable views would run on every reader.
3. Mirror original files to `raw/<dataset>/` when the source is not durable.
4. Do not partition. Every partition is a separate set of objects to create, merge and delete, and
   this disk sustains five to ten object operations a second (see
   [docs/plain-rewritable-commit-lock.md](docs/plain-rewritable-commit-lock.md)); parts never merge
   across a partition boundary either, so partitioning a big table multiplies its object count for
   years. A partition per tour-year for half a million tennis matches took longer to drop than to
   load, and a partition per measurement-month left openintel_fdns with 30,000 parts for the first
   1% of its data. The sort key is what makes queries fast; put the column you would have
   partitioned on at the front of it. If a loader needs to undo a half-finished insert, `drop_parts_of`
   removes that insert's parts by name. It loses that race when the insert is long: over the half
   hour a month of CrUX takes, the parts it committed first have already been merged into parts no
   query id owns, and nine and a half million rows of four months nobody asked for are what that
   looks like. A unit of work that runs for more than a few minutes belongs in a staging table of
   its own, where failure is undone by dropping it and only a complete unit is moved into the table
   readers see (`create_staging` and `append_from_staging`).
5. Run `lib/run.sh <dataset> populate` and `monitor`, then update the table in this README with `lib/list-datasets.sh`.

Throwing a dataset away costs more than loading it. ClickHouse deletes objects one at a time while
holding the disk's metadata lock, so a `DROP TABLE` of any size blocks everything else on that disk
for hours - [lib/bulk-delete.py](lib/bulk-delete.py) does the same deletion through the bucket's
bulk API at about 2,200 objects a second instead of two.

## License

The contents of this repository (scripts, table definitions, queries, documentation) are licensed under the
[Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International](LICENSE) license (CC BY-NC-SA 4.0),
the same as [adsb.exposed](https://github.com/ClickHouse/adsb.exposed). The data itself belongs to its
original publishers and is redistributed under each dataset's own license, stated in its README.

## Sources

The initial collection comes from the ClickHouse [example datasets](https://clickhouse.com/docs/getting-started/example-datasets),
the [marketing-etl](https://github.com/ClickHouse/marketing-etl) pipelines and the datasets behind
[adsb.exposed](https://adsb.exposed/) ([source](https://github.com/ClickHouse/adsb.exposed)). Licenses are
per dataset; see each README.

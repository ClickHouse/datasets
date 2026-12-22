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

**Why parts under a gibibyte are packed.** Since 2026-12-02 the writer stores every part smaller than
1 GiB uncompressed as a single object (`min_bytes_for_full_part_storage = 1073741824`), with the
usual layout inside: Compact below 10 MiB, Wide above. Packing is not Compact under another name. A
reader still fetches a column as byte ranges of the object - one column of 16 M PyPI downloads
was 792 KiB in 16 requests, packed or not, against 11.9 MiB for the same part Compact - while the
writer pays about three requests a part instead of one per column stream: 12 S3 writes to insert
four parts instead of 222. That matters because every request on the writer waits in one shared
upload pool, and inserts spend their time in that queue rather than in CPU. Parts above a gibibyte,
which merges produce, stay Full; a packed part is buffered whole until it is finished, so the
threshold also bounds that memory. ClickHouse 26.10 and 26.11 read packed parts. Existing tables were
switched by `ALTER ... MODIFY SETTING`, not rewritten.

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
| [abc_radio](abc_radio/) | ABC radio — every song played on the Australian Broadcasting Corporation's music stations since 2014 | `abc_radio_days`, `abc_radio_plays`, `abc_radio_stations` | cron `35 4 * * *` |
| [abuse_ch](abuse_ch/) | abuse_ch — botnet C2 servers, malicious TLS certificates and YARA rules from abuse.ch | `abuse_ch_feodo_c2`, `abuse_ch_files`, `abuse_ch_ja3_fingerprints`, `abuse_ch_ssl_certificates`, `abuse_ch_yara_rules` | cron `45 11 * * *` |
| [acs_pums](acs_pums/) | ACS PUMS — the microdata almost every American statistic comes from | `acs_pums_files`, `acs_pums_household`, `acs_pums_labels`, `acs_pums_person`, `acs_pums_variables` | cron `25 9 * * 4` |
| [adsb](adsb/) | ADS-B aircraft positions — every flight, as the aircraft themselves broadcast it | `adsb_loads`, `planes`, `planes_sample10`, `planes_sample100` | cron `0 */6 * * *` |
| [aflow](aflow/) | AFLOW — three million computed inorganic compounds | `aflow_entries`, `aflow_slices` | cron `30 5 12 * *` |
| [ais](ais/) | AIS — 18.6 billion ship position reports, worldwide | `ais_positions`, `ais_vessel_names` | cron `30 4 * * *` |
| [alexandria](alexandria/) | Alexandria — 6.8 million DFT-relaxed crystals, under three functionals | `alexandria`, `alexandria_files` | cron `40 5 3 * *` |
| [alphafold](alphafold/) | AlphaFold DB — a predicted 3D structure for nearly every known protein | `alphafold_models`, `alphafold_snapshots` | cron `0 4 * * 2` |
| [amazon_reviews](amazon_reviews/) | Amazon customer reviews — 151 million of them, 1995 to 2015, with the full text | `amazon_reviews` | static |
| [amcsd](amcsd/) | amcsd — American Mineralogist Crystal Structure Database | `amcsd_powder_patterns`, `amcsd_structures` | cron `40 4 9 * *` |
| [amplab](amplab/) | AMPLab Big Data Benchmark, resurrected | `amplab_rankings_1node`, `amplab_rankings_5nodes`, `amplab_rankings_tiny`, `amplab_uservisits_1node`, `amplab_uservisits_5nodes`, `amplab_uservisits_tiny` | static |
| [anime_offline_database](anime_offline_database/) | anime-offline-database — every anime, matched across ten sites | `anime_offline_database` | cron `20 6 * * 0` |
| [ao3](ao3/) | AO3 — every fan work on Archive of Our Own, as of February 2021 | `ao3_tags`, `ao3_works` | static |
| [arch](arch/) | Arch Linux — the official repositories and the AUR | `arch_aur`, `arch_packages` | cron `20 7 * * *` |
| [arxiv](arxiv/) | arXiv — every paper since 1991, with abstracts and the authors' own source | `arxiv_papers`, `arxiv_tarballs`, `arxiv_text` | cron `15 3 * * *` |
| [asos](asos/) | asos — every hour at every American airfield since 1940 | `asos_observations`, `asos_stations` | static |
| [baci](baci/) | BACI — reconciled bilateral trade, every country pair and every product | `baci`, `baci_countries`, `baci_products`, `baci_years` | cron `20 6 1 * *` |
| [backblaze](backblaze/) | Backblaze Drive Stats — a row a drive a day, every SMART attribute, since 2013 | `backblaze_drive_stats`, `backblaze_files` | cron `0 7 5 2,5,8,11 *` |
| [bea](bea/) | BEA — the national accounts of the United States | `bea_observations`, `bea_series`, `bea_table_lines`, `bea_tables` | cron `10 14 * * *` |
| [bgp](bgp/) | BGP — every route the internet's public collectors have seen, and every change behind it | `bgp_collectors`, `bgp_files`, `bgp_ribs`, `bgp_updates` | cron `15 2 * * *` |
| [biogrid](biogrid/) | BioGRID — curated protein and genetic interactions from the literature | `biogrid_interactions`, `biogrid_releases` | cron `0 8 5 * *` |
| [birds](birds/) | Birds — 1.5 billion eBird sightings: what was seen, where, when and by whom | `birds`, `birds_sample10`, `birds_vernacular_names` | cron `0 5 15 * *` |
| [bitcoin](bitcoin/) | bitcoin — every block, transaction, input and output of the Bitcoin blockchain since 2009 | `bitcoin_blocks`, `bitcoin_days`, `bitcoin_inputs`, `bitcoin_outputs`, `bitcoin_transactions` | cron `30 7 * * *` |
| [bittorrent_alluvion](bittorrent_alluvion/) | BitTorrent in 2003 — two trackers' statistics pages, every half hour for seven weeks | `bittorrent_alluvion_listings`, `bittorrent_alluvion_pages`, `bittorrent_alluvion_sessions` | static |
| [bittorrent_peer_collector](bittorrent_peer_collector/) | BitTorrent Peer Collector — one swarm, five vantage points, once a second for a day | `bittorrent_peer_collector_replies` | static |
| [bittorrent_user_activity](bittorrent_user_activity/) | BitTorrent user activity, 2008 — six weeks of swarms from The Pirate Bay and Mininova | `bittorrent_user_activity_peer_snapshots`, `bittorrent_user_activity_peers`, `bittorrent_user_activity_torrent_snapshots`, `bittorrent_user_activity_torrents`, `bittorrent_user_activity_trackers` | static |
| [blast](blast/) | BLAST databases — the search space of NCBI BLAST, as tables | `blast_databases`, `blast_sequences`, `blast_volumes` | static |
| [bls](bls/) | BLS — every time series the Bureau of Labor Statistics publishes | `bls_aspects`, `bls_codes`, `bls_files`, `bls_observations`, `bls_series`, `bls_surveys` | cron `20 14 * * *` |
| [bluesky](bluesky/) | Bluesky firehose — every public post, like and follow of the network, as it happens | `bluesky` | continuous |
| [bluesky_car](bluesky_car/) | Bluesky repositories — the network as state rather than stream, from account archives | `bluesky_car_records`, `bluesky_car_repos` | static |
| [caida](caida/) | CAIDA — the commercial shape of the internet: who is whose customer, who owns which AS | `caida_as_organizations`, `caida_as_relationships`, `caida_facilities`, `caida_facility_organizations`, `caida_files`, `caida_ixp_facilities`, `caida_ixp_members`, `caida_ixps`, `caida_locations`, `caida_organizations`, `caida_prefix2as` | cron `20 9 * * *` |
| [celestrak](celestrak/) | CelesTrak orbital elements — where everything in Earth orbit is, and where it has been | `celestrak_gp`, `celestrak_satcat` | cron `10 */6 * * *` |
| [cell_towers](cell_towers/) | Cell towers — 43 million of them worldwide, from OpenCelliD | `cell_towers` | static |
| [census2012](census2012/) | Internet Census 2012 — one scan of the whole IPv4 address space, 265 billion records | `census2012_files`, `census2012_hostprobes`, `census2012_icmp_ping`, `census2012_ip_id_sequence`, `census2012_rdns`, `census2012_serviceprobes`, `census2012_syncscan`, `census2012_tcpip_fingerprints`, `census2012_traceroute` | static |
| [chembl](chembl/) | ChEMBL — bioactive molecules, their targets, and every measured activity | `chembl_action_type`, `chembl_activities`, `chembl_activity_properties`, `chembl_activity_smid`, `chembl_activity_stds_lookup`, `chembl_activity_supp`, `chembl_activity_supp_map`, `chembl_assay_class_map`, `chembl_assay_classification`, `chembl_assay_parameters`, `chembl_assay_type`, `chembl_assays`, `chembl_atc_classification`, `chembl_binding_sites`, `chembl_bio_component_sequences`, `chembl_bioassay_ontology`, `chembl_biotherapeutic_components`, `chembl_biotherapeutics`, `chembl_cell_dictionary`, `chembl_chembl_id_lookup`, `chembl_chembl_release`, `chembl_component_class`, `chembl_component_domains`, `chembl_component_go`, `chembl_component_sequences`, `chembl_component_synonyms`, `chembl_compound_properties`, `chembl_compound_records`, `chembl_compound_structural_alerts`, `chembl_compound_structures`, `chembl_confidence_score_lookup`, `chembl_data_validity_lookup`, `chembl_defined_daily_dose`, `chembl_docs`, `chembl_domains`, `chembl_drug_indication`, `chembl_drug_mechanism`, `chembl_drug_warning`, `chembl_formulations`, `chembl_go_classification`, `chembl_indication_refs`, `chembl_ligand_eff`, `chembl_mechanism_refs`, `chembl_metabolism`, `chembl_metabolism_refs`, `chembl_molecule_atc_classification`, `chembl_molecule_dictionary`, `chembl_molecule_hierarchy`, `chembl_molecule_synonyms`, `chembl_organism_class`, `chembl_patent_use_codes`, `chembl_pesticide_class_mapping`, `chembl_pesticide_classification`, `chembl_predicted_binding_domains`, `chembl_product_patents`, `chembl_products`, `chembl_protein_classification`, `chembl_relationship_type`, `chembl_releases`, `chembl_site_components`, `chembl_source`, `chembl_structural_alert_sets`, `chembl_structural_alerts`, `chembl_target_components`, `chembl_target_dictionary`, `chembl_target_relations`, `chembl_target_type`, `chembl_tissue_dictionary`, `chembl_usan_stems`, `chembl_variant_sequences`, `chembl_version`, `chembl_warning_refs` | static |
| [chronicling_america](chronicling_america/) | Historic American newspapers — every page the Library of Congress has OCR'd, to 1963 | `chronicling_america_batches`, `chronicling_america_pages` | cron `0 4 7 * *` |
| [cia_readingroom](cia_readingroom/) | CIA reading room — a million declassified documents, catalogued and OCR'd | `cia_document_text`, `cia_documents` | cron `0 3 20 * *` |
| [cifar](cifar/) | cifar — CIFAR-10 and CIFAR-100, 120,000 labelled tiny images, pixels included | `cifar10`, `cifar100` | static |
| [cisco_umbrella](cisco_umbrella/) | Cisco Umbrella Popularity List — the top million queried domains, daily since 2017 | `cisco_umbrella` | cron `0 * * * *` |
| [clickhouse_binary](clickhouse_binary/) | ClickHouse binaries — every byte of every release | `clickhouse_binary_bytes`, `clickhouse_binary_symbols`, `clickhouse_binary_versions` | cron `20 3 * * *` |
| [clickhouse_git](clickhouse_git/) | ClickHouse git history — every commit, changed file and changed line in the repository | `clickhouse_commits`, `clickhouse_file_changes`, `clickhouse_files`, `clickhouse_line_changes` | cron `0 1 * * *` |
| [clickpy](clickpy/) | ClickPy — every download from PyPI since 2016 | `clickpy_countries`, `clickpy_project_to_repo_name`, `clickpy_projects`, `clickpy_pypi`, `clickpy_pypi_downloads`, `clickpy_pypi_downloads_by_version`, `clickpy_pypi_downloads_max_min`, `clickpy_pypi_downloads_per_day`, `clickpy_pypi_downloads_per_day_by_version`, `clickpy_pypi_downloads_per_day_by_version_by_country`, `clickpy_pypi_downloads_per_day_by_version_by_file_type`, `clickpy_pypi_downloads_per_day_by_version_by_installer_by_type`, `clickpy_pypi_downloads_per_day_by_version_by_installer_by_type_by_country`, `clickpy_pypi_downloads_per_day_by_version_by_python`, `clickpy_pypi_downloads_per_day_by_version_by_python_by_country`, `clickpy_pypi_downloads_per_day_by_version_by_system`, `clickpy_pypi_downloads_per_day_by_version_by_system_by_country`, `clickpy_pypi_downloads_per_month` | cron `0 9 * * *` |
| [clinvar](clinvar/) | ClinVar — human genetic variants and what clinical laboratories say they do | `clinvar_snapshots`, `clinvar_submissions`, `clinvar_variants` | cron `30 11 * * 2` |
| [coco](coco/) | coco — Microsoft COCO 2017, every image and every annotation | `coco_annotations`, `coco_captions`, `coco_categories`, `coco_images`, `coco_licenses`, `coco_panoptic_masks`, `coco_panoptic_segments`, `coco_stuff` | static |
| [cod](cod/) | cod — the Crystallography Open Database, every measured crystal structure as a row and as a CIF | `cod_structures` | cron `0 4 * * 2` |
| [coffeeshop](coffeeshop/) | Coffee shop benchmark — a synthetic retail star schema for the versions benchmark | `coffeeshop_dim_locations`, `coffeeshop_dim_products`, `coffeeshop_fact_sales_1b`, `coffeeshop_fact_sales_500m`, `coffeeshop_fact_sales_5b` | static |
| [common_crawl_index](common_crawl_index/) | Common Crawl URL index | `common_crawl_crawls`, `common_crawl_domain_ranks`, `common_crawl_host_ranks`, `common_crawl_index`, `common_crawl_index_files`, `common_crawl_ranks_files` | cron `30 6 * * 2` |
| [commons](commons/) | Wikimedia Commons — 150 million files, their categories, their uses and their EXIF | `commons_captions`, `commons_categories`, `commons_dumps`, `commons_files`, `commons_geotags`, `commons_pages`, `commons_statements`, `commons_usage` | cron `0 3 10 * *` |
| [companies](companies/) | Companies — seventeen million of them, as they looked at the end of 2023 | `companies` | static |
| [companies_house](companies_house/) | companies_house — every live UK company, and who controls it | `companies_house_builds`, `companies_house_companies`, `companies_house_psc`, `companies_house_psc_statements` | cron `15 11 * * *` |
| [courtlistener](courtlistener/) | American case law — every opinion CourtListener holds, Supreme Court to state trial courts | `courtlistener_citation_map`, `courtlistener_citations`, `courtlistener_clusters`, `courtlistener_courts`, `courtlistener_dockets`, `courtlistener_opinions` | cron `0 5 12 1,4,7,10 *` |
| [covid19](covid19/) | COVID-19 Open Data — daily cases, deaths and tests for every country and region | `covid19` | static |
| [cpan](cpan/) | CPAN — every line of every Perl distribution | `cpan_distributions`, `cpan_files`, `cpan_lines` | cron `10 4 * * 3` |
| [cpp](cpp/) | C and C++ on GitHub — 1.68 billion source files of 2.64 million repositories | `cpp` | static |
| [cran](cran/) | CRAN — every line of every R package | `cran_files`, `cran_lines`, `cran_packages` | cron `20 3 * * 1` |
| [crates_io](crates_io/) | crates.io — every line of every Rust crate | `crates_io_crates`, `crates_io_files`, `crates_io_lines` | cron `50 2 * * 4` |
| [cricsheet](cricsheet/) | Cricsheet — ball by ball for 23,216 cricket matches, transcribed by volunteers | `cricsheet_deliveries`, `cricsheet_matches` | cron `0 5 * * *` |
| [criteo](criteo/) | Criteo 1 TB click logs — 24 days of ad traffic, the largest public click dataset | `criteo` | static |
| [crossref](crossref/) | Crossref — the metadata behind DOIs: every article, chapter, preprint and dataset | `crossref_references`, `crossref_works` | cron `0 5 * * *` |
| [crux](crux/) | CrUX — the Chrome User Experience Report | `crux_months`, `crux_origins` | cron `30 4 15 * *` |
| [cve](cve/) | cve — every CVE ever issued, and whether anyone is actually using it | `cve`, `cve_affected`, `cve_epss`, `cve_kev`, `cve_metrics`, `cve_references` | cron `25 * * * *` |
| [datacomp](datacomp/) | DataComp CommonPool — 12.8 billion image-text pairs from Common Crawl | `datacomp`, `datacomp_files` | static |
| [db1b](db1b/) | db1b — what Americans paid to fly, every quarter since 1993 | `db1b_coupons`, `db1b_markets`, `db1b_quarters`, `db1b_tickets` | cron `40 6 * * 2` |
| [dbpedia](dbpedia/) | DBpedia with OpenAI embeddings — a million Wikipedia abstracts as 1536-dimension vectors | `dbpedia` | static |
| [dbsnp](dbsnp/) | dbSNP — every catalogued human genetic variant and its rs number | `dbsnp_files`, `dbsnp_variants` | cron `0 5 1 * *` |
| [debian](debian/) | Debian — every line of the source of an operating system | `debian_files`, `debian_lines`, `debian_packages`, `debian_release_files`, `debian_release_lines`, `debian_release_packages` | cron `40 1 * * 2` |
| [debian_binary](debian_binary/) | Debian binaries — every file of every package, bytes included | `debian_binary_archive_members`, `debian_binary_elf`, `debian_binary_elf_dwarf_units`, `debian_binary_elf_dynamic`, `debian_binary_elf_notes`, `debian_binary_elf_sections`, `debian_binary_elf_segments`, `debian_binary_elf_symbols`, `debian_binary_files`, `debian_binary_packages`, `debian_binary_release_files`, `debian_binary_release_packages` | cron `40 1 * * 4` |
| [dino10b](dino10b/) | DINO10B — ten billion image descriptors, and the right answers | `dino10b_files`, `dino10b_ground_truth`, `dino10b_queries`, `dino10b_train`, `dino10b_vectors` | static |
| [discogs](discogs/) | Discogs — every pressing of every record, catalogued by the people who own them | `discogs_artists`, `discogs_labels`, `discogs_masters`, `discogs_releases`, `discogs_tracks` | cron `0 7 3 * *` |
| [docker_hub](docker_hub/) | Docker Hub, live — every push as it happens, the tags and layers it made, and the repositories behind them | `docker_hub_collector`, `docker_hub_layers`, `docker_hub_repositories`, `docker_hub_tags`, `docker_hub_updates` | continuous |
| [docker_hub_2020](docker_hub_2020/) | Docker Hub in May 2020 — every repository, its tags, and the git history behind it | `docker_hub_2020_bitbucket_users`, `docker_hub_2020_builds`, `docker_hub_2020_changed_files`, `docker_hub_2020_commits`, `docker_hub_2020_dockerfiles`, `docker_hub_2020_github_users`, `docker_hub_2020_images`, `docker_hub_2020_repositories`, `docker_hub_2020_tags`, `docker_hub_2020_users` | static |
| [dvf](dvf/) | dvf — every property sale in France for the last five years | `dvf`, `dvf_files` | cron `20 5 * * 1` |
| [earthchem](earthchem/) | earthchem — PetDB 2.0: every published geochemical analysis of igneous and metamorphic rock in EarthChem's synthesis | `earthchem_analyses`, `earthchem_loads`, `earthchem_values` | cron `40 5 3 * *` |
| [edgar_logs](edgar_logs/) | SEC EDGAR access logs — who read which company filing, 2003 to 2017 | `edgar_filers`, `edgar_logs`, `edgar_logs_days` | static |
| [eia930](eia930/) | EIA-930 — how the US grid actually ran, hour by hour | `eia930`, `eia930_series` | cron `20 11 * * *` |
| [elevation](elevation/) | elevation — the height of every point on Earth | `elevation_files`, `elevation_tiles` | static |
| [energy_charts](energy_charts/) | Energy-Charts — European electricity, and the continent's heartbeat | `energy_charts`, `energy_charts_cross_border`, `energy_charts_frequency`, `energy_charts_installed`, `energy_charts_loaded`, `energy_charts_price`, `energy_charts_series` | cron `35 5 * * *` |
| [enron](enron/) | Enron — half a million real corporate emails | `enron_emails`, `enron_files` | static |
| [environmental_sensors](environmental_sensors/) | Sensor.Community environmental sensors — citizen-run air quality readings worldwide | `sensors` | cron `0 14 * * *` |
| [epc](epc/) | epc — every Energy Performance Certificate in England and Wales, mapped | `epc` | static |
| [epstein_files](epstein_files/) | Epstein files — the DOJ production and the House Oversight release, as text | `epstein_files`, `epstein_files_house_oversight`, `epstein_files_sources` | static |
| [esm_atlas](esm_atlas/) | ESM Metagenomic Atlas — 774 million predicted protein structures from environmental DNA | `esm_atlas_hq_clusters`, `esm_atlas_structures` | static |
| [ethereum](ethereum/) | ethereum — every block, transaction, log, token transfer, trace and contract of Ethereum since 2015 | `ethereum_blocks`, `ethereum_contracts`, `ethereum_days`, `ethereum_logs`, `ethereum_token_transfers`, `ethereum_traces`, `ethereum_transactions` | cron `45 7 * * *` |
| [eubucco](eubucco/) | eubucco — 200 million European buildings, with height, age and use | `eubucco` | static |
| [eurosat](eurosat/) | eurosat — 27,000 labelled satellite patches, imagery included | `eurosat` | static |
| [eurostat](eurostat/) | Eurostat — the whole European statistical system | `eurostat_codes`, `eurostat_datasets`, `eurostat_observations`, `eurostat_series` | cron `30 12 * * *` |
| [f1db](f1db/) | Formula One — every race, driver, lap and pit stop since 1950 | `f1db_circuits`, `f1db_constructor_standings`, `f1db_constructors`, `f1db_driver_standings`, `f1db_drivers`, `f1db_pit_stops`, `f1db_qualifying_results`, `f1db_race_results`, `f1db_races` | cron `0 4 * * 2` |
| [faostat](faostat/) | FAOSTAT — what the world grows, eats, trades, fertilises and emits | `faostat_datasets`, `faostat_observations` | cron `40 3 * * 2` |
| [fara](fara/) | fara — every registered foreign agent in the United States since 1942 | `fara_files`, `fara_foreign_principals`, `fara_registrant_docs`, `fara_registrants`, `fara_short_forms` | cron `30 13 * * *` |
| [fcc_amateur](fcc_amateur/) | FCC amateur radio licenses — every US callsign, with the addresses truncated | `fcc_amateur_files`, `fcc_amateur_history`, `fcc_amateur_licenses` | cron `15 14 * * 1` |
| [fcc_broadcast](fcc_broadcast/) | FCC broadcast stations — every US TV, FM and AM station, live, with the CDBS engineering history | `fcc_broadcast_cdbs_am_ant_sys`, `fcc_broadcast_cdbs_am_augs`, `fcc_broadcast_cdbs_am_eng_data`, `fcc_broadcast_cdbs_am_towers`, `fcc_broadcast_cdbs_ant_make`, `fcc_broadcast_cdbs_ant_pattern`, `fcc_broadcast_cdbs_app_tracking`, `fcc_broadcast_cdbs_application`, `fcc_broadcast_cdbs_call_sign_history`, `fcc_broadcast_cdbs_facility`, `fcc_broadcast_cdbs_files`, `fcc_broadcast_cdbs_fm_eng_data`, `fcc_broadcast_cdbs_frn_history`, `fcc_broadcast_cdbs_int_translator`, `fcc_broadcast_cdbs_ownership_group`, `fcc_broadcast_cdbs_ownership_report`, `fcc_broadcast_cdbs_tv_eng_data`, `fcc_broadcast_facilities`, `fcc_broadcast_facility_snapshots` | cron `40 9 * * 3` |
| [fec](fec/) | US campaign finance — every contribution and expenditure the FEC has published since 1980 | `fec_candidate_committee_links`, `fec_candidates`, `fec_committee_contributions`, `fec_committee_transfers`, `fec_committees`, `fec_files`, `fec_individual_contributions`, `fec_operating_expenditures` | cron `0 6 * * 1` |
| [fineweb](fineweb/) | FineWeb — 25.9 billion English web pages from Common Crawl | `fineweb`, `fineweb_files` | static |
| [flickr](flickr/) | Flickr — 217 million geotagged photos, with their metadata | `flickr_photos` | static |
| [flyem](flyem/) | FlyEM — three fruit fly connectomes from Janelia: a whole male nervous system, a nerve cord and half a brain | `flyem_hemibrain_contacts`, `flyem_hemibrain_mitochondria`, `flyem_hemibrain_neurons`, `flyem_hemibrain_synapses`, `flyem_hemibrain_tbars`, `flyem_malecns_bodies`, `flyem_malecns_connections`, `flyem_malecns_neurons`, `flyem_malecns_synapse_points`, `flyem_malecns_synapses`, `flyem_malecns_tbars`, `flyem_manc_neurons`, `flyem_manc_synapses` | static |
| [flywire](flywire/) | FlyWire — the whole brain of a fruit fly: 139,000 neurons and 130 million synapses | `flywire_connections`, `flywire_neurons`, `flywire_skeleton_nodes`, `flywire_synapses` | static |
| [fourchan_pol](fourchan_pol/) | 4chan /pol/ — 134.5 million posts, scored for toxicity and tagged for entities | `fourchan_pol_chunks`, `fourchan_pol_entities`, `fourchan_pol_posts`, `fourchan_pol_threads` | static |
| [fourplebs](fourplebs/) | 4plebs — a billion 4chan posts from eleven boards | `fourplebs_boards`, `fourplebs_files`, `fourplebs_image_files`, `fourplebs_images`, `fourplebs_posts` | cron `0 4 20 2,8 *` |
| [foursquare_places](foursquare_places/) | Foursquare Open Source Places — a global point-of-interest directory, openly licensed | `foursquare_categories`, `foursquare_places` | cron `0 10 * * 5` |
| [fr_fuel_prices](fr_fuel_prices/) | fr_fuel_prices — every price at every French filling station since 2007 | `fr_fuel_prices`, `fr_fuel_prices_closures`, `fr_fuel_prices_files`, `fr_fuel_prices_outages`, `fr_fuel_prices_stations` | cron `40 1 * * *` |
| [frb](frb/) | Federal Reserve Board — rates, money and the financial accounts of the United States | `frb_codes`, `frb_observations`, `frb_releases`, `frb_series` | cron `50 21 * * *` |
| [gaia](gaia/) | Gaia DR3 and DR4: two billion stars, and 395 billion rows of what Gaia saw of them | `gaia_files`, `gaia_source`, `dr4_files` and 142 `dr4_*` tables (one per DR4 product, see [gaia/dr4/products.tsv](gaia/dr4/products.tsv)) | static |
| [gbif](gbif/) | GBIF species occurrences — where every recorded organism has been seen | `gbif_occurrences`, `gbif_occurrences_sample10` | cron `0 6 3 * *` |
| [gdelt](gdelt/) | GDELT — machine-coded news events from the world press, with tone and location | `gdelt_events`, `gdelt_files`, `gdelt_gkg`, `gdelt_gkg_v1`, `gdelt_mentions` | cron `25 * * * *` |
| [gdelt_tv](gdelt_tv/) | GDELT TV News Ngrams — every word and phrase spoken on US and international TV news, 2009–2024 | `gdelt_tv_days`, `gdelt_tv_ngrams`, `gdelt_tv_shows` | cron `40 5 * * 1` |
| [genbank](genbank/) | GenBank — the public archive of nucleotide sequences, parsed | `genbank_files`, `genbank_records` | static |
| [gene_ontology](gene_ontology/) | Gene Ontology — the vocabulary of gene function, and what is known about which genes | `go_annotations`, `go_terms` | cron `0 7 3 * *` |
| [gentoo](gentoo/) | Gentoo — the whole portage tree | `gentoo_ebuilds`, `gentoo_files`, `gentoo_lines`, `gentoo_packages` | cron `50 6 * * *` |
| [geonames](geonames/) | GeoNames — 13.5 million named places on Earth | `geonames`, `geonames_admin_divisions`, `geonames_alternate_names`, `geonames_countries`, `geonames_feature_codes`, `geonames_hierarchy` | cron `50 4 * * 3` |
| [georoc](georoc/) | georoc — GEOROC: the geochemistry of volcanic rocks, mantle xenoliths, minerals and melt inclusions, from the literature | `georoc_files`, `georoc_references`, `georoc_samples`, `georoc_values` | cron `20 6 12 * *` |
| [github_api](github_api/) | GitHub repository and user metadata — REST API snapshots of the public graph | `github_repos`, `github_users` | cron `0 2 * * *` |
| [github_events](github_events/) | GitHub events — an archive for the past, a collector for the present | `github_events`, `github_events_firehose`, `github_events_hours` | continuous |
| [github_files](github_files/) | GitHub files — 10.9 billion files from repository archives, binary included | `github_files` | static |
| [github_repositories](github_repositories/) | GitHub repository archives — the source trees themselves | `github_repositories`, `github_repository_files` | cron `0 3 1 * *` |
| [glam](glam/) | GLAM — aggregated Firefox telemetry | `glam_metrics`, `glam_requests` | cron `40 7 * * *` |
| [gleif](gleif/) | gleif — every Legal Entity Identifier, who owns whom, and who will not say | `gleif_files`, `gleif_lei`, `gleif_lei_mappings`, `gleif_relationships`, `gleif_reporting_exceptions` | cron `30 19 * * *` |
| [gnomad](gnomad/) | gnomAD — human genetic variation in 807,000 people | `gnomad_exomes`, `gnomad_files`, `gnomad_genomes`, `gnomad_joint` | static |
| [gnome](gnome/) | GNoME — the crystals Google DeepMind's graph networks discovered | `gnome`, `gnome_files`, `gnome_hull_references`, `gnome_r2scan` | cron `50 5 4 * *` |
| [gnutella](gnutella/) | Gnutella traces, 2004 — five weeks of everything one peer heard | `gnutella_events`, `gnutella_ip_countries`, `gnutella_malformed_lines`, `gnutella_traces` | static |
| [go](go/) | Go — every line of every module | `go_files`, `go_lines`, `go_modules` | cron `0 1 17 * *` |
| [goes_glm](goes_glm/) | GOES GLM lightning — every flash the satellite sees over the Americas | `glm_lightning` | cron `10 * * * *` |
| [govinfo](govinfo/) | United States law, as the government publishes it | `govinfo_bill_actions`, `govinfo_bill_sponsors`, `govinfo_bill_subjects`, `govinfo_bill_summaries`, `govinfo_bill_text`, `govinfo_bills`, `govinfo_files`, `govinfo_fr_documents`, `govinfo_statutes`, `govinfo_units` | cron `0 8 * * *` |
| [gtfs](gtfs/) | GTFS-Realtime vehicle positions — buses, trains and ferries, polled every 15 seconds | `gtfs_vehicle_positions` | continuous |
| [gutenberg](gutenberg/) | Project Gutenberg — every ebook published since 1971, with the full text | `gutenberg_books` | cron `0 4 * * 2` |
| [h01](h01/) | H01 — a fragment of human brain: every cell, every synapse, and every contact between them | `h01_files`, `h01_objects`, `h01_segments`, `h01_somas`, `h01_synapses` | static |
| [h2o](h2o/) | h2o db-benchmark — five billion-row tables that exist only to be grouped | `h2o_datasets`, `h2o_g1_1e9_1e1_0_0`, `h2o_g1_1e9_1e2_0_0`, `h2o_g1_1e9_1e2_0_1`, `h2o_g1_1e9_1e2_5_0`, `h2o_g1_1e9_2e0_0_0` | static |
| [hackage](hackage/) | Hackage — every line of every Haskell package | `hackage_files`, `hackage_lines`, `hackage_packages` | cron `20 5 * * 6` |
| [hackernews](hackernews/) | Hacker News — every story, comment, poll and job ever posted | `hackernews`, `hackernews_changes`, `hackernews_parent_links`, `hackernews_parents`, `hackernews_top`, `hackernews_user_changes`, `hackernews_users` | continuous |
| [hansard](hansard/) | Hansard — everything said in the UK's parliaments, as the official report recorded it | `hansard_files`, `hansard_speeches` | cron `0 7 * * *` |
| [hathitrust](hathitrust/) | HathiTrust — every volume in the digital library, and whether you may read it | `hathitrust_snapshots`, `hathitrust_volumes` | cron `40 8 * * *` |
| [hls_crops](hls_crops/) | hls_crops — satellite imagery with the right answer attached | `hls_crops`, `hls_crops_classes` | static |
| [hls_gapfill](hls_gapfill/) | hls_gapfill — satellite imagery with holes in it, and the answer underneath | `hls_gapfill_chips`, `hls_gapfill_cloud_masks` | static |
| [homebrew](homebrew/) | Homebrew — 16,588 build recipes, and how often each was installed | `homebrew_analytics`, `homebrew_casks`, `homebrew_files`, `homebrew_formulae`, `homebrew_lines` | cron `40 6 * * *` |
| [hospital_prices](hospital_prices/) | hospital_prices — what US hospitals say they charge, and what each insurer pays them | `hospital_prices_charges`, `hospital_prices_domains`, `hospital_prices_fetches`, `hospital_prices_files`, `hospital_prices_locations` | cron `0 4 2 * *` |
| [human_protein_atlas](human_protein_atlas/) | Human Protein Atlas — where every human gene is expressed, at RNA and protein level | `hpa_genes`, `hpa_ihc`, `hpa_releases`, `hpa_rna_expression`, `hpa_subcellular`, `hpa_transcript_expression` | cron `0 9 * * 1` |
| [icews](icews/) | icews — machine-coded political events from the news, 1995-2024: ICEWS and POLECAT | `icews_events`, `icews_files`, `polecat_events` | cron `30 7 5 * *` |
| [icij_offshore_leaks](icij_offshore_leaks/) | icij_offshore_leaks — the Panama, Paradise and Pandora Papers as a graph | `icij_offshore_leaks_files`, `icij_offshore_leaks_nodes`, `icij_offshore_leaks_relationships` | cron `15 6 * * 1` |
| [iex](iex/) | IEX — every trade on a US stock exchange, for a decade, nanosecond-stamped | `iex_days`, `iex_events`, `iex_trades` | cron `40 10 * * *` |
| [inaturalist](inaturalist/) | iNaturalist observations — hundreds of millions of citizen-science wildlife records | `inaturalist_observations`, `inaturalist_taxa` | cron `0 7 * * 1` |
| [inside_airbnb](inside_airbnb/) | inside_airbnb — every Airbnb listing, night and review Inside Airbnb has collected | `inside_airbnb_calendar`, `inside_airbnb_files`, `inside_airbnb_listings`, `inside_airbnb_reviews`, `inside_airbnb_snapshots` | cron `40 6 * * *` |
| [interpro](interpro/) | InterPro — protein families, domains and sites, matched to every UniProt protein | `interpro_entries`, `interpro_files`, `interpro_go`, `interpro_hierarchy`, `interpro_matches` | static |
| [ip2asn](ip2asn/) | IP to AS — three independently built mappings from address to autonomous system | `ip2asn_dbip`, `ip2asn_files`, `ip2asn_prefixes`, `ip2asn_ranges` | cron `30 6 * * *` |
| [jarvis](jarvis/) | JARVIS — NIST's materials databases: 95,000 DFT materials and what they do | `jarvis_dft`, `jarvis_ff`, `jarvis_interfaces`, `jarvis_qe_tb`, `jarvis_releases`, `jarvis_supercon`, `jarvis_surfaces`, `jarvis_vacancies` | cron `15 8 3 * *` |
| [job](job/) | Join Order Benchmark — 113 queries over a real, highly correlated IMDb snapshot | `job_aka_name`, `job_aka_title`, `job_cast_info`, `job_char_name`, `job_comp_cast_type`, `job_company_name`, `job_company_type`, `job_complete_cast`, `job_info_type`, `job_keyword`, `job_kind_type`, `job_link_type`, `job_movie_companies`, `job_movie_info`, `job_movie_info_idx`, `job_movie_keyword`, `job_movie_link`, `job_name`, `job_person_info`, `job_role_type`, `job_title` | static |
| [jpl_horizons](jpl_horizons/) | JPL Horizons spacecraft trajectories — where 276 spacecraft went, Mariner 2 onwards | `jpl_horizons_spacecraft`, `jpl_horizons_vectors` | cron `30 5 * * *` |
| [jpl_sbdb](jpl_sbdb/) | JPL Small-Body Database — every asteroid and comet JPL has an orbit for | `jpl_sbdb_bodies` | cron `40 3 * * 1` |
| [jsonbench](jsonbench/) | JSONBench — one billion Bluesky events, the JSON analytics benchmark | `jsonbench` | static |
| [kexp](kexp/) | kexp — every play on KEXP 90.3 FM Seattle since 2001: songs, DJs, shows, MusicBrainz ids | `kexp_hosts`, `kexp_lists`, `kexp_plays`, `kexp_plays_months`, `kexp_programs`, `kexp_shows`, `kexp_timeslots` | cron `25 11 * * *` |
| [kontur_population](kontur_population/) | Kontur population — global population density as 33 million H3 hexagons | `kontur_population` | static |
| [laion_400m](laion_400m/) | LAION-400M, cleaned — 360.8 million image-text pairs with CLIP embeddings of both | `laion_400m`, `laion_400m_files` | static |
| [laion_5b_100m](laion_5b_100m/) | LAION-5B (100 M subset) — image-text pairs with 768-dimension CLIP embeddings | `laion_5b_100m` | static |
| [laion_natural](laion_natural/) | LAION-Natural — CLIP embeddings of 514 million natural photographs from Re-LAION | `laion_natural`, `laion_natural_files` | static |
| [lichess](lichess/) | Lichess — every rated game played since 2013, around eight billion of them | `lichess_games` | cron `0 7 8 * *` |
| [loc_marc](loc_marc/) | Library of Congress MARC records — the national catalogue, its authorities and its classification | `loc_marc_authorities`, `loc_marc_bibliographic`, `loc_marc_classification`, `loc_marc_files` | static |
| [lodes](lodes/) | LODES — every commute in America, 2002 to 2023 | `lodes_files`, `lodes_od`, `lodes_rac`, `lodes_wac`, `lodes_xwalk` | cron `10 8 * * 2` |
| [logan](logan/) | Logan — assembly statistics for every run in the Sequence Read Archive | `logan_assemblies`, `logan_versions` | cron `0 6 1 * *` |
| [london_smart_meters](london_smart_meters/) | Low Carbon London — 167 million half hours of what London households actually did | `london_smart_meters`, `london_smart_meters_files`, `london_smart_meters_tariff` | cron `15 6 * * 1` |
| [macrostrat](macrostrat/) | Macrostrat — the rock record as tables: stratigraphic columns, units, names, and a harmonised geologic map of the world | `macrostrat_columns`, `macrostrat_definitions`, `macrostrat_drilling_sites`, `macrostrat_fossils`, `macrostrat_intervals`, `macrostrat_loads`, `macrostrat_map_polygons`, `macrostrat_map_sources`, `macrostrat_measurements`, `macrostrat_minerals`, `macrostrat_refs`, `macrostrat_sections`, `macrostrat_strat_name_concepts`, `macrostrat_strat_names`, `macrostrat_units` | cron `15 5 * * 1` |
| [magnetdb](magnetdb/) | MagnetDB — 28.6 million torrents found in the BitTorrent DHT, 2018–2024, and every file in them | `magnetdb_files`, `magnetdb_torrents` | static |
| [mangabaka](mangabaka/) | MangaBaka — manga, manhwa, manhua and light novels | `mangabaka_series`, `mangabaka_tags` | cron `10 5 * * *` |
| [materials_project](materials_project/) | Materials Project — computed properties of 280,000 inorganic crystals | `materials_project_builds`, `materials_project_elasticity`, `materials_project_insertion_electrodes`, `materials_project_robocrys`, `materials_project_summary`, `materials_project_thermo` | cron `40 7 * * 3` |
| [mawi](mawi/) | MAWI — twenty-seven years of the same measurement on one Japanese backbone link | `mawi_files`, `mawi_packet_sizes`, `mawi_protocols`, `mawi_traces` | cron `50 12 * * *` |
| [mbta_gtfs](mbta_gtfs/) | MBTA GTFS schedules — every Boston transit timetable since 2009 | `mbta_gtfs_agency`, `mbta_gtfs_areas`, `mbta_gtfs_calendar`, `mbta_gtfs_calendar_attributes`, `mbta_gtfs_calendar_dates`, `mbta_gtfs_checkpoints`, `mbta_gtfs_directions`, `mbta_gtfs_facilities`, `mbta_gtfs_facilities_properties`, `mbta_gtfs_facilities_properties_definitions`, `mbta_gtfs_fare_leg_rules`, `mbta_gtfs_fare_media`, `mbta_gtfs_fare_products`, `mbta_gtfs_fare_transfer_rules`, `mbta_gtfs_feed_info`, `mbta_gtfs_files`, `mbta_gtfs_levels`, `mbta_gtfs_lines`, `mbta_gtfs_linked_datasets`, `mbta_gtfs_multi_route_trips`, `mbta_gtfs_pathways`, `mbta_gtfs_route_patterns`, `mbta_gtfs_routes`, `mbta_gtfs_shapes`, `mbta_gtfs_stop_areas`, `mbta_gtfs_stop_times`, `mbta_gtfs_stops`, `mbta_gtfs_timeframes`, `mbta_gtfs_transfers`, `mbta_gtfs_trips`, `mbta_gtfs_trips_properties`, `mbta_gtfs_trips_properties_definitions` | cron `40 6 * * *` |
| [mediawiki_history](mediawiki_history/) | MediaWiki history — every revision, page and user event of every wiki since 2001 | `mediawiki_history`, `mediawiki_history_files` | cron `0 3 10 * *` |
| [menus](menus/) | New York Public Library menus — historical restaurant menus, dish by dish, with prices | `menus_dish`, `menus_menu`, `menus_menu_item`, `menus_menu_item_denorm`, `menus_menu_page` | static |
| [merklemap](merklemap/) | merklemap — DNS records of 700 million hostnames from certificate transparency, October 2024 | `merklemap_dns`, `merklemap_loads` | static |
| [metrica](metrica/) | Anonymized web analytics — the Yandex.Metrica hits and visits used in ClickHouse benchmarks | `metrica_hits`, `metrica_hits_100m`, `metrica_visits` | static |
| [mgbench](mgbench/) | MgBench — an analytical benchmark over machine-generated log data | `mgbench_logs1`, `mgbench_logs2`, `mgbench_logs3` | static |
| [mgnify](mgnify/) | MGnify proteins — 5.7 billion proteins from environmental and microbiome DNA | `mgnify_biome_counts`, `mgnify_biomes`, `mgnify_cluster_seqs`, `mgnify_clusters`, `mgnify_clusters_metadata`, `mgnify_counts`, `mgnify_files`, `mgnify_protein_sequences`, `mgnify_proteins_metadata`, `mgnify_proteins_pfam` | static |
| [mica](mica/) | MiCA — prices on a crypto exchange authorised in the EU, and the register of all of them | `mica_candles`, `mica_casps`, `mica_markets`, `mica_trades` | cron `48 * * * *` |
| [microns](microns/) | MICrONS — a cubic millimeter of mouse visual cortex: 337 million synapses, and what the neurons saw | `microns_connections`, `microns_coregistration`, `microns_nuclei`, `microns_skeleton_nodes`, `microns_skeletons`, `microns_stimulus`, `microns_synapses`, `microns_unit_responses`, `microns_units`, `microns_volume_synapses` | static |
| [microsoft_buildings](microsoft_buildings/) | Microsoft building footprints — ~1.4 billion buildings, as polygons | `microsoft_buildings`, `microsoft_buildings_files` | cron `40 3 * * 6` |
| [mifid](mifid/) | MiFID — every trade on the European exchanges that let their data be passed on | `mifid_trades` | cron `23 * * * *` |
| [minicrawl](minicrawl/) | Mini-crawl of the top million websites — the front page of each, fetched every day | `minicrawl` | cron `30 6 * * *` |
| [mining_footprint](mining_footprint/) | Mining footprint — the land the world's mines occupy, traced from satellite imagery | `mining_area_per_country`, `mining_polygons` | static |
| [mlab](mlab/) | M-Lab — how fast the internet actually was, by country, region and AS, since 2020 | `mlab_daily_stats`, `mlab_files` | cron `0 13 * * 1` |
| [mnist](mnist/) | mnist — MNIST and its family, 3.4 million images as raw pixels | `emnist`, `fashion_mnist`, `kmnist`, `kuzushiji49`, `kuzushiji_kanji`, `mnist`, `qmnist`, `xnist` | static |
| [mongodb_samples](mongodb_samples/) | MongoDB sample databases — the seven Atlas samples, as relational tables | `mongodb_samples` | static |
| [movebank](movebank/) | Movebank animal tracking — where individual animals actually went | `movebank_events`, `movebank_studies` | cron `0 4 20 * *` |
| [movielens](movielens/) | movielens — every MovieLens release, 122 million ratings | `movielens_genome_scores`, `movielens_genome_tags`, `movielens_links`, `movielens_movies`, `movielens_ratings`, `movielens_tags`, `movielens_trailers`, `movielens_users` | static |
| [msha](msha/) | MSHA — every US mine, inspection, violation, penalty, accident and dust sample since 2000 | `msha_accidents`, `msha_address_of_record`, `msha_area_samples`, `msha_assessed_violations`, `msha_civil_penalty_dockets`, `msha_coal_dust_samples`, `msha_conferences`, `msha_contested_violations`, `msha_contractor_prod_quarterly`, `msha_contractor_prod_yearly`, `msha_controller_operator_history`, `msha_files`, `msha_inspections`, `msha_mines`, `msha_mines_prod_quarterly`, `msha_mines_prod_yearly`, `msha_noise_samples`, `msha_orders_107a`, `msha_personal_health_samples`, `msha_quartz_samples`, `msha_violations` | cron `30 14 * * 6` |
| [mta](mta/) | MTA — New York's subway, buses, commuter rail, bridges and tunnels | `mta_bridge_tunnel_crossings`, `mta_bridge_tunnel_hourly_traffic`, `mta_bridge_tunnel_reconciled_crossings`, `mta_bus_hourly_ridership`, `mta_bus_routes`, `mta_bus_schedules`, `mta_bus_segment_speeds`, `mta_bus_stop_ridership`, `mta_bus_stops`, `mta_congestion_zone_entries`, `mta_customer_feedback`, `mta_daily_ridership`, `mta_lirr_occupancy`, `mta_monthly_ridership`, `mta_rail_stations`, `mta_railroad_ticket_sales`, `mta_service_alerts`, `mta_sources`, `mta_subway_hourly_ridership`, `mta_subway_od_ridership`, `mta_subway_schedules`, `mta_subway_station_complexes`, `mta_subway_station_monthly_ridership`, `mta_subway_stations`, `mta_subway_turnstiles`, `mta_units` | cron `15 8 * * *` |
| [musicbrainz](musicbrainz/) | MusicBrainz — the open music encyclopaedia: artists, releases, pressings and tracks | `musicbrainz_area`, `musicbrainz_area_type`, `musicbrainz_artist`, `musicbrainz_artist_alias`, `musicbrainz_artist_credit`, `musicbrainz_artist_credit_name`, `musicbrainz_artist_tag`, `musicbrainz_artist_type`, `musicbrainz_gender`, `musicbrainz_l_artist_artist`, `musicbrainz_l_artist_release_group`, `musicbrainz_l_recording_work`, `musicbrainz_label`, `musicbrainz_label_tag`, `musicbrainz_label_type`, `musicbrainz_language`, `musicbrainz_link`, `musicbrainz_link_type`, `musicbrainz_medium`, `musicbrainz_medium_format`, `musicbrainz_recording`, `musicbrainz_recording_tag`, `musicbrainz_release`, `musicbrainz_release_country`, `musicbrainz_release_group`, `musicbrainz_release_group_primary_type`, `musicbrainz_release_group_secondary_type`, `musicbrainz_release_group_secondary_type_join`, `musicbrainz_release_group_tag`, `musicbrainz_release_label`, `musicbrainz_release_packaging`, `musicbrainz_release_status`, `musicbrainz_release_unknown_country`, `musicbrainz_script`, `musicbrainz_tag`, `musicbrainz_track`, `musicbrainz_work`, `musicbrainz_work_type` | cron `0 6 * * 4` |
| [mylnikov](mylnikov/) | Mylnikov Geo-Location — the Wi-Fi and cell-tower positions a device without GPS uses | `mylnikov_cells`, `mylnikov_wifi` | static |
| [nadac](nadac/) | nadac — what US pharmacies pay for every drug, every week since 2013 | `nadac`, `nadac_files` | cron `40 16 * * *` |
| [nara](nara/) | United States National Archives catalogue — what is in the boxes, not the boxes | `nara_descriptions`, `nara_prefixes` | cron `0 5 15 * *` |
| [nasa_firms](nasa_firms/) | NASA FIRMS active fires — every thermal anomaly VIIRS detects, worldwide | `firms` | cron `0 11 * * 0` |
| [natural_earth](natural_earth/) | Natural Earth — public-domain map data at three scales | `natural_earth`, `natural_earth_layers` | static |
| [ncbi_genomes](ncbi_genomes/) | NCBI genomes — every assembly NCBI holds, who submitted it and how good it is | `ncbi_ani`, `ncbi_assemblies`, `ncbi_checkm`, `ncbi_fcs`, `ncbi_species_genome_size`, `ncbi_taxonomy` | cron `40 5 * * *` |
| [ncbi_virus](ncbi_virus/) | NCBI Virus — every viral sequence in GenBank and RefSeq, with the bases | `ncbi_virus`, `ncbi_virus_snapshots` | cron `0 3 * * 6` |
| [ndbc_buoys](ndbc_buoys/) | NOAA buoys — meteorological observations from moored buoys and coastal stations | `ndbc_observations`, `ndbc_stations` | cron `0 8 * * 2` |
| [neso](neso/) | NESO — Great Britain's grid, half hour by half hour since 2001 | `neso_demand`, `neso_generation_mix`, `neso_loaded` | cron `50 7 * * *` |
| [nflverse](nflverse/) | nflverse — every NFL play since 1999, with expected points added | `nflverse_plays` | cron `0 9 * * 3` |
| [noaa](noaa/) | NOAA GHCN-Daily — daily weather from 120 thousand land stations worldwide | `noaa`, `noaa_ski_resorts`, `noaa_stations` | cron `0 5 * * *` |
| [noaa_ghcnh](noaa_ghcnh/) | NOAA GHCNh: global hourly weather observations | `ghcnh`, `ghcnh_years` | cron `0 4 * * *` |
| [noaa_gml](noaa_gml/) | NOAA GML — the Keeling curve and the global greenhouse-gas record | `noaa_gml_annual`, `noaa_gml_daily`, `noaa_gml_files`, `noaa_gml_monthly`, `noaa_gml_weekly` | cron `25 15 * * *` |
| [noaa_isd](noaa_isd/) | NOAA ISD: Integrated Surface Database archive (1901-2025) | `isd`, `isd_stations` | static |
| [nomad](nomad/) | nomad — every public entry in the NOMAD materials-science repository, 19.4 million calculations | `nomad_entries` | cron `0 2 3 * *` |
| [npm](npm/) | npm — every line of every package | `npm_files`, `npm_lines`, `npm_packages` | cron `0 1 10 * *` |
| [nppes](nppes/) | nppes — every US health care provider, from the NPI registry | `nppes_endpoints`, `nppes_files`, `nppes_other_names`, `nppes_practice_locations`, `nppes_providers` | cron `20 14 * * *` |
| [nyc_taxi](nyc_taxi/) | New York City taxi trips — every yellow, green and for-hire trip the city publishes | `nyc_taxi_fhvhv`, `nyc_taxi_green`, `nyc_taxi_trips`, `nyc_taxi_yellow`, `nyc_taxi_zones` | cron `0 8 * * *` |
| [nypd_complaints](nypd_complaints/) | NYPD complaint data — every reported crime in New York City since 2006 | `nypd_complaints` | cron `0 6 * * 1` |
| [oeis](oeis/) | OEIS — the Online Encyclopedia of Integer Sequences | `oeis`, `oeis_bfiles`, `oeis_bfiles_loaded`, `oeis_keywords`, `oeis_sequences` | cron `30 6 * * *` |
| [omat24](omat24/) | omat24 — 112 million DFT calculations on inorganic crystals (Meta Open Materials 2024) | `omat24`, `omat24_archives` | cron `30 5 3 * *` |
| [omdb](omdb/) | OMDB — the Openmusic Database: 154 million songs, 31 million albums, 5.8 million artists | `omdb_album_relation`, `omdb_albums`, `omdb_artist_album`, `omdb_artist_track`, `omdb_artists`, `omdb_features_track`, `omdb_playbacks`, `omdb_tracks` | static |
| [one_billion_row_challenge](one_billion_row_challenge/) | The One Billion Row Challenge — a billion temperatures from 413 weather stations | `one_billion_row_challenge`, `one_billion_row_challenge_stations` | static |
| [one_trillion_row_challenge](one_trillion_row_challenge/) | The One Trillion Row Challenge — a trillion temperature readings from 413 weather stations | `one_trillion_row_challenge`, `one_trillion_row_challenge_stations` | static |
| [ontime](ontime/) | OnTime: US airline on-time performance | `ontime` | cron `0 2 * * *` |
| [ookla](ookla/) | Ookla Speedtest open data — every result since 2019, aggregated into map tiles | `ookla_files`, `ookla_performance` | cron `0 9 20 1,4,7,10 *` |
| [ooni](ooni/) | ooni — internet censorship, measured by volunteers in 200 countries since 2012 | `ooni_daily_counts`, `ooni_fastpath`, `ooni_loads`, `ooni_raw_index`, `ooni_test_lists` | cron `40 4 * * *` |
| [open_catalyst](open_catalyst/) | open_catalyst — every labelled DFT frame of OC20, OC22 and ODAC23 | `open_catalyst_archives`, `open_catalyst_frames`, `open_catalyst_oc22_splits`, `open_catalyst_systems` | cron `45 5 4 * *` |
| [open_policing](open_policing/) | open_policing — 230 million US police stops, standardised | `open_policing_files`, `open_policing_stops` | static |
| [open_prices](open_prices/) | open_prices — grocery prices read off receipts and shelf tags, by barcode | `open_prices`, `open_prices_snapshots` | cron `50 10 * * *` |
| [open_targets](open_targets/) | Open Targets Platform — the evidence linking genes to diseases | `ot_association_by_datasource_direct`, `ot_association_by_datasource_indirect`, `ot_association_by_datatype_direct`, `ot_association_by_datatype_indirect`, `ot_association_overall_direct`, `ot_association_overall_indirect`, `ot_baseline_expression`, `ot_biosample`, `ot_chemical_probe`, `ot_clinical_indication`, `ot_clinical_report`, `ot_clinical_target`, `ot_colocalisation`, `ot_credible_set`, `ot_disease`, `ot_disease_hpo`, `ot_disease_phenotype`, `ot_drug_mechanism_of_action`, `ot_drug_molecule`, `ot_drug_warning`, `ot_enhancer_to_gene`, `ot_evidence_cancer_biomarkers`, `ot_evidence_clingen`, `ot_evidence_clinical_precedence`, `ot_evidence_crispr`, `ot_evidence_crispr_screen`, `ot_evidence_europepmc`, `ot_evidence_eva`, `ot_evidence_eva_somatic`, `ot_evidence_expression_atlas`, `ot_evidence_gene2phenotype`, `ot_evidence_gene_burden`, `ot_evidence_genomics_england`, `ot_evidence_gwas_credible_sets`, `ot_evidence_impc`, `ot_evidence_intogen`, `ot_evidence_orphanet`, `ot_evidence_reactome`, `ot_evidence_uniprot_literature`, `ot_evidence_uniprot_variants`, `ot_go`, `ot_homology`, `ot_interaction`, `ot_interaction_evidence`, `ot_l2g_prediction`, `ot_literature_entity_lut`, `ot_literature_vector`, `ot_mouse_phenotype`, `ot_openfda_significant_adverse_drug_reactions`, `ot_pharmacogenomics`, `ot_reactome`, `ot_releases`, `ot_so`, `ot_study`, `ot_target`, `ot_target_essentiality`, `ot_target_prioritisation`, `ot_target_safety_event`, `ot_target_tractability`, `ot_transcript`, `ot_variant` | static |
| [openalex](openalex/) | OpenAlex — the scholarly record as a graph | `openalex_abstracts`, `openalex_authors`, `openalex_authorships`, `openalex_files`, `openalex_funders`, `openalex_institutions`, `openalex_publishers`, `openalex_references`, `openalex_sources`, `openalex_topics`, `openalex_works` | cron `30 5 * * 2` |
| [openaq](openaq/) | openaq — the world's air quality, hour by hour, since 2015 | `openaq_files`, `openaq_licenses`, `openaq_locations`, `openaq_measurements` | cron `30 9 * * *` |
| [openfoodfacts](openfoodfacts/) | Open Food Facts — every food product in the open database | `openfoodfacts_products`, `openfoodfacts_snapshots` | cron `30 9 * * *` |
| [openfoodfacts_images](openfoodfacts_images/) | Open Food Facts images — every product photo, with its OCR | `openfoodfacts_images`, `openfoodfacts_images_index` | cron `15 12 * * *` |
| [openintel](openintel/) | OpenINTEL — the same DNS questions asked of the whole namespace, every day since 2016 | `openintel_as_top_lists`, `openintel_cctld_domains`, `openintel_fdns`, `openintel_loads`, `openintel_prefix_top_lists`, `openintel_rir_rdns`, `openintel_rir_whois` | cron `40 5 * * *` |
| [openlibrary](openlibrary/) | Open Library — every edition, work and author in the open catalogue of books | `openlibrary_authors`, `openlibrary_covers`, `openlibrary_deletes`, `openlibrary_editions`, `openlibrary_lists`, `openlibrary_other`, `openlibrary_ratings`, `openlibrary_reading_log`, `openlibrary_redirects`, `openlibrary_snapshots`, `openlibrary_wikidata`, `openlibrary_works` | cron `20 7 * * *` |
| [opensanctions](opensanctions/) | opensanctions — sanctions, politically exposed persons and watchlists, merged | `opensanctions_builds`, `opensanctions_datasets`, `opensanctions_entities`, `opensanctions_statements` | cron `0 4 * * *` |
| [opsd](opsd/) | Open Power System Data — European electricity, hourly | `opsd`, `opsd_columns` | cron `40 4 * * 3` |
| [oqmd](oqmd/) | OQMD — the Open Quantum Materials Database, loaded from its MySQL dump without MySQL | `oqmd`, `oqmd_atoms`, `oqmd_calculations`, `oqmd_compositions`, `oqmd_elements`, `oqmd_entries`, `oqmd_entries_meta_data`, `oqmd_expt_formation_energies`, `oqmd_formation_energies`, `oqmd_hubbards`, `oqmd_journals`, `oqmd_loads`, `oqmd_meta_data`, `oqmd_prototypes`, `oqmd_publications`, `oqmd_reference_energies`, `oqmd_spacegroups`, `oqmd_structures` | cron `0 6 5 * *` |
| [osm](osm/) | OpenStreetMap nodes — all 10.7 billion of them, with tags, authors and timestamps | `osm_nodes`, `osm_nodes_history`, `osm_nodes_sample10`, `osm_nodes_sample100`, `osm_replication` | cron `30 3 * * *` |
| [overture](overture/) | Overture Maps buildings — the centroid of every building footprint on Earth | `overture_buildings`, `overture_buildings_sample10` | cron `0 9 * * 4` |
| [pan_ukb](pan_ukb/) | Pan-UK Biobank — GWAS of 7,221 traits across six ancestry groups | `pan_ukb_files`, `pan_ukb_phenotypes`, `pan_ukb_sumstats` | static |
| [pathogen_detection](pathogen_detection/) | NCBI Pathogen Detection — 3 million sequenced pathogen isolates and their resistance genes | `pathogen_clusters`, `pathogen_isolates`, `pathogen_snapshots` | cron `0 14 * * 1,4` |
| [payer_prices](payer_prices/) | payer_prices — what US health insurers have agreed to pay, starting with the map of it | `payer_prices_files`, `payer_prices_indexes`, `payer_prices_items`, `payer_prices_plans`, `payer_prices_providers`, `payer_prices_rate_files`, `payer_prices_rates`, `payer_prices_toc` | cron `30 6 * * *` |
| [pdb](pdb/) | Protein Data Bank — every experimentally determined 3D structure | `pdb_chains`, `pdb_entries` | cron `0 6 * * 0` |
| [peeringdb](peeringdb/) | PeeringDB — the address book the interconnection economy runs on | `peeringdb_campuses`, `peeringdb_carrier_facilities`, `peeringdb_carriers`, `peeringdb_facilities`, `peeringdb_files`, `peeringdb_ix_facilities`, `peeringdb_ix_prefixes`, `peeringdb_ixlans`, `peeringdb_ixps`, `peeringdb_net_facilities`, `peeringdb_net_ixlans`, `peeringdb_networks`, `peeringdb_organizations` | cron `35 10 * * *` |
| [phenocam](phenocam/) | phenocam — 116 million images from 1,170 fixed cameras, the pictures in the table | `phenocam_cameras`, `phenocam_daily_counts`, `phenocam_images` | cron `40 7 * * *` |
| [plateau](plateau/) | PLATEAU — 29 million Japanese buildings from the government's 3D city models, with height, use, age and flood risk | `plateau_building_data_quality`, `plateau_building_details`, `plateau_building_risks`, `plateau_buildings`, `plateau_datasets`, `plateau_large_customer_facilities` | cron `25 4 * * 3` |
| [podcastindex](podcastindex/) | Podcast Index — every podcast feed there is | `podcastindex_snapshots`, `podcasts` | cron `40 5 * * *` |
| [pplive](pplive/) | PPLive, 2007: a day of a peer-to-peer TV overlay | `pplive_partners`, `pplive_snapshots` | static |
| [pubchem](pubchem/) | PubChem — the whole of open chemistry, 125 million compounds and what is known about them | `pubchem_assays`, `pubchem_bioactivity`, `pubchem_compounds`, `pubchem_files`, `pubchem_patents`, `pubchem_references`, `pubchem_substances`, `pubchem_synonyms` | cron `15 5 * * 3` |
| [pubmed](pubmed/) | PubMed — every citation in the biomedical literature, with its MeSH headings and references | `pubmed`, `pubmed_files`, `pubmed_references` | cron `40 6 * * *` |
| [pwned_passwords](pwned_passwords/) | Pwned passwords — the SHA-1 of every password seen in a breach, and how often | `pwned_passwords` | cron `0 2 5 * *` |
| [pypi](pypi/) | PyPI — every line of every Python source distribution | `pypi_files`, `pypi_lines`, `pypi_projects` | cron `0 2 3 * *` |
| [radio_browser](radio_browser/) | radio_browser — the Radio Browser directory of ~54,000 internet radio stations, snapshotted daily, with its clicks, checks and edits | `radio_browser_backups`, `radio_browser_changes`, `radio_browser_checks`, `radio_browser_clicks`, `radio_browser_loads`, `radio_browser_stations` | cron `23 */6 * * *` |
| [rbn](rbn/) | Reverse Beacon Network — who was on the air, heard by whom, since 2009 | `rbn_files`, `rbn_spots` | cron `50 6 * * *` |
| [reactome](reactome/) | Reactome — curated biological pathways and who takes part in them | `reactome_hierarchy`, `reactome_mappings`, `reactome_pathways` | cron `0 9 * * 3` |
| [redset](redset/) | Redset — Amazon Redshift query metadata | `redset_queries` | static |
| [refseq](refseq/) | RefSeq — NCBI's reference genomes, transcripts and proteins, parsed | `refseq_files`, `refseq_genomic`, `refseq_protein`, `refseq_rna` | static |
| [relaion_5b](relaion_5b/) | Re-LAION-5B — 5.3 billion image URLs and captions, LAION-5B with the unsafe links removed | `relaion_5b`, `relaion_5b_files` | static |
| [repology](repology/) | Repology — every package in 670 repositories, and which of them are out of date | `repology_links`, `repology_maintainers`, `repology_packages`, `repology_problems`, `repology_project_cpe`, `repology_project_events`, `repology_project_releases`, `repology_projects`, `repology_repo_versions`, `repology_repositories`, `repology_repository_history`, `repology_snapshot`, `repology_statistics_history`, `repology_version_events`, `repology_vulnerable_cpes` | cron `30 6 * * *` |
| [retrosheet](retrosheet/) | Baseball — the play-by-play record of the major leagues, reconstructed by Retrosheet | `retrosheet_ejections`, `retrosheet_games`, `retrosheet_parks`, `retrosheet_people`, `retrosheet_plays`, `retrosheet_teams` | cron `0 6 3 * *` |
| [reversedns](reversedns/) | Reverse DNS — a PTR record for every named address on the IPv4 Internet | `reversedns` | static |
| [ripe_atlas](ripe_atlas/) | RIPE Atlas — the largest active measurement network, some 13,000 probes | `atlas_anchor_measurements`, `atlas_anchors`, `atlas_connections`, `atlas_files`, `atlas_measurements`, `atlas_probes` | cron `10 11 * * *` |
| [rir_delegations](rir_delegations/) | RIR delegated statistics — who holds every IP block and AS number, daily since 2003 | `rir_delegation_files`, `rir_delegations` | cron `40 7 * * *` |
| [rnacentral](rnacentral/) | RNAcentral — every non-coding RNA sequence, from 59 expert databases | `rnacentral_releases`, `rnacentral_sequences`, `rnacentral_xrefs` | cron `0 3 * * 3` |
| [rpki](rpki/) | RPKI — which AS may originate which prefix, cryptographically, daily since 2015 | `rpki_files`, `rpki_roas` | cron `50 8 * * *` |
| [rubygems](rubygems/) | RubyGems — every line of every gem | `rubygems_files`, `rubygems_gems`, `rubygems_lines` | cron `30 5 * * 5` |
| [rum_archive](rum_archive/) | RUM Archive — what real browsers on real networks experienced, aggregated daily | `rum_archive_days`, `rum_archive_page_loads`, `rum_archive_resources` | cron `20 6 * * *` |
| [satellite_scenes](satellite_scenes/) | Satellite scenes — every Sentinel-2, Landsat and Sentinel-1 image of Earth, as a catalog | `satellite_scenes_files`, `satellite_scenes_landsat_c2_l2`, `satellite_scenes_sentinel1_grd`, `satellite_scenes_sentinel1_rtc`, `satellite_scenes_sentinel2_l2a` | cron `30 6 * * 2` |
| [sec_edgar](sec_edgar/) | sec_edgar — every SEC filing since 1993, insider trades, institutional holdings, private placements | `sec_edgar_13f_coverpages`, `sec_edgar_13f_holdings`, `sec_edgar_13f_other_managers`, `sec_edgar_13f_other_managers2`, `sec_edgar_13f_signatures`, `sec_edgar_13f_submissions`, `sec_edgar_13f_summary_pages`, `sec_edgar_companies`, `sec_edgar_filing_details`, `sec_edgar_filings`, `sec_edgar_formd_issuers`, `sec_edgar_formd_offerings`, `sec_edgar_formd_recipients`, `sec_edgar_formd_related_persons`, `sec_edgar_formd_signatures`, `sec_edgar_formd_submissions`, `sec_edgar_index_files`, `sec_edgar_insider_deriv_holdings`, `sec_edgar_insider_deriv_trans`, `sec_edgar_insider_footnotes`, `sec_edgar_insider_nonderiv_holdings`, `sec_edgar_insider_nonderiv_trans`, `sec_edgar_insider_owners`, `sec_edgar_insider_signatures`, `sec_edgar_insider_submissions`, `sec_edgar_units` | cron `30 8 * * *` |
| [sec_financials](sec_financials/) | SEC Financial Statement Data Sets — every number in every US public company's filings | `sec_financials`, `sec_financials_presentation`, `sec_financials_quarters`, `sec_financials_submissions`, `sec_financials_tags` | cron `10 7 * * 2` |
| [segclr](segclr/) | SegCLR — what every bit of a brain looks like, as vectors | `segclr_files`, `segclr_h01`, `segclr_minnie65_v343`, `segclr_minnie65_v943` | static |
| [senate_lda](senate_lda/) | senate_lda — every federal lobbying filing since 1999 | `senate_lda_activities`, `senate_lda_activity_lobbyists`, `senate_lda_affiliated_organizations`, `senate_lda_contribution_items`, `senate_lda_contributions`, `senate_lda_conviction_disclosures`, `senate_lda_filings`, `senate_lda_foreign_entities`, `senate_lda_units` | cron `30 7 * * *` |
| [sfpd_incidents](sfpd_incidents/) | SFPD incidents — San Francisco police reports, 2003 to now | `sfpd_incidents` | cron `0 9 * * *` |
| [site](site/) | site — the website, served by ClickHouse itself | `site_datasets`, `site_queries`, `site_tables` | static |
| [small_graphs](small_graphs/) | Small graphs — every graph on up to eleven vertices, all 1,031,291,298 of them | `small_graph_counts`, `small_graph_files`, `small_graphs` | static |
| [snowset](snowset/) | Snowset — Snowflake query statistics | `snowset_queries`, `snowset_query_seconds` | static |
| [soccer](soccer/) | Soccer match events — open event data for professional football matches | `soccer_competitions`, `soccer_events`, `soccer_matches`, `soccer_players`, `soccer_tags`, `soccer_teams` | cron `0 6 1 * *` |
| [somafm](somafm/) | SomaFM — nine days of playlists, every channel | `somafm_channels`, `somafm_plays` | static |
| [spot_prices](spot_prices/) | Spot instance prices — what a discarded server-hour cost on AWS, Azure and GCP since 2014 | `spot_placement_scores`, `spot_prices`, `spot_prices_sources` | cron `*/5 * * * *` |
| [sra](sra/) | Sequence Read Archive — what the world has sequenced | `sra_accessions`, `sra_runs`, `sra_snapshots` | cron `0 10 * * *` |
| [ssb_sf1](ssb_sf1/) | Star Schema Benchmark at scale factor 1 | `ssb_sf1_customer`, `ssb_sf1_date`, `ssb_sf1_lineorder`, `ssb_sf1_lineorder_flat`, `ssb_sf1_part`, `ssb_sf1_supplier` | static |
| [ssb_sf10](ssb_sf10/) | Star Schema Benchmark at scale factor 10 | `ssb_sf10_customer`, `ssb_sf10_date`, `ssb_sf10_lineorder`, `ssb_sf10_lineorder_flat`, `ssb_sf10_part`, `ssb_sf10_supplier` | static |
| [ssb_sf100](ssb_sf100/) | Star Schema Benchmark at scale factor 100 | `ssb_sf100_customer`, `ssb_sf100_date`, `ssb_sf100_lineorder`, `ssb_sf100_lineorder_flat`, `ssb_sf100_part`, `ssb_sf100_supplier` | static |
| [ssb_sf1000](ssb_sf1000/) | Star Schema Benchmark at scale factor 1000 | `ssb_sf1000_customer`, `ssb_sf1000_date`, `ssb_sf1000_lineorder`, `ssb_sf1000_lineorder_flat`, `ssb_sf1000_part`, `ssb_sf1000_supplier` | static |
| [stackoverflow](stackoverflow/) | Stack Overflow — every post, user, vote, comment and badge from the data dump | `stackoverflow_badges`, `stackoverflow_comments`, `stackoverflow_posthistory`, `stackoverflow_postlinks`, `stackoverflow_posts`, `stackoverflow_users`, `stackoverflow_votes` | cron `0 3 1 * *` |
| [stocks](stocks/) | Stock market data — two collections of US prices gathered by Andy Pavlo | `stocks_daily`, `stocks_intraday`, `stocks_intraday_symbols`, `stocks_listings`, `stocks_symbols` | static |
| [string](string/) | STRING — protein association networks for 12,535 organisms | `string_aliases`, `string_files`, `string_links`, `string_physical_links`, `string_proteins`, `string_sequences`, `string_species` | static |
| [svhn](svhn/) | svhn — 630,420 house-number digits from Street View, pixels included | `svhn` | static |
| [tennis](tennis/) | Tennis — every professional match on record: ATP since 1967, WTA since 1990 | `tennis_matches`, `tennis_players`, `tennis_rankings` | cron `20 6 * * *` |
| [textbench](textbench/) | TextBench — fifty billion log lines, full-text indexed | `textbench`, `textbench_files` | static |
| [textusenet](textusenet/) | textusenet — a news spool of the text hierarchies | `textusenet_articles`, `textusenet_groups` | static |
| [third_eye](third_eye/) | third_eye — TV news chyrons from BBC News, CNN, Fox News and MSNBC, read by OCR once a second since 2017 | `third_eye_chyrons`, `third_eye_files`, `third_eye_toots` | cron `30 7 * * *` |
| [thousand_genomes](thousand_genomes/) | 1000 Genomes — 3,202 human genomes at 30x, every genotype | `thousand_genomes_files`, `thousand_genomes_samples`, `thousand_genomes_variants` | static |
| [three_body](three_body/) | Three-body — every known periodic solution, and all of them integrated | `three_body_files`, `three_body_orbits`, `three_body_pictures`, `three_body_trajectories` | static |
| [tinystories](tinystories/) | TinyStories — two million children's stories written to a vocabulary list | `tinystories`, `tinystories_v2` | static |
| [tor_metrics](tor_metrics/) | tor_metrics — every Tor relay, every hour, since 2007 | `tor_archives`, `tor_consensus_entries`, `tor_consensuses`, `tor_exit_lists`, `tor_server_descriptors` | cron `20 9 * * *` |
| [tpcds_sf1](tpcds_sf1/) | TPC-DS, scale factor 1 — the decision-support benchmark: 24 tables, 99 queries | `tpcds_sf1_call_center`, `tpcds_sf1_catalog_page`, `tpcds_sf1_catalog_returns`, `tpcds_sf1_catalog_sales`, `tpcds_sf1_customer`, `tpcds_sf1_customer_address`, `tpcds_sf1_customer_demographics`, `tpcds_sf1_date_dim`, `tpcds_sf1_household_demographics`, `tpcds_sf1_income_band`, `tpcds_sf1_inventory`, `tpcds_sf1_item`, `tpcds_sf1_promotion`, `tpcds_sf1_reason`, `tpcds_sf1_ship_mode`, `tpcds_sf1_store`, `tpcds_sf1_store_returns`, `tpcds_sf1_store_sales`, `tpcds_sf1_time_dim`, `tpcds_sf1_warehouse`, `tpcds_sf1_web_page`, `tpcds_sf1_web_returns`, `tpcds_sf1_web_sales`, `tpcds_sf1_web_site` | static |
| [tpcds_sf10](tpcds_sf10/) | TPC-DS, scale factor 10 — the decision-support benchmark: 24 tables, 99 queries | `tpcds_sf10_call_center`, `tpcds_sf10_catalog_page`, `tpcds_sf10_catalog_returns`, `tpcds_sf10_catalog_sales`, `tpcds_sf10_customer`, `tpcds_sf10_customer_address`, `tpcds_sf10_customer_demographics`, `tpcds_sf10_date_dim`, `tpcds_sf10_household_demographics`, `tpcds_sf10_income_band`, `tpcds_sf10_inventory`, `tpcds_sf10_item`, `tpcds_sf10_promotion`, `tpcds_sf10_reason`, `tpcds_sf10_ship_mode`, `tpcds_sf10_store`, `tpcds_sf10_store_returns`, `tpcds_sf10_store_sales`, `tpcds_sf10_time_dim`, `tpcds_sf10_warehouse`, `tpcds_sf10_web_page`, `tpcds_sf10_web_returns`, `tpcds_sf10_web_sales`, `tpcds_sf10_web_site` | static |
| [tpcds_sf100](tpcds_sf100/) | TPC-DS, scale factor 100 — the decision-support benchmark: 24 tables, 99 queries | `tpcds_sf100_call_center`, `tpcds_sf100_catalog_page`, `tpcds_sf100_catalog_returns`, `tpcds_sf100_catalog_sales`, `tpcds_sf100_customer`, `tpcds_sf100_customer_address`, `tpcds_sf100_customer_demographics`, `tpcds_sf100_date_dim`, `tpcds_sf100_household_demographics`, `tpcds_sf100_income_band`, `tpcds_sf100_inventory`, `tpcds_sf100_item`, `tpcds_sf100_promotion`, `tpcds_sf100_reason`, `tpcds_sf100_ship_mode`, `tpcds_sf100_store`, `tpcds_sf100_store_returns`, `tpcds_sf100_store_sales`, `tpcds_sf100_time_dim`, `tpcds_sf100_warehouse`, `tpcds_sf100_web_page`, `tpcds_sf100_web_returns`, `tpcds_sf100_web_sales`, `tpcds_sf100_web_site` | static |
| [tpch_sf1](tpch_sf1/) | TPC-H, scale factor 1 — the classic decision-support benchmark, 8 tables and 22 queries | `tpch_sf1_customer`, `tpch_sf1_lineitem`, `tpch_sf1_nation`, `tpch_sf1_orders`, `tpch_sf1_part`, `tpch_sf1_partsupp`, `tpch_sf1_region`, `tpch_sf1_supplier` | static |
| [tpch_sf10](tpch_sf10/) | TPC-H, scale factor 10 — the classic decision-support benchmark, 8 tables and 22 queries | `tpch_sf10_customer`, `tpch_sf10_lineitem`, `tpch_sf10_nation`, `tpch_sf10_orders`, `tpch_sf10_part`, `tpch_sf10_partsupp`, `tpch_sf10_region`, `tpch_sf10_supplier` | static |
| [tpch_sf100](tpch_sf100/) | TPC-H, scale factor 100 — the classic decision-support benchmark, 8 tables and 22 queries | `tpch_sf100_customer`, `tpch_sf100_lineitem`, `tpch_sf100_nation`, `tpch_sf100_orders`, `tpch_sf100_part`, `tpch_sf100_partsupp`, `tpch_sf100_region`, `tpch_sf100_supplier` | static |
| [tranco](tranco/) | Tranco top sites ranking — a research-grade ranking of the million most popular websites | `tranco` | cron `30 * * * *` |
| [tvmaze](tvmaze/) | TVmaze — the TV database: shows, episodes, cast, crew, seasons and alternate titles | `tvmaze_akas`, `tvmaze_builds`, `tvmaze_cast`, `tvmaze_crew`, `tvmaze_episodes`, `tvmaze_networks`, `tvmaze_people`, `tvmaze_seasons`, `tvmaze_show_json`, `tvmaze_shows` | cron `20 5 * * *` |
| [tw_weather](tw_weather/) | Taiwan historical weather — 132 million hourly and daily observations | `tw_weather` | static |
| [twitter_mpi](twitter_mpi/) | Twitter (MPI) — a two-billion-edge follower graph, with the answers in the box | `twitter_mpi_edges`, `twitter_mpi_reference`, `twitter_mpi_vertices` | static |
| [ucdp](ucdp/) | ucdp — every recorded event of organised violence since 1989, and every armed conflict since 1946 | `ucdp_actors`, `ucdp_battle_deaths`, `ucdp_battle_deaths_conflict`, `ucdp_conflicts`, `ucdp_dyads`, `ucdp_files`, `ucdp_ged`, `ucdp_ged_candidate`, `ucdp_nonstate`, `ucdp_onesided` | cron `0 6 * * 1` |
| [uci](uci/) | uci — the UCI Machine Learning Repository: its catalogue and twenty classics | `uci_abalone`, `uci_adult`, `uci_auto_mpg`, `uci_bank_marketing`, `uci_bank_marketing_additional`, `uci_breast_cancer_wisconsin`, `uci_car_evaluation`, `uci_covertype`, `uci_datasets`, `uci_heart_disease`, `uci_higgs`, `uci_iris`, `uci_kddcup99`, `uci_letter_recognition`, `uci_mushroom`, `uci_optical_handwriting`, `uci_pen_handwriting`, `uci_poker_hand`, `uci_spambase`, `uci_susy`, `uci_wine`, `uci_wine_quality` | static |
| [uk_postcodes](uk_postcodes/) | UK postcodes — the ONS Postcode Directory | `uk_postcodes` | cron `15 5 8 * *` |
| [uk_price_paid](uk_price_paid/) | UK property prices — every residential sale in England and Wales since 1995 | `uk_price_paid` | cron `0 4 * * 2` |
| [uniprot](uniprot/) | UniProt — every known protein sequence, with what is known about it | `uniprot_idmapping`, `uniprot_proteins`, `uniprot_releases`, `uniref_clusters` | cron `0 2 * * 0` |
| [us_wind_turbines](us_wind_turbines/) | US wind turbines — every utility-scale turbine in the United States | `us_wind_turbines` | cron `30 5 12 * *` |
| [usa_structures](usa_structures/) | usa_structures — every building in America over 450 square feet | `usa_structures` | static |
| [usaspending](usaspending/) | usaspending — every federal contract and grant transaction since fiscal year 2001 | `usaspending_assistance`, `usaspending_contracts`, `usaspending_files` | cron `20 9 * * *` |
| [usenet](usenet/) | Usenet — the first decade, 1982–1991 | `usenet_articles`, `usenet_tapes` | static |
| [usgs_earthquakes](usgs_earthquakes/) | USGS earthquakes — every located seismic event in the global catalog | `usgs_earthquakes` | cron `40 * * * *` |
| [usgs_minerals](usgs_minerals/) | USGS mineral statistics — a century of US mineral supply and demand, and world production by country | `usgs_minerals_files`, `usgs_minerals_series` | cron `35 6 9 * *` |
| [usgs_mrds](usgs_mrds/) | USGS mineral deposits — MRDS and every other deposit database on mrdata.usgs.gov | `usgs_mrdata_records`, `usgs_mrdata_sources`, `usgs_mrds` | cron `50 5 3 * *` |
| [uspto_patents](uspto_patents/) | uspto_patents — every US patent since 1976 and every published application since 2001 | `uspto_patents_assignment`, `uspto_patents_assignment_assignee`, `uspto_patents_assignment_assignor`, `uspto_patents_assignment_conveyance`, `uspto_patents_assignment_documentid`, `uspto_patents_assignment_documentid_admin`, `uspto_patents_builds`, `uspto_patents_files`, `uspto_patents_g_applicant_not_disambiguated`, `uspto_patents_g_application`, `uspto_patents_g_assignee_disambiguated`, `uspto_patents_g_assignee_not_disambiguated`, `uspto_patents_g_attorney_disambiguated`, `uspto_patents_g_attorney_not_disambiguated`, `uspto_patents_g_botanic`, `uspto_patents_g_brf_sum_text`, `uspto_patents_g_claims`, `uspto_patents_g_cpc_at_issue`, `uspto_patents_g_cpc_current`, `uspto_patents_g_cpc_title`, `uspto_patents_g_detail_desc_text`, `uspto_patents_g_draw_desc_text`, `uspto_patents_g_examiner_not_disambiguated`, `uspto_patents_g_figures`, `uspto_patents_g_foreign_citation`, `uspto_patents_g_foreign_priority`, `uspto_patents_g_gov_interest`, `uspto_patents_g_gov_interest_contracts`, `uspto_patents_g_gov_interest_org`, `uspto_patents_g_inventor_disambiguated`, `uspto_patents_g_inventor_not_disambiguated`, `uspto_patents_g_ipc_at_issue`, `uspto_patents_g_location_disambiguated`, `uspto_patents_g_location_not_disambiguated`, `uspto_patents_g_other_reference`, `uspto_patents_g_patent`, `uspto_patents_g_patent_abstract`, `uspto_patents_g_pct_data`, `uspto_patents_g_persistent_assignee`, `uspto_patents_g_persistent_inventor`, `uspto_patents_g_rel_app_text`, `uspto_patents_g_us_application_citation`, `uspto_patents_g_us_patent_citation`, `uspto_patents_g_us_rel_doc`, `uspto_patents_g_us_term_of_grant`, `uspto_patents_g_uspc_at_issue`, `uspto_patents_g_wipo_technology`, `uspto_patents_pg_applicant_not_disambiguated`, `uspto_patents_pg_assignee_disambiguated`, `uspto_patents_pg_assignee_not_disambiguated`, `uspto_patents_pg_brf_sum_text`, `uspto_patents_pg_claims`, `uspto_patents_pg_cpc_at_issue`, `uspto_patents_pg_cpc_current`, `uspto_patents_pg_cpc_title`, `uspto_patents_pg_detail_desc_text`, `uspto_patents_pg_draw_desc_text`, `uspto_patents_pg_foreign_priority`, `uspto_patents_pg_gov_interest`, `uspto_patents_pg_gov_interest_contracts`, `uspto_patents_pg_gov_interest_org`, `uspto_patents_pg_granted_pgpubs_crosswalk`, `uspto_patents_pg_inventor_disambiguated`, `uspto_patents_pg_inventor_not_disambiguated`, `uspto_patents_pg_ipc_at_issue`, `uspto_patents_pg_location_disambiguated`, `uspto_patents_pg_location_not_disambiguated`, `uspto_patents_pg_pct_data`, `uspto_patents_pg_persistent_assignee`, `uspto_patents_pg_persistent_inventor`, `uspto_patents_pg_published_application`, `uspto_patents_pg_published_application_abstract`, `uspto_patents_pg_rel_app_text`, `uspto_patents_pg_us_rel_doc`, `uspto_patents_pg_uspc_at_issue`, `uspto_patents_pg_wipo_technology` | cron `30 5 * * 1` |
| [vndb](vndb/) | VNDB — the visual novel database | `vndb_anime`, `vndb_chars`, `vndb_chars_alias`, `vndb_chars_names`, `vndb_chars_traits`, `vndb_chars_vns`, `vndb_docs`, `vndb_drm`, `vndb_engines`, `vndb_entry_meta`, `vndb_extlinks`, `vndb_image_votes`, `vndb_images`, `vndb_producers`, `vndb_producers_extlinks`, `vndb_producers_relations`, `vndb_quotes`, `vndb_releases`, `vndb_releases_drm`, `vndb_releases_extlinks`, `vndb_releases_images`, `vndb_releases_media`, `vndb_releases_platforms`, `vndb_releases_producers`, `vndb_releases_supersedes`, `vndb_releases_titles`, `vndb_releases_vn`, `vndb_rlists`, `vndb_snapshot`, `vndb_staff`, `vndb_staff_alias`, `vndb_staff_extlinks`, `vndb_tags`, `vndb_tags_parents`, `vndb_tags_vn`, `vndb_traits`, `vndb_traits_parents`, `vndb_ulist_labels`, `vndb_ulist_vns`, `vndb_users`, `vndb_vn`, `vndb_vn_anime`, `vndb_vn_editions`, `vndb_vn_extlinks`, `vndb_vn_image_votes`, `vndb_vn_length_votes`, `vndb_vn_relations`, `vndb_vn_screenshots`, `vndb_vn_seiyuu`, `vndb_vn_staff`, `vndb_vn_titles`, `vndb_votes`, `vndb_wikidata` | cron `40 9 * * *` |
| [wfp_food_prices](wfp_food_prices/) | wfp_food_prices — what food costs in the markets the World Food Programme watches | `wfp_food_prices`, `wfp_food_prices_commodities`, `wfp_food_prices_currencies`, `wfp_food_prices_files`, `wfp_food_prices_markets` | cron `20 13 * * *` |
| [wikidata](wikidata/) | Wikidata — 124 million things, 1.5 billion statements about them, and the sources | `wikidata_claims`, `wikidata_dumps`, `wikidata_entities`, `wikidata_qualifiers`, `wikidata_references`, `wikidata_sitelinks`, `wikidata_terms` | cron `0 2 * * 1` |
| [wikipedia](wikipedia/) | Wikipedia — every page of every language, including the ones readers never see | `wikipedia`, `wikipedia_files`, `wikipedia_namespaces` | cron `0 4 12 * *` |
| [wikipedia_edits](wikipedia_edits/) | Wikipedia recent changes — the live stream of every edit across all Wikimedia wikis | `wikipedia_edits` | continuous |
| [wikistat](wikistat/) | Wikipedia pageviews — hourly counts for every page since 2015, half a trillion rows | `wikistat`, `wikistat_pagecounts_old`, `wikistat_pagecounts_old_files` | cron `15 * * * *` |
| [world_bank_wdi](world_bank_wdi/) | World Development Indicators — the World Bank's cross-country panel | `world_bank_wdi`, `world_bank_wdi_countries`, `world_bank_wdi_notes`, `world_bank_wdi_series` | cron `40 5 * * 1` |
| [wspr](wspr/) | WSPR — eighteen years of measured radio propagation | `wspr_files`, `wspr_spots` | cron `20 6 * * *` |
| [youtube_dislikes](youtube_dislikes/) | YouTube dislikes — the counts the community saved before YouTube hid them in 2021 | `youtube` | static |
| [zcta](zcta/) | ZIP Code Tabulation Areas — the Census Bureau's map of American ZIP Codes | `zcta`, `zcta_files` | cron `0 6 7 * *` |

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
  data/monitoring/         the datasets.monitoring health table, and datasets.table_stats: when every table
                           last received rows, and its size, snapshotted hourly; datasets.dataset_stars: the
                           website's star counts, snapshotted daily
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
  record-stats.sh          records when every table last received rows, and its size, into datasets.table_stats
  record-stars.sh          copies the website's star counts from the private Cloud service into datasets.dataset_stars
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
and the datasets behind [adsb.exposed](https://adsb.exposed/) ([source](https://github.com/ClickHouse/adsb.exposed)). Licenses are
per dataset; see each README.

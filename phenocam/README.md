# phenocam — 116 million images from 1,170 fixed cameras, the pictures in the table

The [PhenoCam Network](https://phenocam.nau.edu) is a set of fixed cameras, most of them in North
America, pointed at forests, grassland, crops, tundra, wetland and desert. Each takes a picture
every 15 to 30 minutes, and the first have been doing it since 2000. The network exists to measure
phenology — when leaves come out, when they turn, when grass greens and browns — which is why the
cameras never move: the same view, every half hour, for up to a quarter of a century.

Every image the archive holds is here, the JPEG in the row, with the camera's settings file for
that exposure beside it.

- Source: [phenocam.nau.edu](https://phenocam.nau.edu/webcam/) — the archive, its API and its
  browse pages; and for 2000–2023, NASA's copy of the same archive,
  [PhenoCam Dataset v3.0: Digital Camera Imagery](https://doi.org/10.3334/ORNLDAAC/2364) at the
  ORNL DAAC
- License: **CC BY 4.0** ([fair use policy](https://phenocam.nau.edu/webcam/fairuse_statement/),
  updated 2026-03-03: "imagery and data from the PhenoCam archive are made publicly available,
  without restriction, following the CC BY 4.0 license"). The network asks that publications
  include its acknowledgement text and each site's own acknowledgement, which is in
  `phenocam_cameras.site_acknowledgements`.
- Size: about 116.5 million images (65.0 M RGB, 51.5 M infrared) and about 46 TB, 1999-12-31 to
  the present; the load takes weeks (see below)
- Updates: daily, at 07:40 UTC — the new images, and any late uploads to older days

## Tables

| Table | Rows | Description |
|---|---|---|
| `phenocam_images` | ~116.5 M | one image: site, time, RGB or infrared, frame size, the settings file, the JPEG |
| `phenocam_cameras` | 1,092 | one site the API lists: location, camera, vegetation type, climate, acknowledgement |
| `phenocam_daily_counts` | ~2.6 M | the archive's own count of images per site per day — what the load is checked against |

## Reading it

```sql
-- One image out, byte for byte.
SELECT image FROM datasets.phenocam_images
WHERE site = 'harvard' AND NOT infrared AND local_time >= '2021-10-15 12:00:00'
ORDER BY local_time LIMIT 1
INTO OUTFILE 'harvard.jpg' FORMAT RawBLOB
```

The sort key is `(site, infrared, local_time, file)`, so naming a site and a time reads one
granule of the image column, however large the table is. Everything except `image` is small, and
most questions — when, how many, how big, how exposed — never touch it.

**Time.** `local_time` is the wall clock the camera stamped into the file name, in the site's local
**standard** time all year: PhenoCam does not apply daylight saving, so solar noon sits near 12:00
in every season. It is stored as `DateTime('UTC')` only so that no server's time zone shifts the
digits. `time` (an alias) is the real instant, from the offset in the image's own settings file or,
failing that, the site's — and is NULL for the 84 sites the API no longer lists whose images
predate settings files.

**Infrared.** IR-capable cameras take a second exposure with the IR-cut filter removed, stored as
separate rows with `infrared` true. The pair usually shares a timestamp to the second, but not
always — `queries/06` pairs them with `ASOF JOIN`.

**Settings.** `meta` is the `.meta` file served beside each image, as a `Map(String, String)`:
exposure, gain, white balance, the overlay text, `datetime_original` and so on. `exposure` is
parsed out of it. Images from before the StarDot cameras came in have no settings file, and an
empty map.

**JPEG size is a signal.** A JPEG is as large as its picture is detailed, and a canopy in leaf has
far more detail than bare branches against the sky — so the median midday file size of a deciduous
site climbs in spring and falls in autumn, readable from `bytes` without decoding an image
(`queries/03`).

## How it is loaded

The archive offers an API for the sites and for per-day image counts, and browse pages listing each
day's images (`/webcam/browse/<site>/<Y>/<M>/<D>/`, and `<site>_IR` for the infrared ones). It has
no directory listing, and an infrared image's name cannot be inferred from its RGB twin's, so every
day is listed from its page.

**Progress is the table itself.** A site-day is pending when `phenocam_daily_counts` says it has
more images than `phenocam_images` holds, and a camera-month loads only the files not already
there, by name. So an interrupted run leaves nothing to duplicate, and the same job serves as both
the backfill and the daily update. A day the archive counts but cannot fully serve is remembered,
with its count, and not listed again until the count changes.

**The request rate is agreed with PhenoCam.** Unthrottled, the first backfill made 350–400
requests a second and the network blocked it on 2026-12-02. It was unblocked on condition of
staying within 10–20 requests a second (the whole site averages 30–100 thousand an hour), so the
loader is capped at `PHENOCAM_MAX_RPS` = 12: each worker fetches serially at its share of that,
and no number of workers can raise the total. At that rate the archive is months of transfer, not
days.

**So most of the backlog comes from NASA instead.** The ORNL DAAC holds the archive up to the end
of 2023 as one tar.gz per site-month (49,461 of them, 738 sites, 31 TB), with every RGB and
infrared JPEG of the month and its settings file. They are the same files: all 2,410 images of
`bartlettir` in July 2022 are byte-identical to the copies PhenoCam serves. `daac/run.sh` loads
the bundles for the site-months the table is short of, checking each against the size and
SHA-256 NASA's catalogue gives and inserting only the file names the table lacks; until a
site-month's bundle is in, the PhenoCam path leaves that month alone, and afterwards it fetches
only what the archive has beyond the bundle. Downloading needs an Earthdata login token
(`EARTHDATA_TOKEN`).

## What is not here

- **Contacts.** The cameras API carries the names and e-mail addresses of each site's contacts;
  they are people, not cameras, and are left out.
- **Derived products.** PhenoCam also publishes region-of-interest greenness time series (GCC) and
  curated transition dates. They are computed from these images and are not loaded here.
- **Site metadata for 84 sites.** Those sites have images and daily counts but are absent from the
  cameras API, so they have no row in `phenocam_cameras`.

## Citation

From the fair use policy: *Data used in this research were provided by the PhenoCam Network, which
has been supported by the Northeastern States Research Cooperative, the National Science
Foundation, the Long-Term Agroecosystem Research (LTAR) network supported by the United States
Department of Agriculture, the National Ecological Observatory Network (NEON) program sponsored by
the National Science Foundation and operated under cooperative agreement by Battelle, the U.S.
Department of Energy, Oak Ridge National Laboratory managed by UT-Battelle, the U.S. National Park
Service Inventory and Monitoring Program, the USA National Phenology Network, and the North Central
Climate Science Center of the United States Geological Survey.* Plus the site acknowledgements, and
Richardson et al. 2018 (doi:10.1038/sdata.2018.28), Seyednasrollah et al. 2019
(doi:10.1038/s41597-019-0229-9) and Young et al. 2025 (doi:10.5194/essd-2025-120); for the
images from NASA, the ORNL DAAC dataset itself (doi:10.3334/ORNLDAAC/2364).

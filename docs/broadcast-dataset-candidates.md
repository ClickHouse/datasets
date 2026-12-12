# Open TV and radio programming datasets

A survey, probed from the writer on 2026-11-28. Everything listed as open answered `200`
anonymously; sizes and counts are measured unless marked otherwise.

Before this the collection held nothing about broadcasting. The nearest neighbours are `gdelt`
(events, mentions and the GKG, all derived from online news rather than television),
`podcastindex`, `musicbrainz`, `discogs`, `omdb` and the amateur radio trio (`wspr`, `rbn`,
`fcc_amateur`).

## Added

| Dataset | Source | What one row is | Size | License |
|---|---|---|---|---|
| [`gdelt_tv`](../gdelt_tv/) | GDELT Television News Ngrams 2.0 | an n-gram's count in a 10-minute block of one show's captions | ~30 B rows, 2009-07 to 2024-10 | GDELT's open terms, as `gdelt` |
| [`third_eye`](../third_eye/) | Internet Archive TV News Archive, Third Eye | one OCR read of a cable-news chyron, about once a second | 55 GB of TSV, 2017-08 to today | none stated |
| [`tvmaze`](../tvmaze/) | TVmaze API | shows, episodes, cast, crew, alternate titles, seasons | ~97 k shows | CC BY-SA 4.0 |
| [`fcc_broadcast`](../fcc_broadcast/) | FCC CDBS bundle + public-inspection-file API | US TV, FM and AM stations: facilities, applications, engineering | 19 k live facilities; CDBS to 2024-01 | US Government work |
| [`kexp`](../kexp/) | KEXP API | one song played on KEXP 90.3 Seattle | 2.65 M plays since 2000-12-31 | none stated |
| [`abc_radio`](../abc_radio/) | ABC (Australia) music API | one song played on an ABC music station | ~13 M plays since 2014 (estimated) | none stated |
| [`radio_browser`](../radio_browser/) | radio-browser.info | one internet radio station, snapshotted daily | 54 k stations | public domain, per the maintainer |

Each dataset's README carries the detail; the traps worth knowing up front:

- **GDELT's TV n-grams stop in October 2024.** The daily inventories from 2024-11 onward exist
  but are empty; the TV News Archive's caption pipeline appears to have stopped with the
  Internet Archive breach of that month. Third Eye, from the same archive, did not stop.
- **The FCC's live LMS database is blocked from this host.** `enterpriseefiling.fcc.gov` and
  `www.fcc.gov` answer Akamai `403 Access Denied` to anything from this address, with or without
  browser headers. The legacy CDBS bundle on `transition.fcc.gov` is reachable but stopped being
  maintained when broadcast filings moved to LMS (Last-Modified 2024-01-09), and its readme is out
  of date: most tables have more fields than it documents and sixteen are not documented at all.
  The public inspection file API at `publicfiles.fcc.gov` works and is the live part.
- **ABC caps every search at 10,000 results**, whatever the window, so the loader walks one-day
  windows (about 3,000 plays a day across all stations).
- **KEXP's API rejects `ordering=id`**; it pages by `airdate`, and windows by
  `airdate_after`/`airdate_before`.

## Probed and not added

- **BBC Genome** — 4.4 to 5 million BBC programme listings from the Radio Times, 1923-2009. The
  best historical schedule archive there is, and there is no bulk download or API; it would mean
  crawling the site with the BBC's permission. Worth asking for.
- **American Archive of Public Broadcasting** (WGBH and the Library of Congress) — PBCore metadata
  for tens of thousands of US public radio and TV programmes. The public API was announced as
  experimental in 2015 and its current endpoints are not documented; exports are per contributing
  organisation. Worth a closer look.
- **IMDb datasets** — the daily TSVs are for personal and non-commercial use only and may not be
  republished. Out.
- **TheTVDB** requires a commercial license; **TMDB**'s terms restrict redistribution; **Schedules
  Direct** is a paid service whose data may not be republished. Out.
- **Nielsen, BARB and other audience ratings** — not open anywhere.
- **Vanderbilt Television News Archive** (abstracts of network evening news since 1968) — by
  subscription.
- **INA (France), Deutsches Rundfunkarchiv, DR's LARM** — closed or restricted. **Sound & Vision
  (Netherlands)** and **EUscreen via Europeana** publish CC0 metadata and were not probed.
- **TV Tropes** — CC BY-NC-SA; possible under the NC policy, but it is wiki text about works rather
  than programming data.
- **iptv-org** (`github.com/iptv-org/database`) — a public-domain channel directory and EPG
  grabbers, but no archive of past guides. A candidate for a channel list; nothing historical.
- **Spinitron** (the playlist system most US college stations use) needs an API key per station.
- **Radio France's open API** needs a key and its terms were not checked.

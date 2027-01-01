# Conference talks — transcripts and slides of media.ccc.de and FOSDEM

What was said and what was shown in the recorded talks of two archives of hacker and free software
conferences: every sentence with the time of every word, and the text of every slide with the time it
was on the screen. Transcribed for this collection with Whisper and OCR from the published videos.

- Source: [media.ccc.de](https://media.ccc.de/), the video platform of the Chaos Computer Club, with its
  Congress and 478 other conferences and series, and [video.fosdem.org](https://video.fosdem.org/)
- Coverage: 17,742 recordings of media.ccc.de since 2000 and 9,690 of FOSDEM since 2003, about 17,000 hours
- Updates: none yet; new talks need a GPU machine, see [How it is made](#how-it-is-made)
- License: of each talk, in `license` — see [License and attribution](#license-and-attribution)

## Tables

| Table | Description |
|---|---|
| `conference_talks` | one per recording: conference, title, speakers, date, abstract, language, license, links |
| `conference_talks_speech` | one per sentence: start, end, text, and the time and probability of each word |
| `conference_talks_slides` | one per slide: when it appeared and was last seen, its lines, their confidence and position |
| `conference_talks_subtitles` | the subtitles the conferences published themselves, one row per cue |

They join on `talk_id`. `text` has a full-text index in all three text tables: use `hasToken(text, 'word')`.

## Reading it

- **It is a machine transcript.** Whisper large-v3-turbo mishears names, acronyms and project names, and can
  invent a sentence where there is music or noise. `probability` is low where it was unsure. Nobody corrected it.
- **Speakers are not told apart.** Questions from the audience are in the same stream as the talk.
- **The original audio is transcribed, in its own language.** The interpretation that many German talks have is
  not. `language` is what was heard; where the source states another, `stated_language` differs.
- **A slide row is anything with text in the picture**: also a speaker's name tag, a demo in a terminal, a
  T-shirt. Logos and window titles are part of `text`; `boxes` tells where each line was.
- **Slides are sampled every 5 to 10 seconds**, at the keyframes of the video. What was shown for less can be
  missing. Recordings from before about 2012 are often too small or blurred to read.
- **`conference_talks_subtitles` is the other opinion.** The ones of media.ccc.de are mostly corrected by
  volunteers, where `state` is `complete`; FOSDEM's, since 2025, are automatic as well.
- **Some FOSDEM recordings are in no schedule**, among them all from before 2012. They have the name of the file as their title,
  no speakers, and 1 February of their year as the date.
- **Recordings that FOSDEM lists twice are here once.** 394 files are copies under another name of the room.

## Queries

| # | Query |
|---|---|
| 01 | [What is loaded, by year](queries/01_what_is_loaded.sql) |
| 02 | [Every time somebody said a word](queries/02_who_said_it.sql) |
| 03 | [Slides with a word](queries/03_slides_with_a_word.sql) |
| 04 | [Topics over time](queries/04_topics_over_time.sql) |
| 05 | [The fastest speakers](queries/05_fastest_speakers.sql) |
| 06 | [One talk, speech and slides in order](queries/06_one_talk.sql) |

## How it is made

1. [`sources/fetch.py`](sources/fetch.py) lists the recordings with their metadata, and picks one file of each:
   the best picture for media.ccc.de, and a video of the slides alone where there is one.
2. [`gpu/`](gpu/) runs on a machine with an NVIDIA GPU. [`setup.sh`](gpu/setup.sh) installs it as the service
   `talks`, and `worker.py` downloads each video, transcribes it, deletes it and writes one JSON file. An L4
   does about 60 hours of talks in an hour. It can be stopped at any time and goes on where it was.
3. [`populate/run.sh`](populate/run.sh) collects these files (`TALKS_GPU=ubuntu@<address>`), rebuilds the tables
   from all of them, and keeps a copy in the bucket under `raw/conference_talks/out/`.

Speech: [faster-whisper](https://github.com/SYSTRAN/faster-whisper) with large-v3-turbo, beam size 5, and
voice activity detection. Its segments of up to 30 seconds are cut at the ends of sentences and at pauses.

Slides: only keyframes are decoded. One is read when the picture changed outside of the regions that move
all the time, such as the speaker, or after a minute. On seven
minutes each of four test talks this found 558 of the 568 words of four letters or more that reading every
keyframe found at least twice, and most of the other ten were misread forms of words it had. The OCR is PP-OCRv6 small in
[RapidOCR](https://github.com/RapidAI/RapidOCR). Consecutive readings that are 90% alike are one slide.

## License and attribution

The recordings belong to their speakers and conferences, and their transcripts are under the same licenses:

- **media.ccc.de** has no single license: each video carries its own, mostly a Creative Commons one. `license` is read from the
  metadata of the file (`license_source` = `file`) or off the last slides (`screen`), and is empty where neither names one. Ask the organizers
  before reusing those.
- **FOSDEM** states one per year (`site`): CC BY 4.0 in 2026, CC BY 2.0 Belgium in 2014 to 2025, CC BY-SA 2.0 Belgium in
  2012 and 2013, and CC BY-NC-SA for 2006.
- Talks under a license that forbids derivatives have `withheld` set, and no transcript, slides or subtitles here.

Credit the speakers and the conference, and link to `url`.

# Soccer match events — open event data for professional football matches

**3,251,294 on-the-ball events** from 1,941 football matches — every pass, duel, shot, foul and
touch, with where on the pitch it happened and what the annotator tagged it with. The 2017/18
season of the big five European leagues, plus the 2018 World Cup and Euro 2016.

- Source: Pappalardo, Cintia, Rossi, Massucco, Ferragina, Pedreschi and Giannotti,
  *"A public data set of spatio-temporal match events in soccer competitions"*, Scientific Data
  **6**, 236 (2019) — [figshare collection 4415000](https://figshare.com/collections/_/4415000)
- Coverage: England, Spain, Italy, Germany, France 2017/18; World Cup 2018; Euro 2016
- Updates: none expected — it is the finished artefact of a paper. Checked monthly.
- License: **CC BY 4.0**

## Why this one and not StatsBomb

StatsBomb's open data is larger and much better known. Its license is a five-page PDF whose
clause 1.2.2 forbids the user to *"commercially exploit the data or any analysis derived from
the use of"* it, so it cannot be republished here. This release is the only open event-level
data for top-flight football that permits commercial use, and it is one season of five leagues.
See [`docs/sport-dataset-candidates.md`](../docs/sport-dataset-candidates.md).

## Tables

| Table | Rows | Description |
|---|---|---|
| `soccer_events` | 3,251,294 | one on-the-ball event: what, who, where, and the tags |
| `soccer_matches` | 1,941 | one match: competition, date, teams, score |
| `soccer_players` | 3,603 | name, role, foot, height, current club |
| `soccer_teams` | 142 | clubs and national sides |
| `soccer_competitions` | 7 | the competitions in the release |
| `soccer_tags` | 59 | what the tag ids mean |

## The pitch is always left to right

Coordinates are 0–100 in both directions and **always from the acting team's point of view**:
`x = 0` is that team's own goal line, `x = 100` the opponent's, whichever way they happen to be
kicking. So shots cluster near `x = 100` for both sides, and the raw coordinates cannot tell you
which half of the ground play was in. Three events of the 3.25 million are off the pitch — one
with `x = -1` and two with `y = 101` — which is why the columns are `Int16`: they are kept as
published rather than clamped.

`end_x` and `end_y` are null, not `-1`, for the 741 events that have only one position: a touch
or a foul, as against a pass or a carry.

## The meaning is in the tags

`tags` is an array of ids, and most of what an event *means* is in there rather than in its
name. 101 is a goal; 1801 accurate and 1802 not, which is how a completed pass is told from a
misplaced one. Join `soccer_tags` for the rest:

```sql
SELECT t.label, count()
FROM soccer_events AS e
ARRAY JOIN e.tags AS tag
INNER JOIN soccer_tags AS t ON t.tag = tag
GROUP BY t.label ORDER BY count() DESC
```

## See also

- [`cricsheet`](../cricsheet/) — ball-by-ball cricket, the same idea for a different sport
- [`f1db`](../f1db/), [`nflverse`](../nflverse/), [`tennis`](../tennis/)

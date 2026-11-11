# BLS — every time series the Bureau of Labor Statistics publishes

The Consumer Price Index back to 1913, payroll employment back to 1939, the unemployment rate,
average hourly earnings, job openings, producer prices, the employment cost index, how long
Americans spend asleep, and what a dozen eggs cost in Chicago. Sixty-six surveys, 481 million
observations of 184 million series, in the public domain.

- Source: [download.bls.gov/pub/time.series](https://download.bls.gov/pub/time.series/) — 1,701
  flat files of which 1,543 hold data, 57 GB, no key and no registration
- Coverage: **1913 to last month**, every series BLS publishes in its time-series format
- Updates: daily. BLS has no single release calendar, so each run compares the directory listing
  against what it has and re-reads only the files that changed
- Licence: **public domain**, as a work of the United States government. [BLS asks for
  citation](https://www.bls.gov/bls/linksite.htm) and for a descriptive User-Agent on automated
  requests, which this loader sends

## This is what FRED is made of, and FRED cannot be republished

FRED aggregates about 800,000 series from a hundred sources and is the usual way people reach
this data. Its [terms of use](https://fred.stlouisfed.org/legal/) forbid exactly what a
collection like this one does — "incorporate any FRED® Content in any database, compilation,
archive, cache, or other medium" — and a large part of it is third-party copyright that the St.
Louis Fed says it cannot license on anyone's behalf.

None of that applies to the underlying statistics, which are United States government works in
the public domain, published in bulk by the agencies that produce them. Everything FRED labels
"U.S. Bureau of Labor Statistics" is here, from BLS.

## Tables

| Table | Rows | What it is |
|---|---|---|
| `bls_observations` | 481 M | **every number**: series, year, period, date, value |
| `bls_series` | 184 M | one row a series, with a readable label and the codes its id decodes to |
| `bls_aspects` | 20 M | **standard errors** and seasonal factors, keyed like observations |
| `bls_codes` | 159 k | what every code in every dimension of every survey means |
| `bls_surveys` | 66 | the surveys, with what each contributed |
| `bls_files` | 1,543 | the loader's ledger: which file, how big, when BLS last touched it |

`series_id` joins the first three. `survey` is the first two characters of it and joins the rest.
The whole thing is 3.1 GiB compressed from 51 GiB of columns - time series of a few hundred
distinct values repeated across decades are close to the best case for a column store.

## Three things that will change your answer

**The annual average is a thirteenth month.** A monthly series carries `M01` to `M12` and then
`M13`, which is the average of them, as a row of the same series. Quarterly series use `Q05`,
semi-annual ones `S03`. An unfiltered average over a year therefore counts the year twice.

The `date` column exists to make this one filter away: it is the first day of the span the
observation covers, and it is **NULL for exactly those aggregate periods** — 5.8 million rows.

```sql
SELECT date, value FROM bls_observations
WHERE series_id = 'CUUR0000SA0' AND date IS NOT NULL ORDER BY date
```

Genuinely annual surveys use period `A01` and do get a date, on 1 January, because for them the
year is the observation rather than a summary of one.

**Missing is not zero.** `value` is NULL where the source writes `-`: suppressed to protect a
respondent, not collected, or not applicable. That is 1.6% of the whole dataset and **86.7% of
Mass Layoff Statistics**, 17.7% of the injury industry data, 16.2% of the American Time Use
Survey. A loader that reads `-` with a function returning 0.0 produces a table that looks fine
and puts a zero injury count on exactly the cells BLS declined to describe.

One survey writes money as money, and it is the same trap wearing a different hat. Every value
in the National Compensation Survey's file is `$15.09` rather than `15.09`, so a parser that
does not take the dollar sign off returns NULL for all 368,675 of its rows and the survey looks
entirely suppressed. A scan of the value column of all 825 data files found this and nothing
else: numbers, `-`, and `nc`'s dollars.

**The same observation is published twice.** Most surveys ship a `.data.0.Current` file holding
recent years for every series *and* a set of `.data.N.<subject>` files holding the whole history
split by subject. For the injury surveys the two are the same file under two names. Of 908.9
million data lines in the source, 481.3 million are distinct — **47% of what you download is a
second copy**. It is deduplicated here on (series, year, period), and the duplicates were checked
identical before that was relied on.

## Finding anything: `label`, not `title`

Thirty-four of the sixty-six surveys publish no `series_title` column at all, and because those
are the enormous ones, **175 of the 184 million series have no description in the source**.
JOLTS, the state employment series and every injury survey are among them: all that exists is a
series id built out of codes.

`bls_series.label` fills the gap. It is `title` where BLS published one and, where it did not,
the names of the codes the identifier is made of, looked up in `bls_codes` and joined with
commas:

```
JTS000000000000000HIL -> Seasonally Adjusted, Total nonfarm, Total US, All areas,
                         All size classes, Hires, Level - In Thousands
```

It is constructed by this loader and is not published by BLS; `title` is what BLS said. `attrs`
is how to go sideways — having found one series, the map says which area, item and adjustment it
is, and changing one value finds its neighbours.

## The surveys are not one thing

`cu` and `cw` are the same price index for two populations. `ce` and `ee` are the same payroll
survey either side of a redesign. **Six separate directories are all called "Occupational
Injuries and Illnesses - Characteristics Data"** and differ by which vintage of the case-coding
manual they use — and between them they are two thirds of the observations and two thirds of the
series in this dataset, with a few observations each across a vast cross-product of industry,
occupation, event and case characteristic. Start at `bls_surveys`.

Six surveys ship no documentation file, so their title in `bls_surveys` is just their code — and
the only honest way to say what they are is to read their labels. `lu` is union membership from
the household survey; `nc` and `nw` are compensation survey data by occupation and work level;
`cc` is employer costs for employee compensation; `ec` is the employment cost index; `li` is a
price index by area and item whose relationship to the CPI the files do not state.

## Standard errors are in `bls_aspects`

Twelve surveys publish an `<survey>.aspect` file, which sits among the little code-mapping files
and is not one: it is keyed by series, year and period, and holds the standard error of each
estimate (`E`), the seasonal factors (`M1`, `M2`) and the adjustment vintage (`H1`). This is the
only part of the archive that says how much to trust a number, and it is what makes the American
Time Use Survey and the Consumer Expenditure Survey usable — their cells are small samples whose
point estimates invite conclusions the interval does not support.

`value` there is a String, because the CPI's `H1` aspect holds things like `S-Jan. 2012`.

## What is not here

**Twelve mapping files**, out of 1,543 loaded. The two collective bargaining surveys — discontinued in
1996 — publish six code tables each as fixed-width text with a title line, a rule of dashes and
descriptions wrapped onto unkeyed continuation lines. Their series and observations load
normally; what is missing is the names of six dimensions' codes, which stay in `bls_series.attrs`
as codes. The monitor asserts the list has not grown.

**The quarterly census of employment and wages** at establishment level, the local area
microdata, and anything BLS does not publish in this format. The time-series files are the
published aggregates.

## How it is loaded

BLS serves this at 140 MB/s from a CDN, so a full re-download is seven minutes and tempting. It
is still 57 GB of a public agency's bandwidth for the sake of the handful of files that changed
overnight. The directory listing gives the size and modification time of every file for one
request per survey, so the listing is the authority: a file that matches the local copy is not
fetched, and the tables are rebuilt from the cache. A first run downloads everything; a daily run
after it downloads what BLS touched.

Those timestamps are naive and are US Eastern, which was settled by comparing one against the
same file's `Last-Modified` header — 11/10/2026 8:30 AM in the listing, Tue, 10 Nov 2026 13:30:00
GMT over HTTP.

The files are 1980s fixed-format layouts wearing tabs: CRLF line endings, every field padded with
spaces to a fixed width. The column list of each one is read from its header rather than assumed,
because two surveys' data files have seven columns rather than five and reading them positionally
puts a `cont_break` flag into the footnote column on every row, silently.

## See also

- [`world_bank_wdi`](../world_bank_wdi/) — the same idea for every country, annual
- [`sec_financials`](../sec_financials/) — company fundamentals, the other half of US economic data
- [`eia930`](../eia930/) — hourly electricity, a federal series at a much finer grain
- [`uk_price_paid`](../uk_price_paid/), [`epc`](../epc/) — British administrative data for contrast

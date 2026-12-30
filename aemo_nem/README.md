# AEMO — Australia's electricity market, every five minutes since 2009

The National Electricity Market runs the grid of eastern and southern Australia: Queensland, New South
Wales, the ACT, Victoria, South Australia and Tasmania. Every five minutes its operator, AEMO, takes the
bids of all generators, decides who runs, and sets a price for each region. It publishes all of it: the
output of every generating unit, every price, every bid, every constraint and every forecast.

- Source: [NEMWeb](https://nemweb.com.au/Data_Archive/Wholesale_Electricity/MMSDM/), AEMO's monthly archive of its Market Management System database
- Coverage: July 2009 to last month; the month before appears around the 10th
- Updates: monthly
- License: AEMO's [general permission](https://www.aemo.com.au/privacy-and-legal-notices/copyright-permissions) to use its public material for any purpose. **Attribution required: "Source: AEMO"**

## Where to start

There are 280 tables with 160 billion rows, 516 GiB compressed. More than half of the rows are bids
(`aemo_bidofferperiod`, 88 billion). Most questions need only these:

| Table | One row is |
|---|---|
| `aemo_dispatch_unit_scada` | the measured output of one generating unit at the start of a five-minute interval |
| `aemo_dispatchload` | what one unit was told to do in the interval: target, availability, ramp rates, frequency services |
| `aemo_dispatchprice` | the price in one region, for energy and for each frequency service |
| `aemo_dispatchregionsum` | the demand, generation and exchange of one region |
| `aemo_dispatchinterconnectorres` | the flow and the losses of one interconnector |
| `aemo_dispatchconstraint` | one limit of the network: its value, and what it cost when it was binding |
| `aemo_rooftop_pv_actual` | the estimated output of the rooftop solar of one region, half-hourly |
| `aemo_demandoperationalactual` | the operational demand of one region, half-hourly |
| `aemo_dudetailsummary`, `aemo_station`, `aemo_genunits` | who is who: units, their stations, regions, loss factors, fuel and emissions |
| `aemo_biddayoffer`, `aemo_bidperoffer`, `aemo_bidofferperiod` | the bids: ten prices for the day, and the megawatts offered at each of them |
| `aemo_files` | which files are loaded, and how many rows each held |

Table and column names are AEMO's own with the prefix `aemo_`, and every column carries AEMO's description
as its comment. The primary keys are AEMO's too. Its
[data model report](https://nemweb.com.au/Reports/Current/MMSDataModelReport/Electricity/ElectricityDataModelReport.htm)
says more about each table.

## What to know before querying

**Times are market time**, which is UTC+10 all year and has no daylight saving. The columns are
`DateTime('Australia/Brisbane')`, which is the same thing. **An interval is named by its end:** the row
for 00:05 is about the five minutes from midnight.

**Add `intervention = 0`** when reading prices or regional sums. When AEMO overrides the market it runs the
dispatch twice, and the second run has `intervention = 1`. The forecasts (`aemo_predispatch*`, `aemo_p5min_*`) have
both runs too.

**MW are not MWh.** Every value is power. Divide a sum over five-minute intervals by 12.

**Settlement was half-hourly until 1 October 2021.** `aemo_tradingprice` is half-hourly before that date and
five-minute after it; `aemo_dispatchprice` is five-minute all along.

**Bids changed tables in March 2021.** Until February 2021 the megawatts are in `aemo_bidperoffer`, by
half hour, and from March 2021 in `aemo_bidofferperiod`, by five minutes.

**`_d` tables hold the newest forecast only.** `aemo_predispatchprice` has the price of an interval as every
half-hourly run forecast it; `aemo_predispatchprice_d` has the last forecast before the interval.

**"For ever" is 2199-12-31 or 2299-12-31.** AEMO wrote 2199 in older files and writes 2999 in newer ones,
which `DateTime64` cannot hold, so it is stored as 2299.

**`archive_month` is not the month of the data.** The files overlap: some months repeat days of the month before, and
until July 2026 many tables were published with their whole history every month. A row is kept once, under the
last month that had it, so filter by the time of the interval.

**Rows can briefly appear twice.** Registration tables are published whole every month, and the tables are
`ReplacingMergeTree`, so a repeated row goes away when parts merge. Add `FINAL` when it matters. A row
that AEMO later removed from such a table stays here; `archive_month` says when it was last published.

## What is not here

- **Measured output of single units before November 2010.** AEMO's archive has no `DISPATCH_UNIT_SCADA` before
  then. `aemo_dispatchload.initialmw` has it for the units AEMO dispatches.
- **Market notices after July 2024.** AEMO stopped including them in the archive.
- **The current month.** NEMWeb publishes it as thousands of small files.
- **The `P5MIN_ALL_DATA` folder.** It repeats the `P5MIN` files of `DATA`: for June 2024 all 622,080 rows of
  `P5MIN_INTERCONNECTORSOLN` are identical in both.

## How it is loaded

`populate/run.sh` lists the archive, compares it with `aemo_files`, and loads what is missing. The number of
rows of every file is checked against the trailer AEMO puts at its end, and a value that does not fit its
column stops the file instead of becoming a zero.

The table definitions are generated, by [`tools/generate.py`](tools/generate.py), from AEMO's data model. Two
things in it are not to be trusted, and the generator corrects them: capacities documented as whole numbers
that are not (13.55 MW in 2009), and some primary keys. Those of the pre-dispatch tables lack the run, and
`intervention`, which tells apart the two forecasts AEMO makes when it overrides the market. A key that is too
short loses rows without an error, so [`tools/key_check.py`](tools/key_check.py) reads files again and compares
the number of different rows with the number of different keys.

# openFDA — adverse events, recalls, labels and registrations of drugs, devices, food and cosmetics

Everything the US Food and Drug Administration publishes through [openFDA](https://open.fda.gov/): all 31 of its
datasets. The largest are the reports of adverse drug events (FAERS) and of medical device failures (MAUDE), with
their narratives. The rest are the full text of drug labels, the NDC directory, the Orange Book, Drugs@FDA,
recalls, device clearances and identifiers, substances, and reports about food, cosmetics, tobacco and
veterinary drugs.

- Source: the [bulk downloads](https://open.fda.gov/data/downloads/) of openFDA
- License: **CC0**, public domain, except the GMDN terms of devices — see [License](#license)
- Updates: weekly, Saturday 07:40 UTC, for the datasets that changed

**Do not use this for medical decisions.** FDA's own words: "you should assume all results are unvalidated".

## Tables

| Table | Rows | Size | What it is |
|---|--:|--:|---|
| `openfda_animal_events` | 1,378,854 | 50.57 MiB | openFDA animalandveterinary/event: one row per adverse event report about a veterinary drug. |
| `openfda_complete_response_letters` | 471 | 1.43 MiB | openFDA transparency/crl: letters in which FDA declined to approve a drug application as submitted, in full. |
| `openfda_cosmetic_events` | 85,511 | 3.18 MiB | openFDA cosmetic/event: one row per adverse event report about a cosmetic. |
| `openfda_covid_omics` | 1,053,728 | 6.97 MiB | openFDA research/covidmirnaandproteomics: every microRNA and protein measured in blood of COVID-19 patients. |
| `openfda_covid_serology` | 13,420 | 63.74 KiB | openFDA device/covid19serology: results of the independent evaluation of COVID-19 antibody tests, one row per test and sample. |
| `openfda_device_510k` | 177,032 | 12.84 MiB | openFDA device/510k: one row per 510(k) premarket notification, the usual way a medical device gets to market. |
| `openfda_device_classification` | 7,108 | 3.95 MiB | openFDA device/classification: one row per device product code, with its class, regulation and everything registered under it. |
| `openfda_device_event_devices` | 27,159,291 | 487.06 MiB | openFDA device/event: the devices of each MAUDE report. |
| `openfda_device_event_patients` | 27,114,946 | 232.09 MiB | openFDA device/event: the patients of each MAUDE report. |
| `openfda_device_event_texts` | 61,353,893 | 6.67 GiB | openFDA device/event: the narratives of each MAUDE report. |
| `openfda_device_events` | 27,115,485 | 686.51 MiB | openFDA device/event: MAUDE, one row per report about a medical device that failed, or hurt or killed someone. |
| `openfda_device_pma` | 57,721 | 4.18 MiB | openFDA device/pma: one row per premarket approval of a high-risk device, and per supplement to one. |
| `openfda_device_recalls` | 60,043 | 94.39 MiB | openFDA device/recall: one row per recalled device product, with the root cause FDA determined. |
| `openfda_device_registrations` | 339,422 | 34.93 MiB | openFDA device/registrationlisting: device establishments and the devices each of them lists. |
| `openfda_device_udi` | 5,182,695 | 232.71 MiB | openFDA device/udi: the Global Unique Device Identification Database, one row per device version or model. |
| `openfda_drug_event_drugs` | 78,355,600 | 1.04 GiB | openFDA drug/event: the drugs of each FAERS report, suspects and everything else the patient took. |
| `openfda_drug_event_reactions` | 63,162,123 | 399.58 MiB | openFDA drug/event: the reactions of each FAERS report, as MedDRA preferred terms. |
| `openfda_drug_events` | 21,054,159 | 508.94 MiB | openFDA drug/event: FAERS, one row per report of an adverse drug event, at its newest version. |
| `openfda_drug_label_sections` | 5,093,501 | 1.71 GiB | openFDA drug/label: the text of every drug label, one row per section. |
| `openfda_drug_labels` | 266,277 | 18.70 MiB | openFDA drug/label: one row per drug label (package insert), whose text is in openfda_drug_label_sections. |
| `openfda_drug_ndc` | 139,054 | 24.11 MiB | openFDA drug/ndc: the National Drug Code directory, one row per drug product. |
| `openfda_drug_nsde` | 676,189 | 14.16 MiB | openFDA other/nsde: NDC SPL data elements, one row per drug package, with marketing dates and billing units. |
| `openfda_drug_orange_book` | 49,166 | 1.95 MiB | openFDA drug/orangebook: the Orange Book of approved drugs with therapeutic equivalence, patents and exclusivity. |
| `openfda_drug_products` | 8,728 | 7.21 MiB | openFDA drug/event: the "openfda" blocks, each once. The source repeats them in every drug of every report. |
| `openfda_drug_shortages` | 1,608 | 213.01 KiB | openFDA drug/shortages: drugs in shortage, resolved shortages and discontinuations, one row per package. |
| `openfda_drugsfda` | 29,537 | 7.23 MiB | openFDA drug/drugsfda: Drugs@FDA, one row per drug application since 1939, with its products and every submission. |
| `openfda_enforcement` | 88,775 | 88.47 MiB | openFDA food/, drug/ and device/enforcement: one row per recalled product in FDA's enforcement reports. |
| `openfda_files` | 2,433 | 27.95 KiB | The files behind each load of this dataset: what the source says each one has, and when it was loaded. |
| `openfda_food_events` | 153,305 | 5.84 MiB | openFDA food/event: CAERS, one row per adverse event report about a food or a dietary supplement. |
| `openfda_historical_documents` | 8,858 | 18.26 MiB | openFDA other/historicaldocument: OCR text of FDA press releases and talk papers since 1913. |
| `openfda_substances` | 177,121 | 294.72 MiB | openFDA other/substance: the Global Substance Registration System, one row per substance. |
| `openfda_tobacco_problems` | 1,383 | 52.91 KiB | openFDA tobacco/problem: one row per report of a problem with a tobacco product. |
| `openfda_tobacco_research` | 110,419 | 389.67 KiB | openFDA research/tobacco*: four small FDA studies of tobacco use, flattened to one row per value. |
| `openfda_unii` | 178,715 | 5.30 MiB | openFDA other/unii: Unique Ingredient Identifiers and the preferred name of each substance. |

Row counts are of December 2026.

## Reading it

**A report is not evidence that a product caused the event.** Anyone can send one, the same case can be reported
several times, and publicity and lawsuits raise the numbers. There is no count of the people who took a drug or
use a device, so reports cannot be turned into rates.

### Drug events

- **The `openfda` block is stored once.** In the source, every drug of every report repeats all brand names,
  product codes and label ids that FDA matched to its name: nine tenths of 480 GB of JSON. Here the block is a
  row of `openfda_drug_products`, and `openfda_drug_event_drugs.openfda_id` points to it. FDA adds the block when it
  makes the export, so it describes the products of today and not those of the time of the report.
- **Join the three event tables on `safety_report_id`.** It is a string: reports from before September 2012 have
  an older kind of number, such as `5144151-5`.
- **Search by `active_substance`** to find a drug under all its brands. Few reports from before 2014 have it; there,
  use `medicinal_product`, which is what the reporter wrote.
- **`role`** separates the drugs the reporter suspects from those that were merely taken.
- **Codes are replaced with their names**, by FDA's list. A code that is not in it stays a number: `dechallenge`
  has a `4`, for example, and `sender_type` a `1` and a `6`, which are a pharmaceutical company and other in the E2B
  standard.
- **Dates of treatment and death are strings**, since many have only a year or a month.
- Only the newest version of each report is published. But FDA has 1,807 reports of 2004 to 2012 twice, with two
  values of `transmission_date`, and their drugs and reactions too. Count with `uniqExact(safety_report_id)`.
- `patient_death_date` is empty in every report. Reactions are MedDRA terms in British spelling (`Diarrhoea`).

### Device events

- `openfda_device_event_devices`, `_patients` and `_texts` join to `openfda_device_events` on `mdr_report_key`.
- `*`, `NA` and an empty string all mean that something is not known. FDA documents few of the codes.
- FDA leaves 20 columns of `openfda_device_events` empty in every report: the name and address of the manufacturer
  (`manufacturer_name`) and the distributor, `event_key`, and the numbers of devices and patients. The manufacturer
  is in `openfda_device_event_devices.manufacturer_d_name`.
- The narratives have a text index: `hasAllTokens(text, ['battery', 'fire'])`. So have the sections of drug labels.
- `openfda_device_classification` explains the three-letter product code that all the device tables have. The lists
  of establishments, 510(k) and PMA numbers registered under a code are only there; the source repeats
  them in every clearance, approval and recall.

### Everything else

- **The columns keep the names of the source**, nested ones included, so FDA's
  [field reference](https://open.fda.gov/apis/) applies: `openfda.brand_name`, `products.product_code`.
- **`openfda` columns are empty** where FDA could not match a product. Most drug labels of discontinued or
  unapproved products have no brand name for that reason.
- **A date that does not exist is NULL**, such as February 30.
- `openfda_drug_label_sections` has one row per section, and `section` is the name of the field in openFDA. The
  sections that end with `_table` hold the tables of the label as HTML.
- `openfda_substances` has the definitions of proteins, polymers and mixtures as JSON strings.
- In `openfda_animal_events`, `off_label_use`, `is_crossbred`, `breed_component` and `primary_reporter` are a text, or a
  JSON array if there are several, and so is `sterilization.sterilization_methods` in `openfda_device_udi`. The dates
  of onset and of exposure to a drug are strings, since many have only a year or a month.
- `openfda_food_events` has cosmetics too, from before they had their own reports.

## Queries

| # | Query |
|---|---|
| 01 | [What is loaded](queries/01_what_is_loaded.sql) |
| 02 | [Pharmacologic classes in adverse event reports](queries/02_pharmacologic_classes.sql) |
| 03 | [Reactions reported unusually often with a drug](queries/03_reactions_to_a_drug.sql) |
| 04 | [Adverse drug events by year](queries/04_reports_by_year.sql) |
| 05 | [Boxed warnings that mention suicide](queries/05_boxed_warnings.sql) |
| 06 | [Devices with the most reported deaths](queries/06_devices_and_deaths.sql) |
| 07 | [Devices with batteries that caught fire, by a search in the narratives](queries/07_search_device_narratives.sql) |
| 08 | [Recalls by year](queries/08_recalls_by_year.sql) |
| 09 | [Patents that expire next](queries/09_patents_that_expire_next.sql) |
| 10 | [Reactions of animals to drugs](queries/10_animal_reactions.sql) |
| 11 | [Supplements and food in adverse event reports](queries/11_supplements_in_food_reports.sql) |
| 12 | [A substance from its name to its structure](queries/12_substance_from_name_to_structure.sql) |

## How it is loaded

openFDA has no incremental files: it rewrites complete exports in place. So `populate/run.sh` and
`update/run.sh` do the same thing for each dataset that changed:

1. [`fetch.py`](fetch.py) downloads its files, slowly: the server blocks a client that asks too often for ten
   minutes at a time. At about 60 files an hour, everything takes two days.
2. [`extract.sh`](extract.sh) converts each file to Native files, in parallel. A finished file is not converted again
   after an interruption. **An unknown field anywhere in the JSON stops the load**, and so does a file with
   another number of records than the manifest says: a new field of the source has to be added to the table.
3. The tables are replaced through staging tables, and `openfda_files` records what they were made from.

The tables with the source's own columns need no code: [`convert.py`](convert.py) derives how to read the JSON from
the table definition. FDA gives the exports a new date every few days, mostly with the same
data, so a dataset is loaded again when its size or number of records has changed. Drug, device and veterinary
events and device identifiers are loaded again when the number of records has changed, or after a month.

## License

[LICENSE-openfda.txt](LICENSE-openfda.txt). openFDA is public domain under CC0; FDA asks for credit: "Data provided by
the U.S. Food and Drug Administration (https://open.fda.gov)".

**Except `gmdn_terms` in `openfda_device_udi`**, the names and definitions of the Global Medical Device
Nomenclature. They belong to The GMDN Agency, whose license is needed to build a commercial service on them or to train
AI with them. They are here as openFDA publishes them.

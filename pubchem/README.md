# PubChem — the whole of open chemistry, 125 million compounds and what is known about them

The world's chemical database. NIH built it in 2004 as the open answer to the commercial
compound registries, and it is now where chemistry is looked up: every structure anyone has
deposited, every screening assay anyone has run against them, every paper and every patent that
mentions one. All of it in the public domain.

- Source: [ftp.ncbi.nlm.nih.gov/pubchem](https://ftp.ncbi.nlm.nih.gov/pubchem/) — flat TSVs and
  one zip tree, about 34 GB compressed
- Coverage: the complete database as of the last monthly dump — compounds, substances, assays,
  bioactivity, synonyms, literature links and patent links
- Updates: monthly, replacing every table
- Licence: **public domain**. PubChem is a work of the United States government; see
  [Depositor data](#the-depositors-own-terms) for the one caveat

## Tables

| Table | Rows | What it is |
|---|---|---|
| `pubchem_patents` | 1.15 B | **which patents claim which compound** |
| `pubchem_substances` | 352 M | one depositor's record of one sample — SID to CID |
| `pubchem_bioactivity` | 274 M | **every screening measurement**: assay × substance → active or not |
| `pubchem_synonyms` | 128 M | every name anyone has used for a compound |
| `pubchem_compounds` | 125 M | **one row a structure**: name, formula, mass, SMILES, InChIKey |
| `pubchem_references` | 52 M | which PubMed papers mention which compound |
| `pubchem_assays` | 2.0 M | the screening experiments themselves, with their descriptions |
| `pubchem_files` | 12 | the loader's ledger |

## A compound is not a substance, and this trips everyone

A **CID** is a normalised structure: one molecule, standardised, deduplicated. An **SID** is one
depositor's record of having had something in a tube. Millions of SIDs map to one CID — there
are 352 million substance records behind 125 million compounds — and the mapping is
`pubchem_substances`.

It matters because **bioactivity is measured on substances**, not on structures. A screen tests
what was in the well, and PubChem reports the result against both identifiers. Counting
"compounds active in assay X" by counting bioactivity rows double-counts every compound that
several groups deposited.

## `inchikey` is the join key

Not `smiles` and not `title`.

```sql
SELECT cid, title, formula, smiles FROM pubchem_compounds
WHERE inchikey = 'RYYVLZVUVIJVGH-UHFFFAOYSA-N'      -- caffeine
```

The InChIKey is a fixed-length hash of the standard InChI and it is what every other chemical
database uses to cross-reference. Its first fourteen characters are the skeleton, so
`startsWith(inchikey, 'RYYVLZVUVIJVGH')` gathers caffeine with its salts, isotopes and
stereoisomers. SMILES is not canonical between toolkits — two programs will write the same
molecule differently — and a title is whatever the depositor typed.

`parent_cid` is the unsalted, uncharged form. Group by it when you mean "the same drug however
it was formulated", and do not when you mean "this exact species".

## How it is loaded, and the two things that were hard

**Compounds are assembled by merge, not by join.** PubChem does not publish one compound table;
it publishes `CID-SMILES`, `CID-Title`, `CID-IUPAC`, `CID-InChI-Key`, `CID-Mass`, `CID-Parent`
and `CID-Date` — seven files, each sorted by CID, each holding one or two facts about the same
125 million rows. Joining seven tables of that size needs seven hash tables of 125 million keys.

So they are not joined. The staging table is an `AggregatingMergeTree` keyed on `cid` whose
columns are `SimpleAggregateFunction(max, …)`; each file is inserted filling only its own
columns, and the merge that compacts the table before the swap is what combines them. `max`
works because the default is the smallest possible value of every column here — empty string,
zero, the epoch — so the one file that sets a column always wins. Peak memory is one merge, not
one join.

**The bioactivity needs a script, because of the file names.** `Bioassay/Concise/CSV/Data/` is
2,015 zip archives of a thousand members each, and every member is itself gzipped. `unzip -p`
over an archive produces a valid multi-member gzip stream that `zcat` reads in one pass, which
looks like the answer and is not: **the assay id is in the member's name and nowhere in its
rows**. `bioactivity.py` opens them one at a time for that single reason.

## Why every text column is read as `TabSeparatedRaw`

Chemical names contain backslashes. `Magnesium aspirin\` is a real synonym, SMILES strings use
`\` and `/` for double-bond geometry, and 5,306,542 of the stored SMILES contain one. In
ordinary `TabSeparated` a trailing backslash escapes the newline and swallows the next row, so
the loader reads every text-bearing file as `TabSeparatedRaw`, which treats a backslash as the
character it is. Line counts were checked against the source files to confirm nothing was
joined or lost.

## The depositor's own terms

PubChem itself is public domain, and so is everything NIH computed — structures, masses,
InChIKeys, the cross-references. Individual **depositors** may attach their own terms to the
descriptive text of an assay or a substance record, and PubChem says so on its data policy page.
Nothing here is redistributed under a licence this collection grants; it is NIH's bulk
distribution, unmodified.

## Joining out of chemistry

`pubchem_references.pmid` is a PubMed identifier, which reaches
[`openalex`](../openalex/) and [`crossref`](../crossref/) — so a compound becomes a body of
literature with citation counts and institutions attached. `pubchem_patents.patent` is in the
shared office format (`US-9943513-B1`), so the country, number and kind code are all in the
string and `startsWith(patent, 'US-')` is the jurisdiction filter.

## See also

- [`ncbi_genomes`](../ncbi_genomes/) — the other NCBI bulk distribution here
- [`openalex`](../openalex/), [`crossref`](../crossref/) — the literature the references point at
- [`cve`](../cve/) — unrelated, but the other dataset in this collection whose identifiers are
  the thing everyone joins on

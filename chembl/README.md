# ChEMBL — bioactive molecules, their targets, and every measured activity

ChEMBL is EMBL-EBI's manually curated database of bioactive drug-like molecules: 2.5 million
compounds, the proteins and organisms they were tested against, the assays, and more than 20
million measured activities (IC50, Ki, EC50, ...) extracted from the medicinal-chemistry
literature, patents and deposited screens — plus approved drugs with their mechanisms of action,
indications and warnings. It is where drug discovery looks up what is already known about a
molecule or a target.

## Tables

Every table of the ChEMBL SQLite release, as it is, prefixed `chembl_` — about 80 of them:
`chembl_molecule_dictionary`, `chembl_compound_structures` (SMILES, InChI), `chembl_activities`,
`chembl_assays`, `chembl_target_dictionary`, `chembl_drug_mechanism`, `chembl_drug_indication`,
and the rest. The schema is ChEMBL's own; see the
[schema documentation](https://ftp.ebi.ac.uk/pub/databases/chembl/ChEMBLdb/latest/chembl_37_schema.pdf).
`chembl_releases` records the release and each table's source row count. The definitions are
generated from the release by `gen-schema.sh`.

## Where it comes from

`chembl_NN_sqlite.tar.gz` from
[ftp.ebi.ac.uk/pub/databases/chembl/ChEMBLdb/latest](https://ftp.ebi.ac.uk/pub/databases/chembl/ChEMBLdb/latest/),
every table copied with `SELECT * FROM sqlite(...)` and checked against the SQLite row count.

## License

[Creative Commons Attribution-ShareAlike 3.0 Unported](https://creativecommons.org/licenses/by-sa/3.0/):
commercial use is allowed; databases derived from ChEMBL must be shared under the same license,
which these tables are. Cite Zdrazil et al., *The ChEMBL Database in 2023*, Nucleic Acids Research.

## Updates

ChEMBL releases two or three times a year; a new release is loaded by hand (regenerate the
definitions, run populate).

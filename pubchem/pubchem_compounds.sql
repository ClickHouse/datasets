-- Every chemical structure PubChem knows about: 120-odd million compounds, with their names,
-- formulas, masses and machine-readable structures.
--
-- PubChem is the world's open chemistry database - NIH's answer to the commercial compound
-- registries - and it is in the public domain. This table is one row per CID, the identifier
-- everything else in chemistry cross-references.
--
--     -- Caffeine, by name and by structure.
--     SELECT cid, title, formula, smiles, inchikey FROM datasets.pubchem_compounds
--     WHERE inchikey = 'RYYVLZVUVIJVGH-UHFFFAOYSA-N'
--
-- `inchikey` is the column to join on, not `smiles` and not `title`. It is a hash of the
-- standard InChI, fixed length, and it is what every other chemical database uses as its
-- interchange key - the first fourteen characters are the skeleton, so
-- `startsWith(inchikey, 'RYYVLZVUVIJVGH')` finds caffeine and its salts, isotopes and
-- stereoisomers together. SMILES is not canonical across toolkits and a title is whatever the
-- depositor called it.
--
-- **A compound is not a substance.** A CID is a normalised structure; an SID is one depositor's
-- record of having had something in a tube. Millions of SIDs map to one CID, and
-- pubchem_substances is where that mapping lives. Bioactivity is measured on substances and
-- reported against both.
--
-- `parent_cid` is the unsalted, uncharged form: CID 2 (the carboxylic acid of acetylcarnitine)
-- has parent CID 1. Group by it when you mean "the same drug however it was formulated", and do
-- not when you mean "this exact species".
ATTACH TABLE datasets.pubchem_compounds UUID 'ae0997f4-bcd6-5baa-bcfe-0917a6ba21e6'
(
    cid UInt32,
    -- PubChem's own display name, which is the best available single name: a drug name where
    -- there is one, otherwise a systematic one. Empty for a few million obscure structures.
    title String,
    -- The canonical SMILES as PubChem computes it. Readable, compact, and not an identifier:
    -- two toolkits canonicalise differently, so never join on it.
    smiles String,
    -- The IUPAC name, generated rather than curated, and often enormous.
    iupac_name String,
    -- The standard InChI and its hash. The hash is the join key for the rest of chemistry.
    inchi String,
    inchikey String,
    formula String,                             -- 'C9H17NO4', Hill order
    -- Both masses are in daltons and are usually equal to eight decimal places: the
    -- monoisotopic mass uses the most abundant isotope of each element and the exact mass the
    -- most abundant isotopologue. Neither is the average molecular weight, which PubChem does
    -- not publish in this file.
    monoisotopic_mass Float64,
    exact_mass Float64,
    parent_cid UInt32,                          -- 0 where the compound is its own parent
    created Date,                               -- when the CID first appeared in PubChem

    -- Full-text search over `title`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(title, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX title_text(title) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(title)) GRANULARITY 1
)
ENGINE = MergeTree
-- No PARTITION BY, as everywhere here. The CID is the key and it is what every join uses.
ORDER BY cid
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

-- The Gene Ontology: the controlled vocabulary biology uses to say what a gene product does
-- (molecular function), in which processes (biological process) and where (cellular component).
-- One row per term of go-basic.obo, the acyclic subset the GO Consortium recommends for analysis.
ATTACH TABLE datasets.go_terms UUID 'ed103be9-8514-54e4-96d3-f68c30ebbf6b'
(
    id String COMMENT 'GO:0008150',
    name String,
    namespace LowCardinality(String) COMMENT 'biological_process, molecular_function or cellular_component',
    definition String,
    definition_refs Array(String) COMMENT 'Sources of the definition: PMIDs, GOC curators, ...',
    is_obsolete Bool,
    replaced_by Array(String),
    consider Array(String) COMMENT 'For obsolete terms: terms to consider instead',
    alt_ids Array(String),
    synonyms Array(Tuple(text String, scope LowCardinality(String))) COMMENT 'scope: EXACT, BROAD, NARROW, RELATED',
    is_a Array(String) COMMENT 'Parent terms',
    relationships Array(Tuple(type LowCardinality(String), target String)) COMMENT 'part_of, regulates, has_part ...',
    xrefs Array(String),
    subsets Array(LowCardinality(String)),
    comment String
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

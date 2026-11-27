# Gene Ontology — the vocabulary of gene function, and what is known about which genes

The Gene Ontology is the controlled vocabulary biology uses to describe what genes do: 48,000
terms in three namespaces — molecular function (what a product does, e.g. "protein kinase
activity"), biological process (what it takes part in, "apoptotic process") and cellular
component (where it is, "mitochondrial inner membrane") — arranged in a graph from specific to
general. The GO Consortium's annotations say which gene products have which terms, and on what
evidence: an experiment, a phylogenetic inference, or an electronic prediction.

## Tables

| Table | Rows | Description |
|---|---|---|
| `go_terms` | ~48 k | every term of go-basic.obo, with definition, synonyms, parents and relationships |
| `go_annotations` | millions | every annotation line of the GO Consortium's GAF release, ~190 species |

Walk the graph with `is_a` (parents) and `relationships` (part_of, regulates, ...); the three roots
are GO:0008150 (biological_process), GO:0003674 (molecular_function) and GO:0005575
(cellular_component). Evidence codes: EXP, IDA, IPI, IMP, IGI, IEP are experimental; IBA, IBD are
phylogenetic; IEA is electronic, the bulk of it.

## Where it comes from

[go-basic.obo](https://purl.obolibrary.org/obo/go/go-basic.obo) and the GAF files listed at
[current.geneontology.org/annotations/gaf](http://current.geneontology.org/annotations/gaf/index.html),
monthly. Not loaded: EBI GOA's `goa_uniprot_all.gaf.gz` (28 GB), the electronic annotation of
every UniProt protein — the GO terms of each protein are also in
`uniprot_proteins.cross_references`.

## Licence

CC BY 4.0. Cite the Gene Ontology Consortium, *The Gene Ontology knowledgebase in 2023*, Genetics.

## Updates

Monthly, on the 3rd; both tables reloaded.

#!/usr/bin/env python3
"""Turn one PubMed XML file into two JSONEachRow streams: citations and references.

    parse.py <pubmed26nNNNN.xml.gz> <out-prefix> [<as-of YYYY-MM-DD>]

writes <out-prefix>.citations.jsonl and <out-prefix>.references.jsonl, and prints
`citations=N deletions=N references=N` on stderr.

JSONEachRow and not TSV, because of the Nested columns. A Nested declared through an
ATTACH TABLE statement stays one Array(Tuple(...)) rather than being flattened into
`authors.last_name` subcolumns, so the dotted spelling matches nothing - and JSONEachRow
drops a field it does not recognise without saying a word. They are written here as arrays
of objects, which is what that type reads. TSV would have been worse: ClickHouse does not
TSV-unescape an array literal before parsing it, so every value containing a quote or a
backslash has to be escaped exactly once, for the literal and not for the line.

The parse is streaming - iterparse, and the element is cleared as soon as it is written out.
A baseline file holds 30,000 citations and some carry a hundred references; holding a file in
memory would be gigabytes for nothing.
"""
import datetime
import gzip
import json
import sys
import xml.etree.ElementTree as ET

MONTHS = {m: i for i, m in enumerate(
    ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'], 1)}
EPOCH = '1970-01-01'


def text(el, path, default=''):
    found = el.find(path)
    if found is None:
        return default
    return ''.join(found.itertext()).strip()


def ymd(el):
    """A <Year>/<Month>/<Day> triple as an ISO date, or '' when there is no usable year.

    Month is a name as often as a number ('Jun', '06'), and Day is frequently absent; a
    missing month or day becomes the first, which is what makes these comparable at all.
    """
    if el is None:
        return ''
    year = text(el, 'Year')
    if not year.isdigit():
        return ''
    month = text(el, 'Month')
    month = MONTHS.get(month[:3].title(), int(month) if month.isdigit() else 1)
    day = text(el, 'Day')
    day = int(day) if day.isdigit() else 1
    try:
        return f'{int(year):04d}-{int(month):02d}-{min(max(day, 1), 31):02d}'
    except (ValueError, TypeError):
        return ''


def pub_date(journal_issue):
    """PubDate, which is not always a date.

    A journal issue may be dated `1975 Jun`, `Winter 1998` or `1975-1976`, and NCBI keeps the
    awkward ones verbatim in a MedlineDate element. Both are returned: the best date that can
    be made of it, and what the record actually said.
    """
    pd = journal_issue.find('PubDate') if journal_issue is not None else None
    if pd is None:
        return '', ''
    medline = text(pd, 'MedlineDate')
    if medline:
        # `1975-1976` or `Winter 1998`: take the first four-digit run as the year.
        year = ''
        for token in medline.replace('-', ' ').split():
            if len(token) == 4 and token.isdigit():
                year = token
                break
        return (f'{year}-01-01' if year else ''), medline
    iso = ymd(pd)
    raw = ' '.join(x for x in (text(pd, 'Year'), text(pd, 'Month'), text(pd, 'Day')) if x)
    return iso, raw


def abstract_of(article):
    """The abstract, with the labels of a structured one kept.

    A structured abstract is several <AbstractText> elements, each with a Label such as
    BACKGROUND or METHODS. Joining them without their labels loses the structure and reads as
    one run-on paragraph; this keeps each section under its own heading.
    """
    node = article.find('Abstract')
    if node is None:
        return ''
    parts = []
    for at in node.findall('AbstractText'):
        body = ''.join(at.itertext()).strip()
        if not body:
            continue
        label = (at.get('Label') or '').strip()
        parts.append(f'{label}: {body}' if label else body)
    return '\n\n'.join(parts)


def authors_of(article):
    out = []
    for a in article.findall('./AuthorList/Author'):
        collective = text(a, 'CollectiveName')
        orcid = ''
        for ident in a.findall('Identifier'):
            if (ident.get('Source') or '').upper() == 'ORCID':
                orcid = (ident.text or '').strip().rsplit('/', 1)[-1]
        affiliations = [text(x, 'Affiliation') for x in a.findall('AffiliationInfo')]
        out.append({
            # A group author has no surname; its name goes where a surname would, so that
            # "who wrote this" is one column rather than two that are never both set.
            'last_name': collective or text(a, 'LastName'),
            'fore_name': text(a, 'ForeName'),
            'initials': text(a, 'Initials'),
            'orcid': orcid,
            'affiliation': affiliations[0] if affiliations else '',
        })
    return out


def mesh_of(citation):
    out = []
    for mh in citation.findall('./MeshHeadingList/MeshHeading'):
        d = mh.find('DescriptorName')
        if d is None:
            continue
        out.append({
            'ui': d.get('UI') or '',
            'term': (d.text or '').strip(),
            'major': 1 if d.get('MajorTopicYN') == 'Y' else 0,
            'qualifiers': [(q.text or '').strip() for q in mh.findall('QualifierName')],
        })
    return out


def ids_of(pubmed_data, article):
    doi = pmc = pii = ''
    for aid in pubmed_data.findall('./ArticleIdList/ArticleId') if pubmed_data is not None else []:
        kind, value = (aid.get('IdType') or '').lower(), (aid.text or '').strip()
        if kind == 'doi' and not doi:
            doi = value
        elif kind == 'pmc' and not pmc:
            pmc = value
        elif kind == 'pii' and not pii:
            pii = value
    # ELocationID carries the same two for records whose publisher deposited them there.
    for el in article.findall('ELocationID'):
        kind, value = (el.get('EIdType') or '').lower(), (el.text or '').strip()
        if kind == 'doi' and not doi:
            doi = value
        elif kind == 'pii' and not pii:
            pii = value
    return doi, pmc, pii


def history_date(pubmed_data, status):
    if pubmed_data is None:
        return ''
    for d in pubmed_data.findall('./History/PubMedPubDate'):
        if d.get('PubStatus') == status:
            return ymd(d)
    return ''


def citation_row(art):
    mc = art.find('MedlineCitation')
    article = mc.find('Article')
    journal = article.find('Journal')
    issue = journal.find('JournalIssue') if journal is not None else None
    pd_iso, pd_raw = pub_date(issue)
    pubmed_data = art.find('PubmedData')
    doi, pmc, pii = ids_of(pubmed_data, article)
    pmid_el = mc.find('PMID')
    return {
        'pmid': int((pmid_el.text or '0').strip()),
        'version': int(pmid_el.get('Version') or 1),
        'status': mc.get('Status') or '',
        'deleted': 0,
        'title': text(article, 'ArticleTitle'),
        # Non-English articles carry NLM's bracketed translation in ArticleTitle and the real
        # title here. For a few tens of thousands ArticleTitle is empty and this is the only one.
        'vernacular_title': text(article, 'VernacularTitle'),
        'abstract': abstract_of(article),
        'coi_statement': text(mc, 'CoiStatement'),
        'journal': text(journal, 'Title') if journal is not None else '',
        'journal_abbrev': text(journal, 'ISOAbbreviation') if journal is not None else '',
        'nlm_id': text(mc, './MedlineJournalInfo/NlmUniqueID'),
        'issn': text(journal, 'ISSN') if journal is not None else '',
        'country': text(mc, './MedlineJournalInfo/Country'),
        'volume': text(issue, 'Volume') if issue is not None else '',
        'issue': text(issue, 'Issue') if issue is not None else '',
        'pages': text(article, './Pagination/MedlinePgn'),
        'pub_date': pd_iso or EPOCH,
        'pub_date_raw': pd_raw,
        'article_date': ymd(article.find('ArticleDate')) or EPOCH,
        'date_completed': ymd(mc.find('DateCompleted')) or EPOCH,
        'date_revised': ymd(mc.find('DateRevised')) or EPOCH,
        'entrez_date': history_date(pubmed_data, 'entrez') or EPOCH,
        'languages': [(x.text or '').strip() for x in article.findall('Language')],
        'publication_types': [(x.text or '').strip()
                              for x in article.findall('./PublicationTypeList/PublicationType')],
        'publication_status': text(pubmed_data, 'PublicationStatus') if pubmed_data is not None else '',
        'doi': doi,
        'pmc': pmc,
        'pii': pii,
        'authors': authors_of(article),
        'mesh': mesh_of(mc),
        'chemicals': [{'registry': text(c, 'RegistryNumber'), 'name': text(c, 'NameOfSubstance')}
                      for c in mc.findall('./ChemicalList/Chemical')],
        'grants': [{'id': text(g, 'GrantID'), 'agency': text(g, 'Agency'), 'country': text(g, 'Country')}
                   for g in article.findall('./GrantList/Grant')],
        'keywords': [''.join(k.itertext()).strip()
                     for kl in mc.findall('KeywordList') for k in kl.findall('Keyword')],
    }


def reference_rows(art, pmid):
    rows = []
    seq = 0
    for ref in art.findall('./PubmedData/ReferenceList/Reference'):
        seq += 1
        ref_pmid = 0
        for aid in ref.findall('./ArticleIdList/ArticleId'):
            if (aid.get('IdType') or '').lower() == 'pubmed':
                try:
                    ref_pmid = int((aid.text or '0').strip())
                except ValueError:
                    ref_pmid = 0
                break
        rows.append({'pmid': pmid, 'seq': seq, 'ref_pmid': ref_pmid,
                     'citation': text(ref, 'Citation')})
    return rows


def main():
    path, prefix = sys.argv[1], sys.argv[2]
    # The date to stamp a withdrawal with. It has to order correctly against the real
    # date_revised values, because that is this table's version column: a citation deleted in
    # one update file and reissued in a later one must end up alive. The caller passes the
    # Last-Modified of the file being read, so the tombstone sorts exactly where the deletion
    # happened rather than always last.
    as_of = sys.argv[3] if len(sys.argv) > 3 else datetime.date.today().isoformat()
    citations = deletions = references = 0
    dump = json.dumps
    with gzip.open(path, 'rb') as src, \
         open(prefix + '.citations.jsonl', 'w', encoding='utf-8') as cf, \
         open(prefix + '.references.jsonl', 'w', encoding='utf-8') as rf:
        for _, el in ET.iterparse(src, events=('end',)):
            if el.tag == 'PubmedArticle':
                row = citation_row(el)
                cf.write(dump(row, ensure_ascii=False) + '\n')
                citations += 1
                for r in reference_rows(el, row['pmid']):
                    rf.write(dump(r, ensure_ascii=False) + '\n')
                    references += 1
                el.clear()
            elif el.tag == 'DeleteCitation':
                # Only the update files carry these, and a withdrawal is a row rather than an
                # absence: a tombstone with a later date_revised supersedes the citation it
                # names, so a reader can tell a retracted PMID from one that never existed.
                for p in el.findall('PMID'):
                    cf.write(dump({'pmid': int((p.text or '0').strip()),
                                   'version': int(p.get('Version') or 1),
                                   'status': 'Deleted', 'deleted': 1,
                                   'date_revised': as_of}, ensure_ascii=False) + '\n')
                    deletions += 1
                    citations += 1
                el.clear()
    sys.stderr.write(f'citations={citations} deletions={deletions} references={references}\n')


if __name__ == '__main__':
    main()

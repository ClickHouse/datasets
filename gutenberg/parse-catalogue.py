import re, sys, json, glob, os
from xml.etree import ElementTree as ET

NS = {'dcterms':'http://purl.org/dc/terms/',
      'pgterms':'http://www.gutenberg.org/2009/pgterms/',
      'rdf':'http://www.w3.org/1999/02/22-rdf-syntax-ns#',
      'dcam':'http://purl.org/dc/dcam/'}

def text(el):
    return (el.text or '').strip() if el is not None else ''

def parse(path):
    try:
        root = ET.parse(path).getroot()
    except Exception:
        return None
    eb = root.find('pgterms:ebook', NS)
    if eb is None: return None
    about = eb.get('{%s}about' % NS['rdf'], '')
    m = re.search(r'(\d+)$', about)
    if not m: return None
    bid = int(m.group(1))

    langs = [text(v) for v in eb.findall('dcterms:language/rdf:Description/rdf:value', NS)]
    subj, lcc = [], []
    for s in eb.findall('dcterms:subject/rdf:Description', NS):
        mo = s.find('dcam:memberOf', NS)
        val = text(s.find('rdf:value', NS))
        res = mo.get('{%s}resource' % NS['rdf'], '') if mo is not None else ''
        (lcc if res.endswith('LCC') else subj).append(val)

    authors, author_years, author_pages = [], [], []
    for role in ('creator','marcrel:edt','marcrel:ctb','marcrel:ill','marcrel:trl'):
        tag = 'dcterms:creator' if role == 'creator' else role.replace('marcrel:', '{http://id.loc.gov/vocabulary/relators/}')
        for ag in (eb.findall('dcterms:creator/pgterms:agent', NS) if role=='creator'
                   else eb.findall('%s/pgterms:agent' % tag, NS)):
            nm = text(ag.find('pgterms:name', NS))
            if not nm or nm in authors: continue
            authors.append(nm)
            b = text(ag.find('pgterms:birthdate', NS)); d = text(ag.find('pgterms:deathdate', NS))
            author_years.append(f"{b}-{d}" if (b or d) else '')
            wp = ag.find('pgterms:webpage', NS)
            author_pages.append(wp.get('{%s}resource' % NS['rdf'], '') if wp is not None else '')

    formats = sorted({text(f.find('dcterms:format/rdf:Description/rdf:value', NS))
                      for f in eb.findall('dcterms:hasFormat/pgterms:file', NS)} - {''})
    ease = text(eb.find('pgterms:marc908', NS))
    em = re.search(r'([\d.]+)', ease)
    return {
      'book_id': bid,
      'title': text(eb.find('dcterms:title', NS)).replace('\r\n',' ').replace('\n',' '),
      'alt_title': text(eb.find('dcterms:alternative', NS)).replace('\n',' '),
      'authors': authors, 'author_years': author_years, 'author_pages': author_pages,
      'language': langs[0] if langs else '',
      'languages': langs,
      'subjects': subj, 'lcc': lcc,
      'bookshelves': [text(b.find('rdf:value', NS)) for b in eb.findall('pgterms:bookshelf/rdf:Description', NS)],
      'type': text(eb.find('dcterms:type/rdf:Description/rdf:value', NS)),
      'issued': text(eb.find('dcterms:issued', NS)),
      'rights': text(eb.find('dcterms:rights', NS)),
      'downloads': int(text(eb.find('pgterms:downloads', NS)) or 0),
      'summary': text(eb.find('pgterms:marc520', NS)),
      'credits': text(eb.find('pgterms:marc508', NS)),
      'reading_ease': float(em.group(1)) if em else None,
      'formats': formats,
    }

out = open(sys.argv[2], 'w')
n = 0
for path in glob.glob(os.path.join(sys.argv[1], '*/*.rdf')):
    r = parse(path)
    if r: out.write(json.dumps(r, ensure_ascii=False) + '\n'); n += 1
out.close()
print(n)

#!/usr/bin/env python3
"""Turn a MediaWiki XML export into TSV: one row a page, current revision.

    lbzip2 -dc dump.xml.bz2 | convert.py <wiki> <dump_date> [<namespaces-out>] > pages.tsv

`pages-meta-current` holds every namespace, not just articles: talk pages, user pages,
templates, categories, modules, help, portals. That is the point of using it rather than
`pages-articles`, and it is where most of the page count and about a third of the bytes are.

iterparse with clear(), because the file is a stream of <page> elements and holding one at a
time is the difference between 200 MB of memory and all of it. The export namespace means
every tag arrives as `{http://…/export-0.11/}page`, so the prefix is stripped once per tag.

If <namespaces-out> is given, the <siteinfo> namespace table is written there as TSV: the
numbers are the same everywhere but the names are per-language, and `Discussioni categoria`
is what namespace 15 is called on the Corsican Wikipedia.

Prints `pages=… bytes=… redirects=…` to stderr at the end.
"""
import sys
import xml.etree.ElementTree as ET


def esc(s):
    if not s:
        return ''
    return (s.replace('\\', '\\\\').replace('\t', '\\t')
             .replace('\n', '\\n').replace('\r', ''))


def tag_of(e):
    t = e.tag
    return t[t.rfind('}') + 1:] if '}' in t else t


def main():
    wiki = sys.argv[1]
    dump_date = sys.argv[2]
    ns_out = sys.argv[3] if len(sys.argv) > 3 else None
    lang = wiki[:-4] if wiki.endswith('wiki') else wiki

    out = sys.stdout
    pages = total = redirects = 0
    namespaces = []

    # `start` as well as `end`, so the root can be cleared of finished children; without it
    # the tree keeps every <page> ever seen and the process grows without bound.
    context = ET.iterparse(sys.stdin.buffer, events=('start', 'end'))
    _, root = next(context)

    for event, elem in context:
        if event != 'end':
            continue
        name = tag_of(elem)

        if name == 'namespace':
            namespaces.append((elem.get('key') or '', (elem.text or '').strip()))
            continue
        if name != 'page':
            continue

        page_id = ns = title = redirect = ''
        rev_id = parent_id = timestamp = user = user_id = comment = ''
        model = fmt = text = ''
        minor = '0'

        for child in elem:
            c = tag_of(child)
            if c == 'title':
                title = child.text or ''
            elif c == 'ns':
                ns = child.text or ''
            elif c == 'id':
                page_id = child.text or ''
            elif c == 'redirect':
                redirect = child.get('title') or ''
            elif c == 'revision':
                for r in child:
                    rc = tag_of(r)
                    if rc == 'id':
                        rev_id = r.text or ''
                    elif rc == 'parentid':
                        parent_id = r.text or ''
                    elif rc == 'timestamp':
                        timestamp = (r.text or '').replace('T', ' ').rstrip('Z')
                    elif rc == 'minor':
                        minor = '1'
                    elif rc == 'comment':
                        comment = r.text or ''
                    elif rc == 'model':
                        model = r.text or ''
                    elif rc == 'format':
                        fmt = r.text or ''
                    elif rc == 'text':
                        text = r.text or ''
                    elif rc == 'contributor':
                        for u in r:
                            uc = tag_of(u)
                            if uc == 'username':
                                user = u.text or ''
                            elif uc == 'ip':
                                user = u.text or ''
                            elif uc == 'id':
                                user_id = u.text or ''

        if page_id and title:
            pages += 1
            total += len(text)
            if redirect:
                redirects += 1
            out.write('\t'.join((
                wiki, lang, dump_date, page_id, ns or '0', esc(title), esc(redirect),
                rev_id or '0', parent_id or '0', timestamp or '1970-01-01 00:00:00',
                esc(user), user_id or '0', minor, esc(comment),
                model or 'wikitext', fmt or 'text/x-wiki',
                str(len(text.encode('utf-8'))), esc(text),
            )) + '\n')

        elem.clear()
        root.clear()

    if ns_out and namespaces:
        with open(ns_out, 'w') as f:
            for key, nsname in namespaces:
                f.write('\t'.join((wiki, lang, dump_date, key, esc(nsname))) + '\n')

    print('pages=%d bytes=%d redirects=%d' % (pages, total, redirects), file=sys.stderr)


if __name__ == '__main__':
    main()

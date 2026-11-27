#!/usr/bin/env python3
"""Flattens one roulez-eco.fr PrixCarburants XML file into four TSV files, verbatim.

    parse.py <file.xml> <out prefix>

writes <prefix>.prices.tsv, .stations.tsv, .outages.tsv and .closures.tsv, and prints the row
count of each. Nothing is converted here - attributes go out as the strings the file holds and
the SQL that reads them does every cast - because the format changed under the same element
names (prices in thousandths of a euro until 2021 and in euros after, timestamps with a space
and microseconds early on and ISO 'T' later), and one place deciding what a value means is
easier to audit than two.

Streams with iterparse and clears each <pdv> once read, so a 390 MB year stays in a few MB.
The declared encoding is ISO-8859-1 and expat honours it; the output is UTF-8.
"""
import sys
import xml.etree.ElementTree as ET


def esc(v):
    if v is None:
        return ''
    return v.replace('\\', '\\\\').replace('\t', '\\t').replace('\n', '\\n').replace('\r', '\\r')


def lit(s):
    # One element of a ClickHouse Array/Tuple literal. TabSeparated does NOT unescape an array
    # field before the array parser reads it (see the repository's loader traps), so this is
    # escaped exactly once, for the literal; tab and newline become \t and \n in the same pass.
    s = (s or '').replace('\\', '\\\\').replace("'", "\\'").replace('\t', '\\t').replace('\n', '\\n').replace('\r', '')
    return "'" + s + "'"


def main():
    src, prefix = sys.argv[1], sys.argv[2]
    names = ('prices', 'stations', 'outages', 'closures')
    out = {k: open(f'{prefix}.{k}.tsv', 'w', encoding='utf-8', newline='\n') for k in names}
    n = dict.fromkeys(names, 0)
    for _, el in ET.iterparse(src, events=('end',)):
        if el.tag != 'pdv':
            continue
        sid = el.get('id', '')
        for p in el.iter('prix'):
            if not p.attrib:
                continue          # <prix/>: a station that reported no price that year
            out['prices'].write('\t'.join(map(esc, (sid, p.get('id'), p.get('nom'), p.get('maj'), p.get('valeur')))) + '\n')
            n['prices'] += 1
        for r in el.iter('rupture'):
            if not r.attrib:
                continue
            out['outages'].write('\t'.join(map(esc, (sid, r.get('id'), r.get('nom'), r.get('debut'), r.get('fin'), r.get('type')))) + '\n')
            n['outages'] += 1
        for f in el.iter('fermeture'):
            if not f.attrib:
                continue
            out['closures'].write('\t'.join(map(esc, (sid, f.get('type'), f.get('debut'), f.get('fin')))) + '\n')
            n['closures'] += 1
        services = '[' + ','.join(lit(s.text) for s in el.iter('service')) + ']'
        ouv = el.find('ouverture')
        hor = el.find('horaires')
        # Opening hours, from 2017 on: one tuple per (day, slot) - day id, closed flag, opens,
        # closes. A day without a slot still gets a tuple, so "closed on Sunday" survives.
        hours = []
        if hor is not None:
            for j in hor.iter('jour'):
                slots = list(j.iter('horaire')) or [None]
                for h in slots:
                    hours.append('(' + ','.join(lit(x) for x in (
                        j.get('id'), j.get('ferme'),
                        h.get('ouverture') if h is not None else '',
                        h.get('fermeture') if h is not None else '')) + ')')
        out['stations'].write('\t'.join([
            esc(sid), esc(el.get('latitude')), esc(el.get('longitude')), esc(el.get('cp')), esc(el.get('pop')),
            esc((el.findtext('adresse') or '').strip()), esc((el.findtext('ville') or '').strip()),
            services,
            esc(ouv.get('debut') if ouv is not None else ''),
            esc(ouv.get('fin') if ouv is not None else ''),
            esc(ouv.get('saufjour') if ouv is not None else ''),
            esc(hor.get('automate-24-24') if hor is not None else ''),
            '[' + ','.join(hours) + ']']) + '\n')
        n['stations'] += 1
        el.clear()
    for f in out.values():
        f.close()
    print(' '.join(f'{k}={v}' for k, v in n.items()))


if __name__ == '__main__':
    main()

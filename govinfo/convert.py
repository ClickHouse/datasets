#!/usr/bin/env python3
"""A directory of BILLSTATUS XML to five TSV streams.

    convert.py <dir of BILLSTATUS-*.xml> <outdir>

writes bills.tsv actions.tsv sponsors.tsv subjects.tsv summaries.tsv, and prints a tally to
stderr.

One XML file is one bill, and everything about it hangs off <bill>: who introduced it, every
action taken on it, the subjects the Congressional Research Service assigned, and the
summaries the CRS wrote at each stage. The five tables are that document normalised, joined
on `bill_id` - "118-hr-1", the congress, the type and the number, which is how a bill is
cited everywhere else.

The summary text arrives as HTML inside CDATA and is kept as it is; extractTextFromHTML()
turns it into prose at query time.
"""
import glob, os, re, sys
import xml.etree.ElementTree as ET


def esc(s):
    if s is None:
        return ''
    return (str(s).replace('\\', '\\\\').replace('\t', '\\t')
                  .replace('\n', '\\n').replace('\r', '\\r'))


def txt(el, path, default=''):
    if el is None:
        return default
    found = el.find(path)
    return (found.text or '').strip() if found is not None and found.text else default


def date_of(s):
    """BILLSTATUS writes a date as 2023-01-25 or 2023-01-25T19:38:00Z."""
    s = (s or '').strip()
    return s[:10] if re.match(r'^\d{4}-\d{2}-\d{2}', s) else ''


def main(indir, outdir):
    files = sorted(glob.glob(os.path.join(indir, '*.xml')))
    n = {'bills': 0, 'actions': 0, 'sponsors': 0, 'subjects': 0, 'summaries': 0}
    skipped = 0
    out = {k: open(os.path.join(outdir, k + '.tsv'), 'w', encoding='utf-8') for k in n}

    for path in files:
        try:
            bill = ET.parse(path).getroot().find('bill')
        except ET.ParseError as e:
            print('%s: %s' % (os.path.basename(path), e), file=sys.stderr)
            continue
        if bill is None:
            continue

        congress = txt(bill, 'congress')
        btype = txt(bill, 'type').lower()
        number = txt(bill, 'number')
        # A handful of BILLSTATUS records are placeholders rather than bills: "Reserved for
        # the Speaker", "Reserved for the Minority Leader", and a few stray records with a
        # title and nothing else. They carry no type and no number, which means they have no
        # identity - eleven of them in the 117th Congress collapse onto the same key - so
        # they are skipped rather than loaded as bill 0 of no chamber.
        if not btype or not number or number == '0':
            skipped += 1
            continue
        bill_id = '%s-%s-%s' % (congress, btype, number)
        key = [bill_id, congress, btype, number]

        actions = bill.find('actions')
        action_items = list(actions.findall('item')) if actions is not None else []
        cosponsors = bill.find('cosponsors')
        cosponsor_items = list(cosponsors.findall('item')) if cosponsors is not None else []
        sponsors = bill.find('sponsors')
        sponsor_items = list(sponsors.findall('item')) if sponsors is not None else []

        subj = []
        subjects = bill.find('subjects')
        if subjects is not None:
            ls = subjects.find('legislativeSubjects')
            if ls is not None:
                subj = [txt(i, 'name') for i in ls.findall('item')]

        laws = bill.find('laws')
        became_law = '1' if laws is not None and len(list(laws)) else '0'
        first_sponsor = sponsor_items[0] if sponsor_items else None

        out['bills'].write('\t'.join([esc(x) for x in key] + [
            esc(txt(bill, 'originChamber')),
            esc(txt(bill, 'title')),
            date_of(txt(bill, 'introducedDate')) or '1900-01-01',
            esc(txt(bill, 'policyArea/name')),
            date_of(txt(bill, 'latestAction/actionDate')) or '1900-01-01',
            esc(txt(bill, 'latestAction/text')),
            esc(txt(first_sponsor, 'bioguideId')),
            esc(txt(first_sponsor, 'fullName')),
            esc(txt(first_sponsor, 'party')),
            esc(txt(first_sponsor, 'state')),
            str(len(cosponsor_items)), str(len(action_items)), str(len(subj)),
            became_law,
            esc(txt(bill, 'updateDate')[:19].replace('T', ' ')) or '1970-01-01 00:00:00',
        ]) + '\n')
        n['bills'] += 1

        for i, a in enumerate(action_items, 1):
            cm = a.find('committees/item')
            out['actions'].write('\t'.join([esc(x) for x in key] + [
                str(i),
                date_of(txt(a, 'actionDate')) or '1900-01-01',
                esc(txt(a, 'text')),
                esc(txt(a, 'type')),
                esc(txt(a, 'sourceSystem/name')),
                esc(txt(cm, 'name')),
            ]) + '\n')
            n['actions'] += 1

        for role, items in (('sponsor', sponsor_items), ('cosponsor', cosponsor_items)):
            for s in items:
                out['sponsors'].write('\t'.join([esc(x) for x in key] + [
                    role,
                    esc(txt(s, 'bioguideId')), esc(txt(s, 'fullName')),
                    esc(txt(s, 'firstName')), esc(txt(s, 'lastName')),
                    esc(txt(s, 'party')), esc(txt(s, 'state')),
                    date_of(txt(s, 'sponsorshipDate')) or '1900-01-01',
                    '1' if txt(s, 'isByRequest') == 'Y' else '0',
                ]) + '\n')
                n['sponsors'] += 1

        for s in subj:
            if s:
                out['subjects'].write('\t'.join([esc(x) for x in key] + [esc(s)]) + '\n')
                n['subjects'] += 1

        summaries = bill.find('summaries')
        if summaries is not None:
            for s in summaries.findall('summary'):
                body = txt(s, 'cdata/text') or txt(s, 'text')
                out['summaries'].write('\t'.join([esc(x) for x in key] + [
                    esc(txt(s, 'versionCode')),
                    date_of(txt(s, 'actionDate')) or '1900-01-01',
                    esc(txt(s, 'actionDesc')),
                    esc(body),
                ]) + '\n')
                n['summaries'] += 1

    for f in out.values():
        f.close()
    print(' '.join('%s=%d' % (k, v) for k, v in n.items())
          + ' files=%d placeholders=%d' % (len(files), skipped), file=sys.stderr)


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])

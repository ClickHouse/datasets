"""Download one quarter of a DB1B table through the TranStats field-selection form.

    python3 form.py <form url> <year> <quarter> <output zip> [<geography>]
    python3 form.py <form url> geographies          prints the geography choices, one per line

The form url carries both of the page's query parameters (gnoyr_VQ and QO_fu146_anzr); without
the second the page renders no form at all.

The form is an ASP.NET page. A download is a postback of the page's own hidden state with every
column ticked, the year and period chosen, and "Prezipped File" (chkDownloadZip) left OFF -
ticking it only redirects to the PREZIP file of the same name, which does not exist before 2000.
BTS then builds the zip while the request waits (about two minutes for a quarter of tickets) and
answers 200 with application/zip. Anything else is an error, and nothing is left at the output
path unless the whole body arrived.

Standard library only; BTS's certificate chain does not verify, as with every other BTS download
in this repository, so verification is off.
"""
import html
import http.cookiejar
import os
import re
import ssl
import sys
import urllib.parse
import urllib.request

url = sys.argv[1]
ctx = ssl.create_default_context()
ctx.check_hostname = False
ctx.verify_mode = ssl.CERT_NONE
opener = urllib.request.build_opener(urllib.request.HTTPSHandler(context=ctx),
                                     urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))
opener.addheaders = [('User-Agent', 'Mozilla/5.0 (compatible; datasets-loader)')]

page = opener.open(url, timeout=300).read().decode('utf-8', 'replace')
form = re.search(r'<form method="post" action="([^"]*)" id="form1"', page)
if not form:
    sys.exit('the page has no download form')
action = urllib.parse.urljoin(url, html.unescape(form.group(1)))

geo = re.search(r'<select[^>]*name="cboGeography"[^>]*>(.*?)</select>', page, re.S)
geographies = [html.unescape(v) for v in re.findall(r'<option[^>]*value="([^"]*)"', geo.group(1))] if geo else []
if sys.argv[2:3] == ['geographies']:
    if not geographies:
        sys.exit('the form has no geography choices')
    print('\n'.join(geographies))
    sys.exit(0)

year, quarter, out = sys.argv[2:5]
geography = sys.argv[5] if len(sys.argv) > 5 else 'All'
if geography not in geographies:
    sys.exit(f'the form does not offer the geography {geography!r}')

data = {}
for tag in re.findall(r'<input[^>]*type="hidden"[^>]*>', page):
    name = re.search(r'name="([^"]+)"', tag)
    value = re.search(r'value="([^"]*)"', tag)
    if name:
        data[name.group(1)] = html.unescape(value.group(1) if value else '')
columns = [n for n in (re.search(r'name="([^"]+)"', t).group(1)
                       for t in re.findall(r'<input[^>]*type="checkbox"[^>]*>', page)) if n.isupper()]
if not columns:
    sys.exit('the form lists no columns')
for c in columns:
    data[c] = 'on'
years = re.findall(r'<option value="(\d{4})"', page)
if year not in years:
    sys.exit(f'the form does not offer {year} (it offers {years[:1]}..{years[-1:]})')
data.update({'cboGeography': geography, 'cboYear': year, 'cboPeriod': quarter, 'btnDownload': 'Download'})

req = urllib.request.Request(action, urllib.parse.urlencode(data).encode(),
                             headers={'Referer': url, 'Content-Type': 'application/x-www-form-urlencoded'})
resp = opener.open(req, timeout=3600)
ctype = resp.headers.get('Content-Type', '')
if resp.status != 200 or 'zip' not in ctype:
    # A geography with no rows that quarter (Delaware has no ticket origins in 1993 Q1) is not an
    # error: the form re-renders with "No data available for Quarter 1 1993" in lblNote. Exit 3
    # says exactly that, so the caller can tell an empty piece from a failed one.
    body = resp.read().decode('utf-8', 'replace')
    note = re.search(r'id="lblNote"[^>]*>([^<]*)', body)
    if note and note.group(1).strip().startswith('No data available'):
        print(f'{year} Q{quarter} {geography}: {note.group(1).strip()}', file=sys.stderr)
        sys.exit(3)
    sys.exit(f'expected a zip, got HTTP {resp.status} {ctype} from {resp.geturl()}'
             + (f' ({note.group(1).strip()})' if note and note.group(1).strip() else ''))
tmp = out + '.tmp'
with open(tmp, 'wb') as f:
    while True:
        block = resp.read(1 << 20)
        if not block:
            break
        f.write(block)
expected = resp.headers.get('Content-Length')
got = os.path.getsize(tmp)
if expected is not None and got != int(expected):
    os.remove(tmp)
    sys.exit(f'short read: {got} of {expected} bytes')
os.replace(tmp, out)
print(f'{year} Q{quarter}: {len(columns)} columns, {os.path.getsize(out)} bytes', file=sys.stderr)

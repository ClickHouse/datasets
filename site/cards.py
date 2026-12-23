"""Draws the social previews: the 1200x630 picture a messenger or a social network shows for a link.

One card per listed dataset - its name, title, size and tags, and the first figure of its README
where it has one - and one for the collection, named `index`. site/install-handlers.sh draws them
from what the server itself knows and stores them in `site.cards`, so nothing is committed and
the figures are as fresh as the last install.
"""
import io, os, re

from PIL import Image, ImageDraw, ImageFont

W, H = 1200, 630
PAD = 64
STATIC = os.path.join('site', 'static')
BG, FG, DIM, LINE = '#000000', '#ffffff', '#a0a0a0', '#3a3a3a'
MAGENTA, ACCENT, YELLOW, RED = '#ff00ff', '#66ccff', '#ffff00', '#ee0000'
_fonts = {}


def font(face, size):
    key = (face, size)
    if key not in _fonts:
        _fonts[key] = ImageFont.truetype(os.path.join(STATIC, 'IoskeleyMono-%s.woff2' % face), size)
    return _fonts[key]


def wrap(text, face, size, width, max_lines):
    """The lines, or None if the text needs more than max_lines or has a word wider than a line."""
    f, lines, cur = font(face, size), [], ''
    for word in text.split():
        if f.getlength(word) > width:
            return None
        trial = (cur + ' ' + word).strip()
        if f.getlength(trial) <= width:
            cur = trial
        else:
            lines.append(cur)
            cur = word
    lines.append(cur)
    return lines if len(lines) <= max_lines else None


def fit(text, face, sizes, width, max_lines):
    """The largest size the text fits at; at the smallest, it is cut with an ellipsis."""
    for size in sizes:
        lines = wrap(text, face, size, width, max_lines)
        if lines:
            return size, lines
    words = text.split()
    while len(words) > 1:
        words.pop()
        lines = wrap(' '.join(words) + '…', face, sizes[-1], width, max_lines)
        if lines:
            return sizes[-1], lines
    return sizes[-1], [text[:int(width / font(face, sizes[-1]).getlength('m')) - 1] + '…']


def mark(draw, x, y, unit):
    """The favicon's bars, without the infinity: at this size the wordmark says the rest."""
    draw.rectangle((x, y, x + 11 * unit - 1, y + 10 * unit - 1), fill=YELLOW)
    for i in range(4):
        draw.rectangle((x + (1 + 2 * i) * unit, y + unit,
                        x + (2 + 2 * i) * unit - 1, y + 9 * unit - 1), fill='#000000')
    draw.rectangle((x + 9 * unit, y + int(4.25 * unit),
                    x + 10 * unit - 1, y + int(5.75 * unit) - 1), fill='#000000')


def figure(dataset):
    """The first figure of the README worth showing: large enough, and not a strip."""
    try:
        with open(os.path.join(dataset, 'README.md'), encoding='utf-8') as fh:
            names = re.findall(r'!\[[^\]]*\]\((images/[^)\s]+\.png)\)', fh.read())
    except OSError:
        return None
    for name in names:
        path = os.path.join(dataset, name)
        if not os.path.isfile(path):
            continue
        with Image.open(path) as im:
            if min(im.size) >= 400 and max(im.size) <= 2.2 * min(im.size):
                return im.convert('RGB')
    return None


def card(name, title, stats, tags, picture=None):
    im = Image.new('RGB', (W, H), BG)
    d = ImageDraw.Draw(im)
    right = W - PAD
    if picture:
        # A square at the right edge, the full height of the card.
        side = min(picture.size)
        left, top = (picture.width - side) // 2, (picture.height - side) // 2
        square = picture.crop((left, top, left + side, top + side)).resize((H, H), Image.LANCZOS)
        im.paste(square.crop((H // 2 - 235, 0, H // 2 + 235, H)), (W - 470, 0))
        right = W - 470 - 40
    width = right - PAD

    mark(d, PAD, 56, 5)
    d.text((PAD + 74, 81), 'ClickHouse datasets', font=font('Bold', 30), fill=MAGENTA, anchor='lm')

    y = 150
    size, lines = fit(name, 'Bold', (84, 72, 60, 50, 42, 34), width, 1)
    d.text((PAD, y), lines[0], font=font('Bold', size), fill=ACCENT)
    y += int(size * 1.35)

    # The figures stand at the bottom, and the title takes what is left between.
    stats_size, stats_lines = fit(stats, 'Bold', (34, 30, 26), width, 2)
    stats_y = 548 - (len(stats_lines) - 1) * int(stats_size * 1.3) - (44 if tags else 0)
    for sizes in ((42,), (38,), (34,), (30,)):
        room = (stats_y - 34 - y) // int(sizes[0] * 1.35)
        size, lines = fit(title, 'Regular', sizes, width, room)
        if not lines[-1].endswith('…'):
            break
    for line in lines:
        d.text((PAD, y), line, font=font('Regular', size), fill=FG)
        y += int(size * 1.35)
    assert y <= stats_y - 22, name

    size, lines, y = stats_size, stats_lines, stats_y
    d.line((PAD, y - 22, right, y - 22), fill=LINE, width=2)
    for line in lines:
        d.text((PAD, y), line, font=font('Bold', size), fill=YELLOW)
        y += int(size * 1.3)
    if tags:
        size, lines = fit(' · '.join(tags), 'Regular', (26, 22), width, 1)
        d.text((PAD, y + 6), lines[0], font=font('Regular', size), fill=DIM)

    out = io.BytesIO()
    im.save(out, 'PNG')
    return out.getvalue()

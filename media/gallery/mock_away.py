"""Mock-ups of "Since your last visit" (Core/Away.lua) as a window after the login instead of a chat line. Asked for
on CurseForge (theAnton81): Guild Tracker showed what happened while you were away in an LDB tooltip. Drawn with the
game's own frame, cut from the reference screenshot, and the widgets of mock_blacklist.py and mock_news.py.

    python media/gallery/mock_away.py  ->  mock/away-a.png  tiles: the counts on top, the names below in two boxes,
                                                            the bank as one line
                                           mock/away-b.png  chronicle: a narrow window in the feed style of
                                                            Info & Log, newest first, grouped by day
                                           mock/away-c.png  no window: a banner under the minimap area that fades,
                                                            its tooltip lists the changes like Guild Tracker,
                                                            changed values in yellow with the old value

Names, items and the guild are made up like Core/Anon.lua. Needs Pillow; src/ and fonts/ are local only.
"""
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

import mock_blacklist as mb
from mock_blacklist import (CLASS, DIM, F_B, F_N, F_S, F_XS, GOLD, GREY, ICON, LINE, WHITE, check, fit,
                            red_button, text_at)
import mock_news as mn
from mock_news import EPIC, JOIN, LEFT, edge, icon, mark_ach, mark_join, mark_level

OUT = mb.OUT
FONT = mb.FONT
F_H = ImageFont.truetype(FONT, 27.5)  # GameFontNormalHuge, the character page's tiles
F_TITLE = ImageFont.truetype(FONT, 16.6)
F_BIG = ImageFont.truetype(FONT, 20)
BACK = (16, 16, 19)
BODY = (26, 23, 18)
UP, DOWN = (255, 209, 0), (255, 140, 50)
TIP_BORDER = (120, 128, 150)
YELLOW = (255, 240, 60)

_ov = Image.open(os.path.join(mb.CROP, "03-overview.png")).convert("RGB")
_char = Image.open(os.path.join(mb.CROP, "14-character.png")).convert("RGB")
LOGO = _ov.crop((1672, 112, 1742, 186))  # the side tab with the guild's emblem

# --- the data: two days away -------------------------------------------------------------------------------
SINCE = "Do., 03.12., 23:40"
AGO = "vor 2 Tagen"
JOINED = [("Ylva Rabenhorst", "hunter", 12, "vor 9 Std."), ("Orla Nordkamm", "mage", 7, "vor 1 Tg."),
          ("Finn Moorweide", "warrior", 21, "vor 1 Tg.")]
LEFT_ = [("Calla Taubnessel", "priest", 34, "hat die Gilde verlassen", "vor 8 Std."),
         ("Dana Glutpfad", "rogue", 17, "entfernt von Alva Abendrot", "vor 1 Tg.")]
RANKS = [("Imke Fuchsbau", "paladin", "Mitglied", "Veteran", True, "vor 5 Std."),
         ("Jorin Zunderfels", "shaman", "Rekrut", "Mitglied", True, "vor 1 Tg.")]
LEVEL60 = [("Alva Abendrot", "druid", "vor 3 Std.")]
LOOT = [("Silas Birkfeld", "mage", "Robe der Arkanmacht", "chest", "Geschmolzener Kern", "gestern"),
        ("Tara Taubnessel", "druid", "Kappe des Cenarius", "head", "Geschmolzener Kern", "gestern"),
        ("Greta Donnerkeil", "hunter", "Gurt des Riesenjägers", "waist", "Geschmolzener Kern", "gestern"),
        ("Finn Moorweide", "mage", "Ring der Leere", "ring", "Scholomance", "vor 1 Tg.")]
LEGACY = [("Pell Quellgrund", "rogue", "Der Schrecken von Stratholme", "vor 6 Std.")]
BANK = {"in": "182", "out": "40", "itemsIn": 27, "itemsOut": 12}


# --- the frame ---------------------------------------------------------------------------------------------
def window(w, h, title, portrait=True):
    """Guildy's frame at w x h: title bar, gold edge and close button cut from the reference screenshot, the body
    in the window's own dark with the light that falls in under the title bar."""
    img = Image.new("RGB", (w, h), BACK)
    top = _ov.crop((18, 18, 1674, 112))       # title bar and the toolbar row under it
    bottom = _ov.crop((18, 798, 1674, 820))
    left, right = 92, 1656 - 1500
    mid = top.crop((960, 0, 1500, top.height))
    band = Image.new("RGB", (w, top.height))
    for x in range(left, w - right, mid.width):
        band.paste(mid, (x, 0))
    band.paste(top.crop((0, 0, left, top.height)), (0, 0))
    band.paste(top.crop((1500, 0, 1656, top.height)), (w - right, 0))
    img.paste(band, (0, 0))
    # sides: the gold edge and the dark body between them
    side_l = _ov.crop((18, 300, 40, 301)).resize((22, h - top.height - bottom.height))
    side_r = _ov.crop((1652, 300, 1674, 301)).resize((22, h - top.height - bottom.height))
    d = ImageDraw.Draw(img)
    d.rectangle((22, top.height, w - 23, h - bottom.height), fill=BODY)
    img.paste(side_l, (0, top.height))
    img.paste(side_r, (w - 22, top.height))
    bot = Image.new("RGB", (w, bottom.height))
    bmid = bottom.crop((960, 0, 1500, bottom.height))
    for x in range(24, w - 40, bmid.width):
        bot.paste(bmid, (x, 0))
    bot.paste(bottom.crop((0, 0, 24, bottom.height)), (0, 0))  # (only the corners: the tab row lies beside them)
    bot.paste(bottom.crop((1656 - 40, 0, 1656, bottom.height)), (w - 40, 0))
    img.paste(bot, (0, h - bottom.height))
    if not portrait:  # the plain corner of the frame instead of the round emblem
        img.paste(top.crop((300, 0, 392, top.height)), (0, 0))
        img.paste(side_l.crop((0, 0, 22, 60)), (0, 40))
    text_at(d, (w / 2, 31), title, F_TITLE, GOLD, "mm")
    return img


def put(canvas, img, x, y, shadow=True):
    if shadow:
        sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
        ImageDraw.Draw(sh).rectangle((x + 6, y + 10, x + img.width + 6, y + img.height + 10), fill=(0, 0, 0, 170))
        sh = sh.filter(ImageFilter.GaussianBlur(12))
        canvas.paste(Image.alpha_composite(canvas.convert("RGBA"), sh).convert("RGB"))
    canvas.paste(img, (x, y))


def box(img, b, title=None, note=None):
    mb.gold_box(img, b)
    d = ImageDraw.Draw(img)
    if title:
        text_at(d, (b[0] + 14, b[1] + 25), title, F_N, GOLD)
        if note:
            text_at(d, (b[0] + 22 + F_N.getlength(title), b[1] + 24), note, F_XS, GREY)


def name(img, x, y, who, cls, font=F_S):
    img.paste(ICON[cls], (round(x), round(y) - 14))
    d = ImageDraw.Draw(img)
    text_at(d, (x + 21, y), who, font, CLASS[cls][0])
    return x + 21 + font.getlength(who)


def rank_mark(d, x, y, up=True, size=20):
    """^ promoted / v demoted, two bars like Info & Log's marks."""
    cx, cy = x + size / 2, y + size / 2
    color = UP if up else DOWN
    s = -1 if up else 1
    for dx, fill in ((1, (0, 0, 0)), (0, color)):
        d.line((cx - 6 + dx, cy - 3 * s + dx, cx + dx, cy + 3 * s + dx), fill=fill, width=2)
        d.line((cx + dx, cy + 3 * s + dx, cx + 6 + dx, cy - 3 * s + dx), fill=fill, width=2)


def left_mark(d, x, y, size=20):
    mark_join(d, x, y, LEFT, plus=False, size=size)


def coin(d, x, y, color=(255, 209, 0)):
    d.ellipse((x + 1, y - 9, x + 11, y + 1), fill=(0, 0, 0))
    d.ellipse((x, y - 10, x + 10, y), fill=color, outline=(120, 90, 20))


def gold_text(d, x, y, amount, sign, color, font=F_S):
    s = f"{sign}{amount}"
    text_at(d, (x, y), s, font, color)
    x += font.getlength(s) + 3
    coin(d, x, y - 1)
    return x + 14


def footer(img, w, h, y):
    d = ImageDraw.Draw(img)
    d.line((34, y - 12, w - 34, y - 12), fill=LINE)
    check(img, 34, y, "Nach jedem Login zeigen", on=True)
    red_button(img, w - 34 - 120, y, 120, "Schließen")
    red_button(img, w - 34 - 120 - 10 - 150, y, 150, "Info & Log öffnen")


# --- A: tiles -----------------------------------------------------------------------------------------------
def variant_a():
    W, H = 980, 600
    win = window(W, H, "Seit deinem letzten Besuch")
    d = ImageDraw.Draw(win)
    text_at(d, (120, 90), f"Silberwacht · zuletzt da {SINCE} · {AGO}", F_S, GREY)
    tiles = [("Beigetreten", "3", "+3 Mitglieder", JOIN), ("Gegangen", "2", "1 entfernt", LEFT),
             ("Befördert", "2", "keine Degradierung", UP), ("Level 60", "1", "jetzt 23 auf 60", GOLD),
             ("Epische Beute", "4", "3 im Geschmolzenen Kern", EPIC)]
    x0, y0, gap = 34, 112, 10
    tw = (W - 2 * x0 - gap * 5) / 6
    for i, (label, big, sub, color) in enumerate(tiles):
        x = round(x0 + i * (tw + gap))
        box(win, (x, y0, round(x + tw), y0 + 92))
        text_at(d, (x + 14, y0 + 22), label, F_XS, GREY)
        text_at(d, (x + 13, y0 + 55), big, F_H, WHITE)
        text_at(d, (x + 14, y0 + 78), fit(sub, F_XS, tw - 24), F_XS, color)
    x = round(x0 + 5 * (tw + gap))
    box(win, (x, y0, W - x0, y0 + 92))
    text_at(d, (x + 14, y0 + 22), "Bankgold", F_XS, GREY)
    gx = gold_text(d, x + 13, y0 + 55, "142", "+", JOIN, F_H)
    del gx
    text_at(d, (x + 14, y0 + 78), "-40 für Reparaturen", F_XS, GREY)

    # two boxes: the people, and what was earned
    by0, by1 = y0 + 106, H - 118
    mid = W // 2 - 5
    box(win, (x0, by0, mid, by1), "Kommen und Gehen", "Klick öffnet die Charakterseite")
    y = by0 + 58
    for who, cls, lvl, when in JOINED:
        mark_join(d, x0 + 12, y - 15, JOIN)
        nx = name(win, x0 + 40, y, who, cls)
        text_at(d, (nx + 8, y), f"{lvl}", F_S, GREY)
        text_at(d, (mid - 14, y), when, F_XS, DIM, "rs")
        y += 26
    for who, cls, lvl, what, when in LEFT_:
        left_mark(d, x0 + 12, y - 15)
        nx = name(win, x0 + 40, y, who, cls)
        text_at(d, (nx + 8, y), fit(what, F_XS, mid - nx - 100), F_XS, GREY)
        text_at(d, (mid - 14, y), when, F_XS, DIM, "rs")
        y += 26
    y += 12
    text_at(d, (x0 + 14, y), "Ränge", F_B, GOLD)
    y += 26
    for who, cls, old, new, up, when in RANKS:
        rank_mark(d, x0 + 12, y - 15, up)
        nx = name(win, x0 + 40, y, who, cls)
        text_at(d, (nx + 10, y), old, F_XS, GREY)
        ax = nx + 14 + F_XS.getlength(old)
        text_at(d, (ax, y), ">", F_XS, DIM)
        text_at(d, (ax + 12, y), new, F_XS, YELLOW)
        text_at(d, (mid - 14, y), when, F_XS, DIM, "rs")
        y += 26

    rx0 = mid + 10
    box(win, (rx0, by0, W - x0, by1), "Erfolge und Beute")
    y = by0 + 58
    for who, cls, when in LEVEL60:
        mark_level(d, rx0 + 12, y - 15)
        nx = name(win, rx0 + 40, y, who, cls)
        text_at(d, (nx + 8, y), "erreicht Level 60", F_S, WHITE)
        text_at(d, (W - x0 - 14, y), when, F_XS, DIM, "rs")
        y += 26
    for who, cls, title, when in LEGACY:
        mark_ach(d, rx0 + 12, y - 15)
        nx = name(win, rx0 + 40, y, who, cls)
        text_at(d, (nx + 8, y), fit(f"[{title}]", F_S, W - x0 - nx - 90), F_S, GOLD)
        text_at(d, (W - x0 - 14, y), when, F_XS, DIM, "rs")
        y += 26
    y += 6
    for who, cls, item, slot, zone, when in LOOT:
        icon(win, slot, rx0 + 12, y - 15)
        edge(d, rx0 + 12, y - 15, 20, EPIC)
        nx = name(win, rx0 + 40, y, who, cls)
        text_at(d, (nx + 8, y), fit(f"[{item}]", F_S, W - x0 - nx - 80), F_S, EPIC)
        text_at(d, (W - x0 - 14, y), when, F_XS, DIM, "rs")
        y += 26

    # the bank in one line
    bb0 = by1 + 10
    box(win, (x0, bb0, W - x0, bb0 + 40))
    text_at(d, (x0 + 14, bb0 + 26), "Bank", F_B, GOLD)
    bx = x0 + 70
    bx = gold_text(d, bx, bb0 + 26, "182", "+", JOIN)
    bx = gold_text(d, bx + 6, bb0 + 26, "40", "-", LEFT)
    text_at(d, (bx + 18, bb0 + 26), "Gegenstände  +27 / -12  ·  am meisten: Großer Trank des Heilers (+8)", F_S, WHITE)
    footer(win, W, H, H - 58)

    canvas = Image.new("RGB", (W + 120, H + 100), BACK)
    put(canvas, win, 60, 40)
    canvas.save(os.path.join(OUT, "away-a.png"))


# --- B: chronicle --------------------------------------------------------------------------------------------
def variant_b():
    W, H = 600, 690
    win = window(W, H, "Seit deinem letzten Besuch")
    d = ImageDraw.Draw(win)
    text_at(d, (120, 90), f"zuletzt da {SINCE} · {AGO}", F_S, GREY)
    # the summary as one coloured line of counts
    y = 128
    x = 34
    for label, color in (("+3 beigetreten", JOIN), ("-2 gegangen", LEFT), ("2 befördert", UP),
                         ("1× Level 60", GOLD), ("4 episch", EPIC)):
        text_at(d, (x, y), label, F_B, color)
        x += F_B.getlength(label) + 16
    y += 24
    text_at(d, (34, y), "Bank", F_B, GREY)
    bx = gold_text(d, 34 + F_B.getlength("Bank") + 10, y, "182", "+", JOIN, F_B)
    bx = gold_text(d, bx + 4, y, "40", "-", LEFT, F_B)
    text_at(d, (bx + 12, y), "· Gegenstände +27 / -12", F_B, GREY)

    feed = [
        ("day", "Heute"),
        ("level", "Alva Abendrot", "druid", "erreicht Level 60", None, "vor 3 Std."),
        ("rank", "Imke Fuchsbau", "paladin", "befördert zu", "Veteran", "vor 5 Std."),
        ("ach", "Pell Quellgrund", "rogue", "", "Der Schrecken von Stratholme", "vor 6 Std."),
        ("left", "Calla Taubnessel", "priest", "hat die Gilde verlassen", None, "vor 8 Std."),
        ("join", "Ylva Rabenhorst", "hunter", "ist beigetreten", None, "vor 9 Std."),
        ("day", "Gestern"),
        ("block", "Geschmolzener Kern · 3 epische Gegenstände", "20:27 - 21:31"),
        ("loot", "Silas Birkfeld", "mage", "", "Robe der Arkanmacht", "chest"),
        ("loot", "Tara Taubnessel", "druid", "", "Kappe des Cenarius", "head"),
        ("loot", "Greta Donnerkeil", "hunter", "", "Gurt des Riesenjägers", "waist"),
        ("day", "Freitag, 04.12."),
        ("rank", "Jorin Zunderfels", "shaman", "befördert zu", "Mitglied", "16:02"),
        ("join", "Orla Nordkamm", "mage", "ist beigetreten", None, "14:40"),
        ("join", "Finn Moorweide", "warrior", "ist beigetreten", None, "11:15"),
        ("kick", "Dana Glutpfad", "rogue", "entfernt von Alva Abendrot", None, "09:58"),
    ]
    b = (34, y + 18, W - 34, H - 82)
    box(win, b)
    y = b[1] + 28
    stripe = False
    for e in feed:
        if e[0] == "day":
            if y > b[1] + 30:
                y += 6
            text_at(d, (b[0] + 12, y), e[1], F_B, GOLD)
            y += 26
            stripe = False
            continue
        if stripe:
            d.rectangle((b[0] + 4, y - 18, b[2] - 4, y + 6), fill=(31, 28, 22))
        stripe = not stripe
        kind = e[0]
        mx, my = b[0] + 12, y - 15
        if kind == "block":
            text_at(d, (b[0] + 14, y), e[1], F_S, (205, 198, 182))
            text_at(d, (b[2] - 12, y), e[2], F_XS, DIM, "rs")
            y += 25
            continue
        indent = 18 if kind == "loot" else 0
        if kind == "join":
            mark_join(d, mx, my, JOIN)
        elif kind in ("left", "kick"):
            left_mark(d, mx, my)
        elif kind == "rank":
            rank_mark(d, mx, my, True)
        elif kind == "level":
            mark_level(d, mx, my)
        elif kind == "ach":
            mark_ach(d, mx, my)
        elif kind == "loot":
            icon(win, e[5], mx + indent, my)
            edge(d, mx + indent, my, 20, EPIC)
        nx = name(win, b[0] + 40 + indent, y, e[1], e[2])
        if kind == "loot":
            text_at(d, (nx + 8, y), f"[{e[4]}]", F_S, EPIC)
        elif kind == "ach":
            text_at(d, (nx + 8, y), fit(f"[{e[4]}]", F_S, b[2] - nx - 90), F_S, GOLD)
        else:
            text_at(d, (nx + 8, y), e[3], F_S, WHITE)
            if e[4]:
                text_at(d, (nx + 12 + F_S.getlength(e[3]), y), e[4], F_S, YELLOW)
        if kind != "loot":
            text_at(d, (b[2] - 12, y), e[5], F_XS, DIM, "rs")
        y += 25
    footer(win, W, H, H - 58)
    canvas = Image.new("RGB", (W + 120, H + 100), BACK)
    put(canvas, win, 60, 40)
    canvas.save(os.path.join(OUT, "away-b.png"))


# --- C: banner and tooltip, like Guild Tracker -----------------------------------------------------------------
def tip(img, x, y, w, rows, title):
    """GameTooltip: black, slightly see-through, grey-blue edge; rows of (left parts, right text)."""
    h = 44 + 21 * len(rows) + 30
    over = Image.new("RGBA", img.size, (0, 0, 0, 0))
    od = ImageDraw.Draw(over)
    od.rounded_rectangle((x, y, x + w, y + h), 5, fill=(6, 6, 14, 238), outline=TIP_BORDER + (255,), width=2)
    img.paste(Image.alpha_composite(img.convert("RGBA"), over).convert("RGB"))
    d = ImageDraw.Draw(img)
    text_at(d, (x + 12, y + 24), title, F_N, WHITE)
    text_at(d, (x + w - 12, y + 24), AGO, F_XS, GREY, "rs")
    ty = y + 50
    for parts, right in rows:
        if parts == "head":
            text_at(d, (x + 12, ty), right, F_XS, GOLD)
            ty += 21
            continue
        tx = x + 12
        for s, c in parts:
            if c in CLASS:
                tx = name(img, tx, ty, s, c, F_XS)
                tx += 6
            else:
                text_at(d, (tx, ty), s, F_XS, c)
                tx += F_XS.getlength(s) + 6
        text_at(d, (x + w - 12, ty), right, F_XS, DIM, "rs")
        ty += 21
    text_at(d, (x + 12, ty + 8), "Klick: Guildy öffnen · Rechtsklick: als gesehen markieren", F_XS, (60, 200, 60))
    return h


def variant_c():
    W, H = 1180, 720
    canvas = Image.new("RGB", (W, H), BACK)
    d = ImageDraw.Draw(canvas)
    # a broker bar along the top edge (TitanPanel, ChocolateBar): Guildy's entry in it
    d.rectangle((0, 0, W, 24), fill=(12, 12, 16))
    d.line((0, 24, W, 24), fill=(70, 66, 58))
    bx = 14
    for label in ("FPS 144", "Lat 38 ms", "Gold 412"):
        text_at(d, (bx, 17), label, F_XS, GREY)
        bx += round(F_XS.getlength(label)) + 26
    logo = LOGO.resize((20, 20))
    canvas.paste(logo, (bx, 2))
    text_at(d, (bx + 26, 17), "Guildy", F_XS, WHITE)
    text_at(d, (bx + 26 + F_XS.getlength("Guildy") + 6, 17), "11 neu", F_XS, YELLOW)
    d.rectangle((bx - 4, 1, bx + 26 + F_XS.getlength("Guildy 11 neu") + 14, 23), outline=(110, 104, 90))

    rows = [
        ("head", "Mitglieder"),
        ([("+", JOIN), ("Ylva Rabenhorst", "hunter"), ("beigetreten, Level 12", WHITE)], "vor 9 Std."),
        ([("+", JOIN), ("Orla Nordkamm", "mage"), ("beigetreten, Level 7", WHITE)], "vor 1 Tg."),
        ([("+", JOIN), ("Finn Moorweide", "warrior"), ("beigetreten, Level 21", WHITE)], "vor 1 Tg."),
        ([("-", LEFT), ("Calla Taubnessel", "priest"), ("hat die Gilde verlassen", WHITE)], "vor 8 Std."),
        ([("-", LEFT), ("Dana Glutpfad", "rogue"), ("entfernt", WHITE)], "vor 1 Tg."),
        ("head", "Ränge und Level"),
        ([("Imke Fuchsbau", "paladin"), ("Rang", GREY), ("Veteran", YELLOW)], "vor 5 Std."),
        ([("Jorin Zunderfels", "shaman"), ("Rang", GREY), ("Mitglied", YELLOW)], "vor 1 Tg."),
        ([("Alva Abendrot", "druid"), ("Level", GREY), ("60", YELLOW)], "vor 3 Std."),
        ([("Orla Nordkamm", "mage"), ("Notiz", GREY), ("Twink von Finn Moorweide", YELLOW)], "vor 1 Tg."),
        ("head", "Gilde"),
        ([("4 epische Gegenstände", EPIC), ("· 1 Vermächtnis", GOLD)], "gestern"),
        ([("Bank", GREY), ("+182 g  -40 g  ·  Gegenstände +27 / -12", WHITE)], ""),
    ]
    tx, ty = bx - 6, 30
    tw = 470
    h = tip(canvas, tx, ty, tw, rows, "Seit deinem letzten Besuch")
    # the hovered change shows the value before, as Guild Tracker does
    hover_y = ty + 50 + 21 * 7
    d.rectangle((tx + 4, hover_y - 15, tx + tw - 4, hover_y + 5), outline=(90, 90, 120))
    small = [("Imke Fuchsbau", WHITE, F_S), ("vorher: Mitglied", GREY, F_XS), ("befördert von Alva Abendrot", GREY, F_XS)]
    mb.tooltip(canvas, tx + tw + 8, hover_y - 22, small, 230)

    # the banner after the login: under the bar, it fades after a few seconds; a click opens the tooltip's list
    bw, bh = 520, 64
    bx0, by0 = 640, 560
    ban = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    od = ImageDraw.Draw(ban)
    od.rounded_rectangle((bx0, by0, bx0 + bw, by0 + bh), 8, fill=(14, 11, 7, 235), outline=(160, 122, 52, 255),
                         width=2)
    canvas.paste(Image.alpha_composite(canvas.convert("RGBA"), ban).convert("RGB"))
    d = ImageDraw.Draw(canvas)
    canvas.paste(LOGO.resize((46, 46)), (bx0 + 10, by0 + 9))
    text_at(d, (bx0 + 66, by0 + 26), "Seit deinem letzten Besuch", F_N, GOLD)
    x = bx0 + 66
    for label, color in (("+3", JOIN), ("-2", LEFT), ("2 befördert", UP), ("1× 60", GOLD), ("4 episch", EPIC),
                         ("Bank +142 g", (205, 198, 182))):
        text_at(d, (x, by0 + 50), label, F_B, color)
        x += F_B.getlength(label) + 14
    text_at(d, (bx0, by0 - 12), "Nach dem Login, mitten im Bild", F_XS, GREY)
    text_at(d, (bx0, by0 + bh + 22), "verschwindet nach 10 Sekunden, ein Klick zeigt die Liste", F_XS, DIM)
    text_at(d, (tx, ty + h + 22), "Guildy in der Leiste: die Liste im Tooltip, gelb was sich geändert hat", F_XS, GREY)
    canvas.save(os.path.join(OUT, "away-c.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    variant_a()
    variant_b()
    variant_c()
    print("mock/away-a.png, away-b.png, away-c.png")

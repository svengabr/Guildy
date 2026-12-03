"""Mock-ups of a guild news feed in Guildy: Forever's server sends no guild news (GetNumGuildNews() is 0, checked
in game 2026-12-03), so Guildy builds them itself. Every Guildy user sees "X receives loot: [item]" for the people
around them (in a raid: everyone's loot) and shares epic or better items, mounts, level 60 and the guild log's
joins. Drawn into the real reference screenshots with the widgets of mock_blacklist.py (cut from the game).

    python media/gallery/mock_news.py  ->  mock/news-a.png  a box in Overview in place of "Kommen und Gehen"
                                           mock/news-b.png  own tab: the feed by day with filters, a raid's loot
                                                            folded into one entry, this week on the right
                                           mock/news-c.png  in the Chat tab: the member list switches to the
                                                            feed, a big drop also as a line in the chat
                                           mock/news-d.png  like Retail's Guild Info: the feed takes the guild
                                                            log's place in Info & Log (the log's entries under
                                                            "Gilde"), with the tab row of 1.23

Names are made up like Core/Anon.lua. Item names and icons are made up too (the icons are cut from the character
page). Needs Pillow; src/ and fonts/ are local only.
"""
import os

from PIL import Image, ImageDraw

import mock_blacklist as mb
from mock_blacklist import (BG, BX0, BX1, BY0, BY1, CLASS, DIM, F_B, F_N, F_S, F_XS, GOLD, GREY, LINE, STRIPE,
                            WHITE, clear_box, clear_toolbar, fit, scrollbar, segmented, tabs, text_at)

OUT = mb.OUT
CROP = mb.CROP
TAB_LABELS = ["Chat", "Mitglieder", "Übersicht", "Ruhmeshalle", "Berufe", "Info & Log", "Ränge", "Bank",
              "Neuigkeiten"]

# item quality colors as the game draws them
EPIC, LEGENDARY, RARE = (163, 53, 238), (255, 128, 0), (0, 112, 221)
ACH = (255, 209, 0)
JOIN, LEFT = (90, 230, 90), (255, 80, 80)

# icons, cut from the character page's gear column (20 px), and the class icons of the members list
_char = Image.open(os.path.join(CROP, "14-character.png")).convert("RGB")
_ROWS = {"head": 291, "neck": 319, "shoulder": 347, "back": 375, "chest": 404, "wrist": 432, "hands": 460,
         "waist": 488, "legs": 516, "feet": 544, "ring": 572, "ring2": 600, "trinket": 628, "weapon": 685,
         "ranged": 741}
ICON = {k: _char.crop((583, y - 11, 604, y + 10)) for k, y in _ROWS.items()}
_ov = Image.open(os.path.join(CROP, "03-overview.png")).convert("RGB")
_chat = Image.open(os.path.join(CROP, "01-chat.png")).convert("RGB")


def icon(img, kind, x, y, size=20):
    """An item icon with the thin quality edge the game puts around loot icons."""
    src = ICON[kind].resize((size, size))
    img.paste(src, (round(x), round(y)))


def edge(d, x, y, size, color):
    d.rectangle((x - 1, y - 1, x + size, y + size), outline=color)


def mark_ach(d, x, y, size=20):
    """Legacy challenge crest, drawn (Forever has no achievements, only legacy challenges, which are
    achievements underneath: GetAchievementInfo, ACHIEVEMENT_EARNED)."""
    cx = x + size / 2
    pts = [(x + 2, y + 2), (x + size - 2, y + 2), (x + size - 2, y + size * 0.55), (cx, y + size - 1),
           (x + 2, y + size * 0.55)]
    d.polygon([(px + 1, py + 1) for px, py in pts], fill=(0, 0, 0))
    d.polygon(pts, fill=(120, 92, 20), outline=ACH)
    d.polygon([(cx, y + 5), (cx + 4, y + 10), (cx, y + 15), (cx - 4, y + 10)], fill=ACH)


def mark_level(d, x, y, size=20):
    """Level 60: the round level badge of the character page, drawn small."""
    d.ellipse((x + 1, y + 1, x + size + 1, y + size + 1), fill=(0, 0, 0))
    d.ellipse((x, y, x + size, y + size), fill=(30, 24, 14), outline=GOLD, width=2)
    text_at(d, (x + size / 2, y + size / 2 + 1), "60", F_XS, GOLD, "mm")


def mark_join(d, x, y, color, plus=True, size=20):
    cx, cy = x + size / 2, y + size / 2
    for dx, fill in ((1, (0, 0, 0)), (0, color)):
        d.rectangle((cx - 6 + dx, cy - 1 + dx, cx + 6 + dx, cy + 1 + dx), fill=fill)
        if plus:
            d.rectangle((cx - 1 + dx, cy - 6 + dx, cx + 1 + dx, cy + 6 + dx), fill=fill)


def mark_mount(d, x, y, size=20):
    """A horseshoe for "new mount", in epic violet."""
    d.arc((x + 3, y + 2, x + size - 3, y + size + 4), 160, 380, fill=(0, 0, 0), width=4)
    d.arc((x + 2, y + 1, x + size - 4, y + size + 3), 160, 380, fill=EPIC, width=4)


# (kind, who, class, text before, link, quality/color, icon, when, day, where)
FEED = [
    ("loot", "Krag Eisenfaust", "warrior", "erbeutet", "Klinge des tosenden Sturms", LEGENDARY, "weapon", "21:48",
     0, "Geschmolzener Kern"),
    ("loot", "Silas Birkfeld", "mage", "erbeutet", "Robe der Arkanmacht", EPIC, "chest", "21:31", 0,
     "Geschmolzener Kern"),
    ("loot", "Tara Taubnessel", "druid", "erbeutet", "Kappe des Cenarius", EPIC, "head", "21:12", 0,
     "Geschmolzener Kern"),
    ("ach", "Alva Abendrot", "priest", "erfüllt die Herausforderung", "Meister: Priester", ACH, None, "21:05", 0, None),
    ("loot", "Greta Donnerkeil", "hunter", "erbeutet", "Gurt des Riesenjägers", EPIC, "waist", "20:44", 0,
     "Geschmolzener Kern"),
    ("loot", "Bodo Felsbart", "warrior", "erbeutet", "Schultern des Zorns", EPIC, "shoulder", "20:27", 0,
     "Geschmolzener Kern"),
    ("mount", "Pell Quellgrund", "rogue", "erbeutet", "Zügel des schnellen Raptors", EPIC, None, "18:02", 0,
     "Zul'Gurub"),
    ("level", "Ylva Immergruen", "priest", "erreicht Stufe 60", None, GOLD, None, "17:40", 0, None),
    ("join", "Arno Moorweide", None, "ist der Gilde beigetreten", None, JOIN, None, "16:10", 0, None),
    ("loot", "Xara Sturmruf", "shaman", "erbeutet", "Totem der Lebenswellen", EPIC, "ranged", "23:12", 1,
     "Stratholme"),
    ("ach", "Nika Quellgrund", "warlock", "erfüllt die Herausforderung", "Erfahren: Hexenmeister", ACH, None, "22:30", 1, None),
    ("level", "Cord Nebelstein", "paladin", "erreicht Stufe 60", None, GOLD, None, "20:15", 1, None),
    ("loot", "Finn Moorweide", "mage", "erbeutet", "Ring der Leere", EPIC, "ring", "19:02", 1, "Scholomance"),
    ("join", "Imke Fuchsbau", None, "ist der Gilde beigetreten", None, JOIN, None, "18:31", 1, None),
]
DAYS = ["Heute", "Gestern", "Vor 2 Tagen"]
FILTERS = [("all", "Alle"), ("loot", "Beute"), ("ach", "Vermächtnis"), ("level", "Stufe 60"), ("guild", "Gilde")]


def kind_mark(img, d, e, x, y, size=20):
    kind, color, ic = e[0], e[5], e[6]
    if kind == "loot":
        icon(img, ic, x, y, size)
        edge(d, x, y, size, color)
    elif kind == "mount":
        d.rectangle((x, y, x + size - 1, y + size - 1), fill=(26, 16, 34))
        mark_mount(d, x, y, size)
        edge(d, x, y, size, EPIC)
    elif kind == "ach":
        mark_ach(d, x, y, size)
    elif kind == "level":
        mark_level(d, x, y, size)
    else:
        mark_join(d, x, y, JOIN)


def who_color(e):
    return CLASS[e[2]][0] if e[2] else (205, 198, 182)


def line(d, x, y, e, font=F_S, maxw=None, short=False):
    """Name in class color, the verb in white, the item link in its quality color; returns the end x."""
    kind, who, cls, verb, link, color = e[:6]
    parts = [(who, who_color(e)), (" " + verb, WHITE)]
    if link:
        parts.append((" ", WHITE))
        parts.append((f"[{link}]", color))
    for s, c in parts:
        if maxw is not None and x + font.getlength(s) > maxw:
            s = fit(s, font, maxw - x)
            text_at(d, (x, y), s, font, c)
            return maxw
        text_at(d, (x, y), s, font, c)
        x += font.getlength(s)
    return x


def base_tab(picked):
    img = mb._members.copy()
    clear_toolbar(img)
    img.paste(mb._info.crop((700, 70, 714, 108)), (1640, 70))
    tabs(img, TAB_LABELS, picked)
    return img


# --- A: a box in Overview ----------------------------------------------------------------------------------
def variant_a():
    """In place of "Kommen und Gehen": the same box, now everything that happened, joins included."""
    img = _ov.copy()
    d = ImageDraw.Draw(img)
    x0, y0, x1, y1 = 588, 556, 1107, 792
    d.rectangle((x0, y0, x1, y1), fill=BG)
    text_at(d, (597, 577), "Neuigkeiten", F_N, GOLD)
    text_at(d, (597 + F_N.getlength("Neuigkeiten") + 12, 577), "Beute ab Episch · Vermächtnis · Stufe 60 · Gilde",
            F_XS, GREY)
    y = 602
    for i, e in enumerate(FEED[:8]):
        if i % 2 == 1:
            d.rectangle((x0 + 2, y - 19, x1 - 26, y + 6), fill=STRIPE)
        kind_mark(img, d, e, 600, y - 16, 18)
        line(d, 624, y, e, F_S, maxw=1010)
        text_at(d, (1068, y), e[7], F_S, GREY, "rs")
        y += 25.3
    scrollbar(img, x1 - 24, 586, 792)
    img.save(os.path.join(OUT, "news-a.png"))


# --- B: own tab --------------------------------------------------------------------------------------------
def variant_b():
    img = base_tab("Neuigkeiten")
    d = ImageDraw.Draw(img)
    segmented(img, 118, 77, FILTERS, "all")
    text_at(d, (1630, 95), "geteilt von 14 Guildy-Nutzern · die letzten 30 Tage", F_S, DIM, "rs")
    clear_box(img)
    split = 1140
    d.line((split, BY0 + 6, split, BY1 - 6), fill=LINE)
    y = 146
    raid = [e for e in FEED if e[8] == 0 and e[9] == "Geschmolzener Kern"]
    shown_raid = False
    last_day = None
    stripe = 0
    for e in FEED:
        if e[8] != last_day:
            last_day = e[8]
            if y > 146:
                y += 8
            text_at(d, (58, y), DAYS[e[8]], F_S, GOLD)
            d.line((58 + F_S.getlength(DAYS[e[8]]) + 10, y - 5, split - 30, y - 5), fill=LINE)
            y += 28
            stripe = 0
        if e[8] == 0 and e[9] == "Geschmolzener Kern":
            if shown_raid:
                continue
            shown_raid = True
            # the raid as one entry: head line, then each item small, the source below
            d.rectangle((BX0 + 3, y - 20, split - 30, y + 26 * len(raid) + 30), fill=(34, 28, 18))
            d.rectangle((BX0 + 3, y - 20, split - 30, y - 20), fill=(120, 96, 40))
            text_at(d, (58, y), "Geschmolzener Kern", F_N, WHITE)
            text_at(d, (58 + F_N.getlength("Geschmolzener Kern") + 12, y), "Schlachtzug · 5 epische Gegenstände, "
                    "1 legendärer", F_S, GREY)
            text_at(d, (1078, y), "20:00 – 21:52", F_S, GREY, "rs")
            y += 28
            for r in raid:
                kind_mark(img, d, r, 76, y - 16, 20)
                line(d, 104, y, r, F_S)
                text_at(d, (1078, y), r[7], F_S, GREY, "rs")
                y += 26
            text_at(d, (104, y + 2), "gesehen von Alva Abendrot, Silas Birkfeld und 2 weiteren Guildy-Nutzern",
                    F_XS, DIM)
            y += 34
            stripe = 0
            continue
        if y > BY1 - 14:
            break
        if stripe % 2 == 1:
            d.rectangle((BX0 + 3, y - 19, split - 30, y + 7), fill=STRIPE)
        kind_mark(img, d, e, 58, y - 16, 20)
        end = line(d, 86, y, e, F_S)
        if e[9]:
            text_at(d, (end + 10, y), e[9], F_S, GREY)
        text_at(d, (1078, y), e[7], F_S, GREY, "rs")
        y += 26.5
        stripe += 1
    scrollbar(img, split - 26, 148, 792)

    # right: this week
    rx = split + 22
    text_at(d, (rx, 140), "Diese Woche", F_N, GOLD)
    stats = [("Epische Gegenstände", "23", EPIC), ("Legendäre", "1", LEGENDARY), ("Neue Reittiere", "4", EPIC),
             ("Stufe 60", "6", GOLD), ("Herausforderungen", "31", ACH), ("Neue Mitglieder", "8", JOIN)]
    y = 174
    for label, n, c in stats:
        text_at(d, (rx, y), label, F_S, WHITE)
        text_at(d, (BX1 - 22, y), n, F_S, c, "rs")
        y += 24
    y += 14
    text_at(d, (rx, y), "Meiste Beute", F_N, GOLD)
    y += 32
    tops = [("Krag Eisenfaust", "warrior", 5), ("Silas Birkfeld", "mage", 4), ("Tara Taubnessel", "druid", 3),
            ("Greta Donnerkeil", "hunter", 3), ("Bodo Felsbart", "warrior", 2)]
    for name, cls, n in tops:
        mb.name_cell(img, rx, y, (name, cls))
        text_at(d, (BX1 - 22, y), str(n), F_S, WHITE, "rs")
        y += 25
    y += 14
    text_at(d, (rx, y), "Woher die Einträge kommen", F_N, GOLD)
    y += 26
    note = ("Der Server von WoW Forever führt keine Gildennachrichten. Guildy-Nutzer teilen, was sie in "
            "ihrer Nähe sehen: im Schlachtzug die Beute aller, sonst ihre eigene. Wer allein ohne Guildy "
            "spielt, fehlt hier.")
    words, cur = note.split(), ""
    for w in words:
        if F_XS.getlength(cur + " " + w) > BX1 - 22 - rx:
            text_at(d, (rx, y), cur.strip(), F_XS, GREY)
            cur, y = "", y + 17
        cur += " " + w
    text_at(d, (rx, y), cur.strip(), F_XS, GREY)
    img.save(os.path.join(OUT, "news-b.png"))


# --- C: in the Chat tab ------------------------------------------------------------------------------------
def variant_c():
    img = _chat.copy()
    d = ImageDraw.Draw(img)
    # the right column: a switch above it, the feed in place of the member list
    x0, y0, x1, y1 = 1282, 116, 1650, 793
    d.rectangle((x0, y0, x1, y1), fill=BG)
    img.paste(mb._info.crop((660, 70, 1290, 108)), (1010, 70))
    img.paste(mb._info.crop((700, 70, 714, 108)), (1640, 70))  # (the members crop there has a button's edge)
    segmented(img, 1290, 77, [("online", "29 online"), ("news", "Neuigkeiten")], "news", pad=26)
    y = 140
    last_day = None
    for e in FEED:
        if e[8] != last_day:
            last_day = e[8]
            if y > 140:
                y += 4
            text_at(d, (1292, y), DAYS[e[8]], F_XS, GOLD)
            d.line((1292 + F_XS.getlength(DAYS[e[8]]) + 8, y - 4, x1 - 26, y - 4), fill=LINE)
            y += 22
        if y > y1 - 30:
            break
        kind_mark(img, d, e, 1292, y - 14, 20)
        text_at(d, (1320, y), fit(e[1], F_S, 230), F_S, who_color(e))
        text_at(d, (x1 - 28, y), e[7], F_XS, GREY, "rs")
        sub = f"[{e[4]}]" if e[4] else e[3]
        text_at(d, (1320, y + 18), fit(sub, F_XS, x1 - 28 - 1320), F_XS, e[5] if e[4] else WHITE)
        y += 44
    scrollbar(img, x1 - 24, 118, 793)
    # a legendary drop also as a line in the chat itself (only for Guildy users, never sent to guild chat)
    d.rectangle((46, 706, 1238, 752), fill=(22, 19, 14))
    ty = 724
    parts = [("21:48 ", (64, 255, 64))]
    xx = 52
    for s, c in parts:
        text_at(d, (xx, ty), s, F_S, c)
        xx += F_S.getlength(s)
    icon(img, "weapon", xx, ty - 15, 18)
    edge(d, xx, ty - 15, 18, LEGENDARY)
    xx += 24
    for s, c in [("Krag Eisenfaust", CLASS["warrior"][0]), (" erbeutet ", WHITE),
                 ("[Klinge des tosenden Sturms]", LEGENDARY), ("  im Geschmolzenen Kern", GREY)]:
        text_at(d, (xx, ty), s, F_S, c)
        xx += F_S.getlength(s)
    text_at(d, (52, ty + 22), "Nur bei dir zu sehen (Guildy), nicht im Gildenchat · ab Legendär oder neues Reittier",
            F_XS, DIM)
    img.save(os.path.join(OUT, "news-c.png"))


# --- D: Info & Log, as Retail's Guild Info ------------------------------------------------------------------
TABS_123 = ["Chat", "Mitglieder", "Ereignisse", "Übersicht", "Berufe", "Bank", "Ruhmeshalle", "Info & Log", "Ränge",
            "Blacklist"]
# the guild log's own entries, now under "Gilde" (kind, who, class, text, when, day)
LOG = [
    ("promote", "Sten Falkenau", None, "befördert Ylva Rabenhorst zu Freund", "15:20", 0),
    ("quit", "Calla Taubnessel", None, "verlässt die Gilde", "12:05", 0),
    ("promote", "Alva Abendrot", "priest", "befördert Jorin Zunderfels zu Offizier", "17:02", 1),
]


def variant_d():
    img = Image.open(os.path.join(CROP, "10-info.png")).convert("RGB")
    tabs(img, TABS_123, "Info & Log")
    d = ImageDraw.Draw(img)
    x0, y0, x1, y1 = 862, 117, 1650, 792
    d.rectangle((x0, y0, x1, y1), fill=BG)
    text_at(d, (870, 138), "Neuigkeiten", F_N, GOLD)
    text_at(d, (1612, 138), "geteilt von 14 Guildy-Nutzern", F_XS, DIM, "rs")
    segmented(img, 870, 150, FILTERS, "all", pad=18)
    # the feed and the log in one list, newest first within each day
    items = [("feed", e, e[8], e[7]) for e in FEED] + [("log", e, e[5], e[4]) for e in LOG]
    items.sort(key=lambda it: (it[2], [-int(p) for p in it[3].split(":")]))
    raid = [e for e in FEED if e[8] == 0 and e[9] == "Geschmolzener Kern"]
    y, last_day, shown_raid, stripe = 206, None, False, 0
    TX, WX = 872, 1610
    for src, e, day, when in items:
        if day != last_day:
            last_day = day
            if y > 206:
                y += 6
            text_at(d, (TX, y), DAYS[day], F_S, GOLD)
            d.line((TX + F_S.getlength(DAYS[day]) + 10, y - 5, WX, y - 5), fill=LINE)
            y += 26
            stripe = 0
        if y > y1 - 12:
            break
        if src == "feed" and e[8] == 0 and e[9] == "Geschmolzener Kern":
            if shown_raid:
                continue
            shown_raid = True
            top = y - 19
            bottom = y + 25 * len(raid) + 22
            d.rectangle((x0 + 3, top, x1 - 30, bottom), fill=(34, 28, 18))
            d.line((x0 + 3, top, x1 - 30, top), fill=(120, 96, 40))
            text_at(d, (TX, y), "Geschmolzener Kern", F_B, WHITE)
            text_at(d, (TX + F_B.getlength("Geschmolzener Kern") + 10, y), "5 episch, 1 legendär", F_S, GREY)
            text_at(d, (WX, y), "20:00 – 21:52", F_S, GREY, "rs")
            y += 25
            for r in raid:
                kind_mark(img, d, r, TX + 14, y - 15, 18)
                line(d, TX + 40, y, r, F_S, maxw=WX - 60)
                text_at(d, (WX, y), r[7], F_S, GREY, "rs")
                y += 25
            text_at(d, (TX + 40, y - 2), "gesehen von Alva Abendrot und 3 weiteren Guildy-Nutzern", F_XS, DIM)
            y += 30
            stripe = 0
            continue
        if stripe % 2 == 1:
            d.rectangle((x0 + 3, y - 19, x1 - 30, y + 6), fill=STRIPE)
        if src == "feed":
            kind_mark(img, d, e, TX, y - 15, 18)
            end = line(d, TX + 26, y, e, F_S, maxw=WX - 60)
            if e[9] and end + 10 + F_S.getlength(e[9]) < WX - 60:
                text_at(d, (end + 10, y), e[9], F_S, GREY)
        else:
            kind = e[0]
            color = {"promote": GOLD, "quit": LEFT}[kind]
            cx, cy = TX + 9, y - 6
            for dx, fill in ((1, (0, 0, 0)), (0, color)):
                if kind == "promote":
                    d.polygon([(cx - 5 + dx, cy + 4 + dx), (cx + 5 + dx, cy + 4 + dx), (cx + dx, cy - 5 + dx)],
                              fill=fill)
                else:
                    d.rectangle((cx - 5 + dx, cy - 1 + dx, cx + 5 + dx, cy + 1 + dx), fill=fill)
            xx = TX + 26
            text_at(d, (xx, y), e[1], F_S, CLASS[e[2]][0] if e[2] else (205, 198, 182))
            text_at(d, (xx + F_S.getlength(e[1]), y), " " + e[3], F_S, WHITE)
        text_at(d, (WX, y), when, F_S, GREY, "rs")
        y += 25.3
        stripe += 1
    scrollbar(img, x1 - 24, 148, 792)
    img.save(os.path.join(OUT, "news-d.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    variant_a()
    variant_b()
    variant_c()
    variant_d()

# Guild news in Info & Log — design

Date: 2026-12-03. Started from Sven: Retail WoW has a guild news feed (achievements, who looted epics, mounts),
could Guildy have one? Forever's server sends no guild news: `QueryGuildNews()` then `GetNumGuildNews()` gave
0 in game (2026-12-03), so Guildy has to build the feed itself from what its users see. Sven: "es wird immer
Lücken geben, aber im Raid wird das gut funktionieren, da der Loot dort sichtbar für Guildy-User ist."

Mock-up of the chosen design: `media/gallery/mock/news-d.png` (script `media/gallery/mock_news.py`,
`variant_d`). Versions A–C in the same folder were the other approaches considered.

## Intent

The guild gets something to look at and talk about: who got the legendary in last night's raid, who finished
a legacy challenge, who reached 60, who joined. It lives where Retail keeps its news: on the guild info page,
next to the message of the day. Guildy's "Info & Log" tab already has that layout (message of the day, guild
info and settings on the left, the guild log on the right), so the guild log on the right becomes the news
feed and keeps its own entries.

## Goals

- The right box of **Info & Log** becomes **Neuigkeiten** (enUS "News"): one list, newest first, grouped by
  day ("Heute", "Gestern", then dates).
- Entries:
  - **Loot**: a guild member looted an item of epic quality or better, or an item that teaches a mount
    (whatever its quality). With item icon, a link-colored name, time and the instance it dropped in. Members
    without Guildy count too: whenever a Guildy user is in a group with them (party, dungeon, raid) the game
    shows their loot lines, and the Guildy user records them (Sven, 2026-12-03). Outside a group the game
    shows no loot of others, so there only the Guildy user's own loot is known.
  - **Legacy challenge**: a Guildy user's character completed a legacy challenge ("Vermächtnis-
    Herausforderung", e.g. "Meister: Druide").
  - **Level 60**: a member reached the top level.
  - **Guild**: the guild log's own entries as today (joined, invited, promoted, demoted, left, removed).
- Loot of one raid evening folds into one block: the instance name, "5 episch, 1 legendär", the time span,
  each item below it, and a small line naming who saw it ("gesehen von Alva Abendrot und 3 weiteren
  Guildy-Nutzern").
- Filter buttons above the list: **Alle · Beute · Vermächtnis · Stufe 60 · Gilde**.
- What one Guildy user learns reaches every Guildy user in the guild, also those who were offline (the same
  summary/offer sync as the blacklist and the bank).

## Non-goals

- No guild chat lines. The feed is only in Guildy's window. (Guildy does not announce level 60 in chat today
  either: one user's choice would speak for all, Game/Ding.lua.)
- No feed in the Chat tab. The chat keeps the member list on its right (Sven).
- No own tab and no Overview box (versions A and B).
- No toys: Forever has no toy box (`C_ToyBox` is missing).
- No achievements of members without Guildy. Forever has no achievements, only legacy challenges, and the
  server answers the achievement comparison (`GetAchievementComparisonInfo` with a target) with the asking
  player's own legacy data: in game a level-<60 non-druid target came back as "Meister: Druide, true,
  18.11.26", Sven's own date, while `GetComparisonStatistic(60)` gave the target's own value (107 vs 78).
- No rare (blue) items, no crafted or bought items.
- No loot of people outside the guild (pug raids): only names in the guild roster are listed.
- No new statistics, titles or Hall of Fame changes here (separate wishes from CurseForge).
- No news from `tools/bnet-sync` in this version. Its `/achievements` could fill legacy challenges of members
  without Guildy for the one user who runs it; a later addition once the feed exists (a challenge seen on
  several characters of the guild with the same timestamp would have to be told apart as one account).

## Anti-goals (a failure even if it works)

- The same drop shows two or more times because several Guildy users saw it.
- A twink shows up with his main's legacy challenge (they count for the whole account).
- The feed looks broken when little is known: the empty state and a feed with only guild log entries must
  look finished (PRODUCT.md, principle 4).
- Older Guildy versions in the guild break or warn because of the new message (protocol stays version 1,
  unknown messages and fields are dropped silently).
- The sync line gets clogged: after a raid the news must not hold up gear, statistics or the bank.

## Constraints

- WoW Forever client, Lua; pure logic in `Core/`, game glue in `Game/`, UI in `UI/`; tests with
  `luajit tests/run.lua`; seven locales (`Locales/*.lua`).
- **Secret values**: `Core/Init.lua` drops every `CHAT_MSG_*` event whose text, sender or guid is secret
  ("instances, encounters"). If Forever hands out the loot lines in a raid as secret, the raid loot — the main
  point of the feed — cannot be read. **This must be checked in game before anything is built** (see "First
  step").
- Loot lines: `CHAT_MSG_LOOT` (text with the item link, looter name). The game's patterns are the globals
  `LOOT_ITEM` ("%s receives loot: %s.") and `LOOT_ITEM_SELF`, plus the `_MULTIPLE` variants for stacks; read
  them from the client, never hard-code a language.
- Quality: from the item link's color or `C_Item.GetItemQualityByID` / `GetItemInfo` (may need the item cache;
  `GET_ITEM_INFO_RECEIVED`). Mount: `C_MountJournal.GetMountFromItem(itemID)` (present in Forever).
- Where: `GetInstanceInfo()` (name, instanceType "raid"/"party"/"none").
- Legacy challenges are achievements underneath (`Blizzard_LegacySystem` uses `GetCategoryList`,
  `GetCategoryNumAchievements`, `GetAchievementInfo`, `ACHIEVEMENT_EARNED`). They count for the whole
  account: `wasEarnedByMe` (13th value of `GetAchievementInfo`) is true on a twink for a challenge only the
  main completed (checked in game 2026-12-03: "Meister: Druide" on a non-druid twink gave `true`). So the
  saved state cannot tell which character earned a challenge; only the moment `ACHIEVEMENT_EARNED` fires
  does (the character playing then earned it).
- Level 60: `Game/Ding.lua` already finds members who just reached the top level by comparing rosters; it
  saves nothing and the first roster of a session only sets the levels to compare with.
- Guild log: `GetGuildEventInfo(i)` gives kind, names and the age in years/months/days/hours, not a clock
  time (`Game/Roster.lua`, `UI/TabInfo.lua`, filter groups in `Core/GuildLog.lua`). Every client reads it from
  the server; it is not synced.
- Sync: the addon channel takes about ten messages in a burst, then one a second (`Game/Sync.lua`). New data
  rides the existing summary (`SUM`) as a digest, and a client that knows more offers its list, as the
  blacklist does (`x` in `SUM`, message `BL`, `Core/Blacklist.lua` Digest/Differs/Ahead/Wire/Apply).
- Time: `ns.Now()` is server time (`GetServerTime`), the same on every client, so times can be compared
  across clients.
- Names in pictures and tests are made up (`Core/Anon.lua`).

- Outside the game: the Battle.net profile API (`tools/bnet-sync`, the author's own script, PRODUCT.md) was
  probed on 2026-12-03 (namespace `profile-forever-eu`, three level-60 members):
  - `/achievements` answers per character with `completed_timestamp` (e.g. "Master Druid 2026-11-30",
    "Master of Alterac Valley 2026-12-02", "Explore Moonglade"), for members with or without Guildy. Being
    account-wide, a twink would carry its main's entries with the same timestamp.
  - `/collections/mounts` lists the mounts, without a date.
  - `/encounters/dungeons` and `/encounters/raids` answer empty on Forever.
  - There is no loot or news endpoint.

## Approaches

| | Where | Trade-off |
|---|---|---|
| A | A box in Overview instead of "Kommen und Gehen" | least work (Overview is a board of boxes), but room for about 8 lines, no raid blocks |
| B | Own tab "Neuigkeiten", feed left, "this week" and top looters right | most room, but one more tab in a row that is already full |
| C | Chat tab: the member list switches to the feed, big drops also as a line in the chat | always in view, but takes the chat's member list (Sven: the chat keeps its members) |
| **D** | **Info & Log: the guild log's box becomes the feed** | **Retail's own place for news; no new tab; the log's entries stay as one filter** |

Sven picked D after asking how Retail splits its guild window: Retail's guild info tab has the message of the
day and guild info on the left and the news on the right, and Guildy's Info & Log already has that layout.

## Design

### Data (Core/News.lua, pure)

`guild.news = { [id] = entry }`, kept for 30 days and at most 400 entries (oldest out first). An entry:

| field | meaning |
|---|---|
| `k` | kind: `"loot"`, `"legacy"`, `"level"` |
| `p` | the member's full name |
| `at` | server time (`ns.Now()`) it happened |
| `i` | loot: item ID; legacy: achievement ID; level: the level reached |
| `q` | loot: quality (4 epic, 5 legendary); `m = true` when the item teaches a mount |
| `z` | loot: instance name as the witness's client names it (localized; shown as sent) |
| `w` | up to 5 names of the Guildy users who saw it (merged) |

The id makes one event one entry, whoever saw it: `kind .. ":" .. nameKey .. ":" .. i .. ":" .. bucket`, the
bucket being `floor(at / 600)` for loot (two witnesses' clocks agree on server time; a drop seen at 21:48:59
and 21:49:02 lands in the same or the next bucket — `Apply` treats an existing loot entry of the same member
and item within 10 minutes as the same and merges `w`), the day for legacy, nothing for level (a member
reaches 60 once).

Guild log entries are not stored here: the tab reads them from the game as today and puts them into the list
at the time "now minus their age".

### Sources (Game/News.lua)

- **Loot**: on `CHAT_MSG_LOOT`, match the text with the client's own loot patterns, take the looter (the
  player for `LOOT_ITEM_SELF`), keep only members of the guild roster, read item ID and quality from the
  link, keep quality ≥ 4 or a mount item. Add the entry with the player as witness, then share it. Every
  Guildy user in the group, dungeon or raid does this, for every guild member in it with or without Guildy;
  the merge keeps one entry with several witnesses.
- **Legacy**: on `ACHIEVEMENT_EARNED(id)` add an entry for the character playing and share it. That moment is
  the only sure sign of who earned it (the saved state counts for the whole account, see Constraints). No
  backfill of challenges completed before: on a twink it would list the main's.
- **Level 60**: where `Game/Ding.lua` announces a member reaching the top level, also add a `level` entry.

### Sync

- `SUM` gets `n = { n = count, m = newest at, s = checksum }` (only in the first slice, like `x`).
- New message `NEWS { e = { entry, ... } }`: one new entry right away (loot, legacy, level), or the whole
  list in messages of about 20 entries when a client is ahead (the blacklist's rule: offer once per pair of
  fingerprints, skip when someone else sent theirs meanwhile).
- After a raid many single `NEWS` messages are queued: they go behind gear, statistics and the bank in the
  line (no front place like `BANK`/`HI`), and the merge makes copies from several witnesses harmless.
- Received entries are checked like the blacklist's: known kind, sane times (not more than an hour in the
  future, not older than 30 days), item IDs and names within limits.

### UI (UI/TabInfo.lua)

- The right box's title becomes "Neuigkeiten", the count at the top right says how many Guildy users shared
  ("geteilt von 14 Guildy-Nutzern"), counted from the witnesses and senders known.
- Filter (`W.Segmented`): Alle · Beute · Vermächtnis · Stufe 60 · Gilde. "Gilde" shows the guild log entries
  as today, with their marks (+ joined, ▲ promoted, – left, …) and colors (`Core/GuildLog.lua`).
- Rows: a 18-px mark (item icon with a quality-colored edge; a drawn mark for legacy, level and guild),
  the name in class color, the text, an item or challenge name in brackets in its color, the instance in grey
  after loot rows, the time on the right. Hovering an item or challenge shows the game's tooltip.
- Day headers as in the mock: "Heute", "Gestern", then the date.
- **Raid block**: loot entries of the same instance with less than two hours between neighbours fold into one
  block (worked out when drawing, not stored): head line with instance, counts by quality and the time span,
  the items below, then the "gesehen von" line from the merged witnesses. A single drop outside a raid stays
  one row.
- Empty state: no news yet → the guild log entries alone, and one grey line explaining that loot and legacy
  challenges come from Guildy users ("Beute und Vermächtnis teilen Guildy-Nutzer, die es sehen.").

### Locales

New strings in all seven languages: the box title, the four filter names (Gilde reuses nothing of the old
five), the row texts ("erbeutet", "erfüllt die Herausforderung", "erreicht Stufe %d"), the block line, the
witness line, the empty line, the shared-by count.

## First step: check in game (before any code)

1. In a dungeon or raid, while someone loots: are loot lines readable? `Core/Init.lua` drops a chat event when
   its text, sender or guid is secret, so the test prints all three, then the text:
   `/run local f=CreateFrame("Frame")f:RegisterEvent("CHAT_MSG_LOOT")f:SetScript("OnEvent",function(_,_,t,n,_,_,_,_,_,_,_,_,_,g)local s=issecretvalue print(s(t),s(n),s(g),t)end)`
   Three times `false` → loot can be read in instances. Any `true` → that event needs its own handling past
   the filter, or the loot part is looked at again with Sven.
2. Do other people's loot lines show in a raid (not only one's own)? The same test answers it.

**Result (Sven, 2026-12-03, five-player dungeon, deDE):** passed. Every line printed `false false false`,
own loot and that of four other group members alike, so the secret filter lets `CHAT_MSG_LOOT` through and
other people's loot arrives. Seen forms: `%s bekommt Beute: %s.` (one item, others), `%s erhält Beute: %sx%d.`
(stack, others), `Ihr erhaltet Beute: %s` (self, no dot in the line seen; match the client's
`LOOT_ITEM_SELF` global, never a hand-written pattern). The chat window showed some of these lines in
another wording ("… geplündert: [X]x"), so what the window shows is no guide: parse the event text only.
Not covered by the test: a raid, and loot handed out during a boss encounter. Both are expected to behave
the same; the builder keeps the secret check on the handler, so a secret line is skipped, never an error.

## Decided by Sven

- Build it from what Guildy users see; gaps are accepted (raids work best).
- Loot of guild members without Guildy counts whenever a Guildy user sees it, in any group, dungeon or raid.
- Version D: in Info & Log, like Retail's guild info.
- The chat keeps its member list; no feed there.
- Legacy challenges instead of achievements (Forever has no achievements and does not post them in chat).

## Left to the builder (Claude's calls, open for correction)

- 30 days and 400 entries as the limits; 10 minutes as the window that merges one drop seen by several
  users; two hours as the gap that ends a raid block.
- The filter row replaces the guild log's five filters (Alle, Beitritte, Austritte, Einladungen, Ränge); the
  guild log's finer filters are gone, "Gilde" shows all of its kinds.
- Mount items count whatever their quality.
- Exact message field names, the checksum, and how many entries fit one `NEWS` message.
- A user who switched sharing off (`settings.share`): their own legacy challenges are not sent; loot they see
  of others is still recorded and sent, but without their name in `w` and not counted in "geteilt von"
  (own data stays theirs, relaying keeps working, as for the rest of the sync).
- Which `ACHIEVEMENT_EARNED` ids count: every achievement the client lists in `GetCategoryList` (Forever has
  the legacy challenges plus some exploration achievements such as "Explore Moonglade").

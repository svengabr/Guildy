# Guild News Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the guild log box of the Info & Log tab into a guild news feed. It shows epic+ and mount loot, legacy challenges, level 60 and the guild log. Guildy users record these entries and share them over the addon channel.

**Architecture:** A pure module `Core/News.lua` holds the store, which keeps one entry per event and merges the witnesses who saw it. The same module parses loot lines, does the wire format and digest, and builds the feed rows (days, raid blocks). `Game/News.lua` turns `CHAT_MSG_LOOT`, `ACHIEVEMENT_EARNED` and Ding's level-60 finding into entries. `Game/Sync.lua` carries them as message `NEWS`, with a digest `n` in `SUM`, the same way as the blacklist (`BL`, `x`). `UI/TabInfo.lua` draws the feed in place of the log box.

**Tech Stack:** Lua 5.1 (WoW Forever client, LuaJIT for tests), the repo's own test lib (`tests/lib.lua`) and stubbed client (`tests/wow.lua`).

**Spec:** `docs/superpowers/specs/2026-12-03-guild-news-design.md` (mock: `media/gallery/mock/news-d.png`)

## Global Constraints

- Pure logic in `Core/` (no game API calls), game glue in `Game/`, UI in `UI/`. Every new file goes into `Guildy.toc`, pure ones also into `tests/lib.lua`'s pure list, and new test files into `tests/run.lua` `FILES`.
- `luajit tests/run.lua` passes after every task (892 tests pass before task 1).
- Protocol stays version 1. Older Guildy versions must drop `NEWS` and `SUM.n` silently (no handler, unknown field).
- Loot patterns come from the client's globals `LOOT_ITEM`, `LOOT_ITEM_MULTIPLE`, `LOOT_ITEM_SELF`, `LOOT_ITEM_SELF_MULTIPLE`. Never hard-code a language. `LOOT_ITEM_PUSHED_*` (quest rewards, crafted, bought) is not read.
- Limits: keep 30 days, at most 400 entries (oldest out first). Loot merge window 600 s. Received time at most 3600 s in the future. At most 5 witnesses (`w`). 20 entries per `NEWS` message. Raid block gap 7200 s.
- Kept: quality ≥ 4 (epic, legendary), or an item for which `C_MountJournal.GetMountFromItem(itemID)` returns a mount, whatever its quality. Only looters in the guild roster.
- Legacy challenges only from `ACHIEVEMENT_EARNED` while playing. No backfill from saved achievement state, because challenges count account-wide.
- `settings.share` off: the player's own loot and own legacy challenges are not sent, and their name is never put in `w`. Loot they see of other members is still recorded and sent.
- Seven locales (`Locales/enUS, deDE, frFR, esES, ruRU, ptBR, koKR`): the same keys everywhere, and placeholders in the same order (`tests/test_locales.lua`).
- Names in tests and pictures are made up (style of `Core/Anon.lua`: "Alva Abendrot", "Pell Quellgrund").
- Commit messages: Conventional Commits, no attribution lines.

## Review Focus

1. **The self loot line without a final period.** The in-game test showed `Ihr erhaltet Beute: [X]` without a dot. The client's format may or may not end in "." and must match both ways (Task 2 test).
2. **An item not in the client's cache.** The quality comes from the link color, which is always there, so recording never waits for the cache. In the feed the name shows as soon as the item data arrives, with no error and no empty row (Task 2 and Task 5 tests).
3. **One drop seen by two users across a bucket boundary** (21:49:59 and 21:50:02) ends up as one entry with two witnesses (Task 1 test).
4. **Broken or hostile entries from other clients:** unknown kind, a time in the future, a name with `|`, ten witnesses, 5000 entries in one message. Each one is dropped or capped, never an error (Task 1 test).
5. **A login on a twink fires no legacy entries.** Only `ACHIEVEMENT_EARNED` adds them (Task 4 test).

---

### Task 1: News store, merge, sharing rules (Core/News.lua)

**Files:**
- Create: `Core/News.lua`
- Modify: `Guildy.toc` (after `Core\GuildLog.lua`), `tests/lib.lua:76` (pure list, after `Core/GuildLog.lua`), `tests/run.lua` (`FILES`, after `test_guildlog.lua`)
- Test: `tests/test_news.lua`

**Interfaces:**
- Produces (`ns.News`):
  - constants `KEEP = 30*86400`, `MAX_ENTRIES = 400`, `MERGE = 600`, `FUTURE = 3600`, `WITNESSES = 5`, `WIRE_ENTRIES = 20`, `BLOCK_GAP = 7200`, `NAME_MAX = 64`
  - `News.Book(guild) -> table` (creates `guild.news`)
  - `News.Id(entry) -> string|nil`: `"loot:"..key..":"..i..":"..floor(at/600)`, `"legacy:"..key..":"..i..":"..floor(at/86400)`, `"level:"..key..":"..i` (key = `ns.Names.Key(p)`)
  - `News.Add(book, entry, now) -> stored|nil, changed:boolean`: validates, merges, prunes. Entry fields per spec: `k p at i q m z w`.
  - `News.Apply(book, list, now) -> changed:boolean` (looks at most at 2000 items of a list)
  - `News.Prune(book, now)`
  - `News.Sorted(book) -> { entry, ... }`, newest `at` first, ties by id
  - `News.Item(entry) -> table` (the wire fields only), `News.Wire(book) -> { {item,...}, ... }`, 20 per list, in id order
  - `News.Digest(book) -> { n, m, s }`: count, newest `at`, `s = (Σ at + Σ #w) % 2147483647`
  - `News.Differs(mine, theirs) -> boolean`, `News.Ahead(mine, theirs) -> boolean`: the same rules as `Blacklist.Differs` and `Blacklist.Ahead`
  - `News.SharedBy(book) -> number`: distinct witness names (by `ns.Names.Key`)

- [ ] **Step 1: Write the failing tests** in `tests/test_news.lua` (`local ns = T.pureNs()`, `NOW = 1800000000`):
  - "keeps one loot entry for a drop seen by two users across a bucket boundary": add `{k="loot",p="Alva Abendrot",at=NOW-1,i=19019,q=5,z="Geschmolzener Kern",w={"Pell Quellgrund"}}` (NOW-1 = last second of a bucket), then the same with `at=NOW+2` (next bucket) and `w={"Ylva Sturmwind"}`. Expect: 1 entry, `at == NOW-1`, `w == {"Pell Quellgrund","Ylva Sturmwind"}`, second call `changed == true`. A third add from the same witness gives `changed == false`.
  - "keeps two drops of the same item eleven minutes apart": two entries.
  - "keeps legacy once per member and day, level once per member": legacy id 61504 twice on one day gives 1 entry, `level` 60 twice a week apart gives 1 entry.
  - "drops what it cannot trust" (Review Focus 4): unknown `k`; `at = NOW + 3601`; `at = NOW - 31*86400`; `p` with `|`; `p` longer than 64; loot with `q = 3` and no `m`; `i = 0`, `i = 1.5`, a level `i = 300`; `z` with `|`. Each gives nil and no entry. `q = 2, m = true` is kept. `w` with ten names keeps the first 5. `Apply` of 5000 valid items looks at 2000, and the store then holds 400.
  - "prunes to 30 days and 400 entries, oldest first".
  - "digest changes when a witness is merged; Ahead/Differs as the blacklist": the digest differs after the second witness. `Ahead({n=2,m=5,s=1},{n=1,m=5,s=9}) == true`, `Ahead({n=1,m=4,s=0},{n=9,m=5,s=0}) == false`.
  - "wires 20 entries a message and takes them back": 45 entries give 3 lists (20, 20, 5). Applying them to an empty store gives the same `Digest`.
  - "counts distinct witnesses": `SharedBy` with "Pell Quellgrund" twice (different case) and "Ylva Sturmwind" gives 2.

- [ ] **Step 2: Run them to see them fail.** Run `luajit tests/run.lua`. Expected: FAIL `test_news.lua: ... attempt to index field 'News' (a nil value)`.

- [ ] **Step 3: Implement `Core/News.lua`** with the interfaces above. The header comment names the store shape as in the spec.
  - Merge in `Add`: when the id is unknown and `k == "loot"`, look for an entry with the same `ns.Names.Key(p)` and `i` whose `|at - entry.at| <= MERGE`. If one exists, keep the smaller `at` (re-key it under its id) and union `w` (keep the order, cap at 5, compare by `ns.Names.Key`).
  - Validation as in `Blacklist`:
    - `p` and `z` are strings without `|`, at most 64 bytes long.
    - `i` is an integer: 1..10^7, or 1..200 for `level`.
    - `q` is an integer 0..7, `m` is `true` or nil.

- [ ] **Step 4: Run the tests.** Run `luajit tests/run.lua`. Expected: all pass.

- [ ] **Step 5: Commit**
  ```bash
  git add Core/News.lua tests/test_news.lua Guildy.toc tests/lib.lua tests/run.lua
  git commit -m "feat(news): store for guild news with merged witnesses"
  ```

### Task 2: Reading loot lines (Core/News.lua)

**Files:**
- Modify: `Core/News.lua`, `Core/Upgrades.lua:254` (export the local `Pattern` as `Upgrades.Pattern`; it already handles `%1$s` and `%%`. No change in behavior.)
- Test: `tests/test_news.lua`

**Interfaces:**
- Consumes: `ns.Upgrades.Pattern(fmt) -> pattern, order` (move `Core\News.lua` after `Core\Upgrades.lua` in toc and pure list if needed; Upgrades is already before Blacklist)
- Produces:
  - `News.ParseLoot(text, formats) -> { self = boolean, name = string|nil, link = string, count = number }|nil`. `formats = { item, multiple, self, selfMultiple }` are the four client format strings, each may be nil.
  - `News.LinkInfo(link) -> itemID:number|nil, quality:number|nil, name:string|nil`. The quality comes from the link's color: `9d9d9d`=0, `ffffff`=1, `1eff00`=2, `0070dd`=3, `a335ee`=4, `ff8000`=5, `e6cc80`=6, case ignored.

- [ ] **Step 1: Write the failing tests**, using the deDE formats seen in game (`item = "%s bekommt Beute: %s."`, `multiple = "%s erhält Beute: %sx%d."`, `self = "Ihr erhaltet Beute: %s."`, `selfMultiple = "Ihr erhaltet Beute: %sx%d."`), and an epic link `"|cffa335ee|Hitem:19019::::::::60:::::|h[Donnerzorn]|h|r"`:
  - "reads another member's loot": `ParseLoot("Alva Abendrot bekommt Beute: "..link..".", F)` gives `{self=false,name="Alva Abendrot",link=link,count=1}`.
  - "reads a stack": `"Alva Abendrot erhält Beute: "..link.."x4."` gives `count = 4`.
  - "reads own loot with and without the final period" (Review Focus 1): `"Ihr erhaltet Beute: "..link` and the same text with "." both give `{self=true,name=nil,count=1}`. The same works when the format has no final ".".
  - "takes a format with numbered arguments": `item = "%2$s für %1$s."` reads the name and the link in the right order.
  - "ignores other lines": `"Euer Anteil an der Beute ist 2 Silber."`, a nil text, and formats all nil each give nil.
  - "reads item ID, quality and name from the link" (Review Focus 2): `LinkInfo(link)` gives `19019, 4, "Donnerzorn"`. The color `FF8000` gives 5, a link without a color gives quality nil, and `LinkInfo("x")` gives nil.

- [ ] **Step 2: Run them to see them fail.** Run `luajit tests/run.lua`. Expected: FAIL in "reads another member's loot" (`ParseLoot` nil).

- [ ] **Step 3: Implement `ParseLoot` and `LinkInfo`.** Strip one trailing "." from the format and from the text before matching. Try the multiple forms before the single ones, because a single-form `(.+)` would also swallow "x4".

- [ ] **Step 4: Run the tests.** Run `luajit tests/run.lua`. Expected: all pass (Upgrades tests unchanged).

- [ ] **Step 5: Commit**
  ```bash
  git add Core/News.lua Core/Upgrades.lua tests/test_news.lua Guildy.toc tests/lib.lua
  git commit -m "feat(news): read loot lines with the client's own formats"
  ```

### Task 3: Feed rows: filter, days, raid blocks (Core/News.lua)

**Files:**
- Modify: `Core/News.lua`
- Test: `tests/test_news.lua`

**Interfaces:**
- Consumes: `News.Sorted`, `ns.GuildLog.Group(kind)`
- Produces:
  - `News.FILTERS = { "all", "loot", "legacy", "level", "guild" }`
  - `News.Counts(entries, logLines) -> { all, loot, legacy, level, guild }`
  - `News.Feed(entries, logLines, filter, dayOf) -> rows`. `entries` comes from `Sorted`. `logLines = { { kind, text, at }, ... }` (at = server time). `dayOf(at) -> comparable day value` (the UI passes a local-date function; tests pass `floor(at/86400)`). Rows, newest first:
    - `{ row = "day", day = d, at = at }` before the first row of each day
    - `{ row = "entry", e = entry }`: legacy, level, or a loot entry standing alone
    - `{ row = "block", z = name, first = at, last = at, q4 = n, q5 = n, mounts = n }` followed by `{ row = "item", e = entry }` per loot entry (newest first), then `{ row = "seen", w = { names } }` (the union of the block's witnesses, in order of first appearance)
    - `{ row = "log", line = line }`

- [ ] **Step 1: Write the failing tests:**
  - "folds a raid evening into one block": six loot entries with `z = "Geschmolzener Kern"`, 20 minutes apart, `q` = 4,4,4,4,4,5, witnesses spread over three names. The result is `day`, `block` (`q4=5, q5=1, first` = the oldest `at`, `last` = the newest), 6 `item` rows, then `seen` with the 3 names.
  - "starts a new block after two hours": two loot pairs of the same `z`, 2 h 1 min apart, give two blocks.
  - "keeps a single drop as its own row": one loot entry gives a row `entry`, not a `block`.
  - "mixes guild log lines and news by time, with day headers": a log line yesterday, a level entry today. The rows are `day(today)`, `entry`, `day(yesterday)`, `log`.
  - "filters": `"loot"` keeps only blocks, items, seen rows and loot entries; `"guild"` keeps only log rows; `"legacy"` and `"level"` their kind. Day headers appear only above rows that remain.
  - "counts per filter": `Counts` over 2 loot, 1 legacy, 1 level and 3 log lines gives `{all=7,loot=2,legacy=1,level=1,guild=3}`.
  - "gives no rows for nothing": `Feed({}, {}, "all", f)` gives `{}`.

- [ ] **Step 2: Run them to see them fail.** Run `luajit tests/run.lua`. Expected: FAIL (`Feed` nil).

- [ ] **Step 3: Implement `Counts` and `Feed`.** Merge the entries and the log lines by `at` (newest first). A block is a run of two or more loot entries in a row with the same `z` (non-nil), each less than `BLOCK_GAP` from its neighbour. A block's day is the day of its newest item.

- [ ] **Step 4: Run the tests.** Run `luajit tests/run.lua`. Expected: all pass.

- [ ] **Step 5: Commit**
  ```bash
  git add Core/News.lua tests/test_news.lua
  git commit -m "feat(news): feed rows with day headers and raid blocks"
  ```

### Task 4: Sharing and sources in the game (Game/Sync.lua, Game/News.lua)

**Files:**
- Create: `Game/News.lua` (toc after `Game\Ding.lua`)
- Modify:
  - `Game/Sync.lua`: header comment; add `newsMessages`, `newsOffered`, `Sync.ShareNews`, `OnNews`; `SendSummary`'s `full.n`; `SendSummarySlice` sends `n` with the first slice only, like `x`; add the offer in `OnSummary` after the blacklist block; `HANDLERS.NEWS`
  - `Core/Init.lua` `HANDLERS`: `CHAT_MSG_LOOT`, `ACHIEVEMENT_EARNED`
  - `Game/Ding.lua` `Announce`: call `ns.GameNews.OnLevel(m)` right after `announced[m.key] = true`, before the setting check
- Test: `tests/test_newsflow.lua` (in `tests/run.lua` `FILES` after `test_blacklistflow.lua`)

**Interfaces:**
- Consumes: everything from Tasks 1–3; `ns.Roster.Find(name)` (fields `fullName`, `key`); `ns.Settings().share`; `ns.PlayerName()`; `ns.Now()`
- Produces:
  - `Sync.ShareNews(entries|nil)`: the given entries in one `NEWS {e = items}`, or without entries the whole store as `News.Wire` lists. Queued like `BL`, not in front.
  - Received `NEWS` → `News.Apply(News.Book(guild), data.e, ns.Now())`; on change `ns.Fire("NEWS")`; ignored while `ns.Anon.on`.
  - `SUM` offer: when `whole and type(data.n) == "table"` and `News.Differs` and `News.Ahead` hold, and `newsOffered[senderKey] ~= pair`, then after `12 + random*8` s, unless another `NEWS` was seen meanwhile, `Sync.ShareNews()`.
  - `GameNews.OnLoot(text)`: parse → member in roster (self: `ns.PlayerName()`) → `LinkInfo` (quality; if nil, `C_Item.GetItemQualityByID`) → mount check → keep q ≥ 4 or mount. Then `z` = `GetInstanceInfo()` name when the instance type is not `"none"`, else nil. `w` = `{ PlayerName }` only with share on → `News.Add` → `Fire("NEWS")` → `ShareNews({entry})`, except own loot with share off (stored, not sent).
  - `GameNews.OnAchievement(id)`: needs a name from `GetAchievementInfo(id)`; adds `{k="legacy", p=own fullName, at=Now, i=id}`; shared only with share on.
  - `GameNews.OnLevel(m)`: adds `{k="level", p=m.fullName or m.name, at=Now, i=ns.Census.MAX_LEVEL}` and shares it. With share off, the witness is left out if it is the player; others' level-ups are still sent.
  - All three check `ns.AnySecret` on their inputs, run under `ns.SafeCall`, and do nothing outside a guild.

- [ ] **Step 1: Write the failing flow tests** in `tests/test_newsflow.lua`, built like `tests/test_blacklistflow.lua` (same `Setup`, `Messages`, `Receive`). Setup stubs: `env.LOOT_ITEM` etc. with the deDE formats, `env.GetInstanceInfo = function() return "Geschmolzener Kern", "raid" end`, `env.C_MountJournal = { GetMountFromItem = function(id) return id == 13335 and 1 or nil end }`, `env.GetAchievementInfo = function(id) return id, "Meister: Druide" end`. Roster member "Makira Farron" as the looter.
  - "records an epic another member looted and sends one NEWS": `Fire("CHAT_MSG_LOOT", "Makira Farron bekommt Beute: "..epic..".", "Makira Farron")`. Expect one entry with `p = "Makira Farron"`, `q = 4`, `z = "Geschmolzener Kern"`, `w = {"Ran Fred"}`, and `#Messages("NEWS") == 1`.
  - "ignores rare items, non-members and pushed items": a blue link, `"Fremder Name bekommt Beute: ..."`, and a `LOOT_ITEM_PUSHED_SELF` line each give no entry and no message.
  - "counts a mount whatever its quality": a green link of item 13335 gives an entry with `m = true`.
  - "keeps own loot and own challenges at home with sharing off": with `share = false`, an own epic and `Fire("ACHIEVEMENT_EARNED", 61504)` are stored but send no `NEWS`. Another member's epic is sent with `w = {}`.
  - "adds no challenge at login" (Review Focus 5): after `PLAYER_LOGIN` and a roster update, with `GetAchievementInfo` reporting every challenge as done, the store has no `legacy` entry.
  - "adds level 60 where the banner comes": a roster update moving "Makira Farron" from level 59 to 60 gives one `level` entry and one `NEWS`. A second roster update adds nothing.
  - "takes in received news and merges a second witness": `Receive("NEWS", {e = {item}}, "Au Tsch")` adds it and fires `NEWS`. The same drop from another sender 3 s later leaves one entry with two witnesses.
  - "carries a digest in the summary and offers the list once to one who knows less": `SendSummary` gives a `SUM` with `n.n` equal to the count. Receiving a `SUM` with `n = {n=0,m=0,s=0}` from "Au Tsch" makes `RunTimers` send the whole list once, and the same `SUM` again sends nothing.
  - "an older Guildy's summary without n gets no news": no `NEWS` follows.

- [ ] **Step 2: Run them to see them fail.** Run `luajit tests/run.lua`. Expected: FAIL in `test_newsflow.lua` (`GameNews` nil / no `NEWS` messages).

- [ ] **Step 3: Implement** `Game/News.lua`, the `Sync` additions, the `Init` handlers and the `Ding` call, following the Interfaces block.

- [ ] **Step 4: Run the tests.** Run `luajit tests/run.lua`. Expected: all pass, including `test_bankflow.lua` and `test_scale.lua`. The `SUM` is a little longer, so check that the slice counts in those tests did not change. If one did, `n` belongs in the first slice only.

- [ ] **Step 5: Commit**
  ```bash
  git add Game/News.lua Game/Sync.lua Game/Ding.lua Core/Init.lua Guildy.toc tests/test_newsflow.lua tests/run.lua
  git commit -m "feat(news): record loot, legacy challenges and level 60 and share them"
  ```

### Task 5: The feed in Info & Log, and locales (UI/TabInfo.lua, Locales/*)

**Files:**
- Modify: `UI/TabInfo.lua` (log box → news box), `Locales/enUS.lua`, `deDE.lua`, `frFR.lua`, `esES.lua`, `ruRU.lua`, `ptBR.lua`, `koKR.lua`
- Test: the existing `tests/smoke.lua`, `tests/test_shotsall.lua` and `tests/test_locales.lua` must pass; add one case to `tests/test_newsflow.lua`

**Interfaces:**
- Consumes: `News.Feed`, `News.Counts`, `News.FILTERS`, `News.SharedBy`, `News.Sorted`, `News.Book`; event `"NEWS"`; the existing `EventLines()` (add `at = ns.Now() - ago*86400` to each line, nil `ago` → `at = 0`), `Mark(row)` and `ns.GuildLog.Color`.
- Produces: locale keys (enUS / deDE):
  - `NEWS_TITLE` "News" / "Neuigkeiten"
  - `NEWS_ALL` "All" / "Alle"
  - `NEWS_LOOT` "Loot" / "Beute"
  - `NEWS_LEGACY` "Legacy" / "Vermächtnis"
  - `NEWS_LEVEL` "Level 60" / "Stufe 60"
  - `NEWS_GUILD` "Guild" / "Gilde"
  - `NEWS_LOOTED` "%s looted %s" / "%s erbeutet %s"
  - `NEWS_LEGACY_DONE` "%s completed the challenge %s" / "%s erfüllt die Herausforderung %s"
  - `NEWS_LEVEL_REACHED` "%s reached level %d" / "%s erreicht Stufe %d"
  - `NEWS_EPIC` "%d epic" / "%d episch"
  - `NEWS_LEGENDARY` "%d legendary" / "%d legendär"
  - `NEWS_MOUNTS` "%d mount" / "%d Reittier"
  - `NEWS_SEEN` "seen by %s" / "gesehen von %s"
  - `NEWS_SEEN_MORE` "seen by %s and %d more Guildy users" / "gesehen von %s und %d weiteren Guildy-Nutzern"
  - `NEWS_SHARED_BY` "shared by %d Guildy users" / "geteilt von %d Guildy-Nutzern"
  - `NEWS_TODAY` "Today" / "Heute"
  - `NEWS_YESTERDAY` "Yesterday" / "Gestern"
  - `NEWS_HINT` "Loot and legacy challenges are shared by Guildy users who see them." / "Beute und Vermächtnis teilen Guildy-Nutzer, die es sehen."
  - `NEWS_NONE` "Nothing of this kind yet." / "Noch nichts dieser Art."

  Translate the other five languages in the same tone as their neighbours in each file. Remove `EVENT_LOG`, `LOG_ALL`, `LOG_JOIN`, `LOG_LEFT`, `LOG_INVITE`, `LOG_RANK`, `LOG_ENTRIES`, `LOG_SHOWN` and `LOG_NONE` from all seven files only if `grep -rn` finds no other use. Keep `LOG_FILTER_COUNT` for the filter counts.

- [ ] **Step 1: Write the failing test** in `tests/test_newsflow.lua`: "shows the feed in Info & Log". Select the tab with `ns.UI.SelectTab("info")` after the earlier cases filled the store. Then read the view's list items (`view.Log` items as given to `SetItems`):
  - The first row is `row == "day"`.
  - A `block` row with `z == "Geschmolzener Kern"` is there.
  - The title text is `L.NEWS_TITLE`.
  - Switching the filter to `"guild"` leaves only `log` rows.
  - Firing `ns.Fire("NEWS")` after another `Receive` redraws with one row more.

  An item with no cached name (Review Focus 2): `GetItemInfo` returns nil for it, and its row text holds `"[item:19019]"` without an error.

- [ ] **Step 2: Run it to see it fail.** Run `luajit tests/run.lua`. Expected: FAIL (the title is still `L.EVENT_LOG`, there are no `day` rows).

- [ ] **Step 3: Rebuild the right box of `UI/TabInfo.lua`** as in the mock (`media/gallery/mock/news-d.png`):
  - title `L.NEWS_TITLE`; top right `NEWS_SHARED_BY` when `SharedBy > 0`
  - `W.Segmented` over `News.FILTERS`, labels with counts via `LOG_FILTER_COUNT` (not on "all")
  - `W.ScrollList` with 18-px rows, one row template that switches by `row`:
    - day: gold text `NEWS_TODAY`, `NEWS_YESTERDAY` or `date("%d.%m.", at)`
    - entry/item: an 16-px icon (`C_Item.GetItemIconByID` or `GetItemIcon`) with a quality-colored edge for loot. The other kinds get the drawn mark, with new shapes for legacy and level in `MARKS`.
    - text: the name in class color (`RAID_CLASS_COLORS[Roster.Find(p).classFile]`) through `ns.Anon.Name`, plus the item or challenge name in brackets, colored by quality. The challenge name is `select(2, GetAchievementInfo(i))`.
    - the instance in grey after loot rows; `date("%H:%M", at)` on the right
    - item rows in a block are indented 12 px
    - block: instance plus the counts, and the time span `HH:MM–HH:MM`
    - seen: grey `NEWS_SEEN` or `NEWS_SEEN_MORE` (the first name, then the rest as a count)
    - log: as today (mark, text, `when`)
  - Hovering a loot or legacy row shows `GameTooltip:SetHyperlink("item:"..i)` or the link from `GetAchievementLink(i)`.
  - Empty states: no news entries → `NEWS_HINT` as a grey line above the log rows; a filter with no rows → `NEWS_NONE`.
  - Redraw on `ns.On("NEWS")` and on item data arriving. Use the client's `GET_ITEM_INFO_RECEIVED` / `ITEM_DATA_LOAD_RESULT` path that `Game/Gear.lua` already uses; do not register a second frame if one exists.

- [ ] **Step 4: Run the tests.** Run `luajit tests/run.lua`. Expected: all pass, including `smoke.lua`, `test_shotsall.lua` and `test_locales.lua`.

- [ ] **Step 5: Check it by eye.** Render the Info & Log shot from the shots test or `/guildy shots` (whatever `test_shotsall.lua` writes) and compare it with `media/gallery/mock/news-d.png`: row heights, colors, block layout, and the empty state. Fix what one look shows, then look again.

- [ ] **Step 6: Commit**
  ```bash
  git add UI/TabInfo.lua Locales tests/test_newsflow.lua
  git commit -m "feat(news): guild news feed in Info & Log"
  ```

### Task 6: Changelog

**Files:**
- Modify: `CHANGELOG.md` (new top section `## Unreleased` in the style of the entries below it, in the language the file already uses)

- [ ] **Step 1:** Write the entry: what the feed shows, where, that loot needs a Guildy user in the group, legacy only from now on, older Guildy versions unaffected.
- [ ] **Step 2:** Run `luajit tests/run.lua`. Expected: all pass.
- [ ] **Step 3: Commit**
  ```bash
  git add CHANGELOG.md
  git commit -m "docs: changelog for guild news"
  ```

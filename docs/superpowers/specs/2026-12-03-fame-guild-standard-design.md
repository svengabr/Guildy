# Hall of Fame: a guild standard — design

Date: 2026-12-03. Started from a CurseForge comment: "As a GM, I would love being able to set a default
configuration for the Hall of fame panel. Customization options are only for your character. The idea would
be to set a default for everyone and still let them customize it as they want."

Decided with Sven: **officers** set the standard (the guild master is one; when two officers publish, the
newer one wins). Members who already customized keep their own and get **a hint with "Adopt"**. Sven then
handed the rest over ("bau das noch zu ende fertig"); everything below marked *(call)* was decided without him.

## How it works today

Each of the five Hall of Fame pages (`Stats.PAGES`) has three customizable parts, each stored per page in
`GuildyDB.settings`: the board layout of its boxes (`fameLayout[page]`, `UI/TabFame.lua` + `UI/Board.lua`),
the tiles (`fameTiles[page]`, at most `Stats.MAX_TILES`) and the title cards (`fameCards[page]`, at most
`Stats.MAX_CARDS`), both changed through `UI/FamePicker.lua`. Nothing saved means what Guildy ships
(`page.headline`, `page.titles`, `UI.FAME_LAYOUTS`). The "Restore defaults" preset of the Customize menu
drops the saved parts of the shown page. `GuildyDB` is one account-wide SavedVariable, not per guild.

## Intent

A guild master wants the whole guild to look at the same Hall of Fame (the titles the guild cares about, the
boxes in a sensible order) without asking every member to rebuild it, while members stay free to change it
for themselves.

## Goals

- An officer publishes the Hall of Fame as they see it — all five pages, each with layout, tiles and cards —
  as the **guild standard** (Customize menu: "Set as guild standard"). They can also remove it again
  ("Remove guild standard").
- For every member with Guildy, the guild standard takes the place of what Guildy ships: a part a member
  has not changed shows the guild's. The fallback is per page and per part: own → guild standard → shipped.
  So a member who only moved boxes still gets the guild's tiles and cards.
- A member who changed something gets a line in the Hall of Fame tab's bar when a newer standard arrives:
  "Your guild has a new standard for the Hall of Fame." with **Adopt** (drops the own parts of the pages
  the standard covers) and **x** (keeps the own, the line stays away until the next newer standard).
- "Restore defaults" brings a page back to the guild standard while there is one (label "Guild standard");
  a second preset "As Guildy ships it" saves the shipped page as the member's own *(call: else the shipped
  look would be out of reach while a guild standard exists)*.
- The standard reaches Guildy users who were offline, the same summary/offer way as the blacklist.

## Non-goals

- Locking: members can always change their own Hall of Fame (the comment asks for that).
- Per-page publishing *(call)*: the officer publishes what they see on all pages at once. One action, one
  thing to explain; pages the officer never touched publish as the officer sees them (guild standard or
  shipped).
- Standards for other tabs (Bank, Overview). Same mechanism would fit later.
- The period switch (all time / month) stays the member's own.

## Anti-goals

- A member losing their own layout without having clicked Adopt.
- Someone who is not an officer (in the receiver's roster) changing what everyone sees.
- Older Guildy versions showing errors or garbage: they must drop the new message and summary field silently.

## Constraints

- Protocol stays version 1. New SUM field `h`, new message `FAME`; Guildy versions before it have no handler
  for `FAME` and ignore unknown SUM fields.
- Guild-wide data lives per guild in `GuildyDB.guilds[guildKey]` (the player's settings are account-wide, a
  player with twinks in two guilds sees each guild's standard there).
- Received data is untrusted: structure validated, sizes capped, times in the future (more than an hour
  ahead) rejected.

## Approaches considered

1. **One record per guild, newest wins (chosen).** `guild.fameStandard = { ts, by, p = { [page] = { l, t, c } } }`.
   The summary carries its time (`h = ts`); a client with a newer one offers the whole record (it is small:
   five pages of a handful of boxes and ids). A receiver takes it when it is newer and `by` is an officer in
   its own roster, whoever relays it. Removing publishes an empty `p` with a new time (a tombstone), so an
   older copy can't come back. Simple, fits the blacklist pattern, enough for a rarely changed setting.
2. Per page and per part records with their own times: officers could publish one page alone and two
   officers could edit different pages at once. More digest and merge code for a setting that changes a few
   times a year.
3. Guild info text (the game's guild info field) carrying an encoded standard: reaches every member without
   another Guildy online, but eats the guild's info text, has a small size limit and is editable only with the
   right rank flag.

## Design

### Core (`Core/FameStandard.lua`, pure)

- `Validate(rec, now)` → clean copy or nil. `ts` number ≤ now + 3600, `by` string ≤ 64, `p` table with known
  page keys only; per page `l` = up to 30 boxes `{ k (string ≤ 24), x, y, w, h (numbers), o (Grid.Options) }`,
  `t` = up to `MAX_TILES` ids (number or string ≤ 24), `c` = up to `MAX_CARDS` strings ≤ 24. Unknown boxes,
  tiles and titles stay in the record; the board (`Grid.Clean`), `Stats.Headline` and `Stats.Titles` drop them
  where they are used, as for own settings.
- `Newer(a, b)`: b's `ts` greater, equal times broken by `by` (so every client ends on the same record).
- `Apply(guild, rec, now, isOfficer)` → true when taken.
- `Digest(guild)` → ts or 0; `Part(guild, page, part)`; `Active(guild)` (a standard with at least one page).
- `Build(by, now, pages)` → a record from `{ [page] = { l, t, c } }` (nil pages: removal).
- `Pending(guild, settings)`: a newer active standard than `guild.fameSeen` and the player has own parts on
  one of its pages → the hint shows. `Adopt(guild, settings)` drops those own parts and marks it seen.

### Sync (`Game/Sync.lua`)

- SUM `h = Digest(guild)` with the first slice. On a SUM whose `h` is a number below the own time: offer
  `FAME { h = record }` after 9–17 s unless a FAME came meanwhile, once per pair of times per sender.
- On `FAME`: before the roster is there it waits (like BL, at most 10); then `Apply` with
  `ns.Roster.IsOfficer`; taken → `ns.Fire("FAME")`, the Hall of Fame redraws.
- `Sync.PublishFame(rec)` sets it locally and sends it at once.

### UI

- `UI/Board.lua`: an optional `opts.standard()` layout between the own one and the default; a preset may
  carry `keep = true` to only run its action (publish, remove) without touching the layout.
- `UI/TabFame.lua` / `UI/FamePicker.lua`: every place that read `settings.fameTiles/Cards/Layout[page]`
  goes through one helper `UI.Fame.Chosen(setting, page)`: own, else the guild standard's part. Presets: the
  restore one (renamed "Guild standard" while one exists), "As Guildy ships it" while one exists, and for
  officers "Set as guild standard" / "Remove guild standard" (the latter only while one exists). Publishing
  prints a line in chat.
- The hint line in the tab bar (in the place of the "values from N members" text) with Adopt and x.
- Texts in all seven locales.

### Tests

- `tests/test_famestandard.lua`: validation (sizes, types, future time, unknown pages), newer-wins with ties,
  officer check, tombstone, Pending/Adopt.
- `tests/test_fameflow.lua` (stubbed client): officer publishes → one FAME message; a FAME from a non-officer
  is ignored; from an officer is taken and the tiles of the page follow it while own tiles win; a SUM with an
  older `h` is offered the record once; Adopt drops own parts.

## Follow-up 2026-12-04: the Preset menu

Sven saw the first build in game: the menu was 180 px wide (a label broke onto a second line), the four
entries looked alike although two change what the whole guild sees, and nothing said who set the standard.
Agreed with him: menus grow to their longest label (`W.OpenMenu`, up to 420 px); two headings, "Reset this
page" (guild standard ✓ / as Guildy ships it) and "For the whole guild" (officers: "Set my view as the
standard", "Remove the standard"; everyone: a grey line "Standard by <name>, <date>"); the check marks what
the page shows while the player changed nothing on it; setting and removing ask first (`UI.Confirm`).

## Left to the builder

Exact wording of the texts, the placement of the hint buttons, the chat line after publishing.

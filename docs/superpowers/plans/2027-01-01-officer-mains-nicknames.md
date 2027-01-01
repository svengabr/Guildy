# Mains and nicknames set by officers: implementation plan

**Goal:** officers set mains and nicknames for the whole guild; every Guildy user of the guild gets them.

**Spec:** `docs/superpowers/specs/2027-01-01-officer-mains-nicknames-design.md`

**Carried out by:** the session that wrote it, task by task, test first; Sven approved design and start together.

## Constraints

- Protocol stays version 1. Forever and Retail behave the same. New texts in all eight languages.
- No nickname while `ns.Anon.on`, none with `settings.nicknames == false`.
- luacheck runs on GitHub only: no shadowed or unused names.

## Interfaces

`Core/OfficerBook.lua` (pure), `guild.officerBook[key] = { n, m = { v, by, ts }, k = { v, by, ts } }`:

- `Book(guild)`, `CleanNick(text) -> text` (20 letters, one line, no "|", "" for nothing)
- `Set(book, name, field, value, by, now) -> entry` (time always later than the stored one)
- `SetMain(book, name, value, by, now) -> { entry, ... }` (`value`: name, `false`, `""`; a main that hangs on
  `name` itself loses its own entry, so "swap" makes no circle)
- `SetNick(book, name, text, family, by, now) -> { entry, ... }` (`family`: other names whose nickname goes)
- `Apply(book, list, sender, now, isOfficer) -> changed`, `Item`, `Wire`, `Digest`, `Differs`, `Ahead`
- `Mains(book, manual, inRoster) -> { [key] = mainKey | false }`: hand over officers, chains followed to
  their end, circles cut at the smallest key, mains who left ignored
- `Nicks(book, members, mains) -> { [key] = nick }`

`Game/OfficerBook.lua` (`ns.GameOfficerBook`): `Can()`, `Mains()`, `SetMain(m, value)`, `SetNick(m, text)`,
`Nick(key)` (what shows), `RawNick(key)` (for the box), `MainSet(key)`, `MainInfo(key)`, `NickInfo(key)` (`{ v, by, ts }`).

## Tasks

- [x] 1. Rules: `Core/OfficerBook.lua`, TOC, `tests/lib.lua`, `tests/test_officerbook.lua`.
- [x] 2. Family: a character set by hand or by an officer no longer swallows the links of the others on its
      list (`JoinAll`); `Game/OfficerBook.lua`; the three callers of `Family.Manual` take `Mains()`.
- [x] 3. Sync: message `OFC {e}`, summary field `o`, waiting for the roster; `tests/test_officerbookflow.lua`.
- [x] 4. UI: menu entries, one box for main and nickname, chat line, online list, column, search, tooltip,
      character page, option; locales; changelog.
- [x] 5. Whole suite, commit.

## Review focus

- A swaps main and alt: one family, the new main on top, no circle.
- Two changes within one second: the later one wins everywhere.
- A main who left the guild: the alt falls back to notes and lists.
- A nickname with colour codes or line breaks cannot break a chat line.
- An officer's list entry for one alt must not tear the player's other characters apart.

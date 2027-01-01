# Mains and nicknames set by officers

Status: draft, waiting for Sven's approval. Nothing is built yet.

## Why

RorthronTheWise (CurseForge, 2026-12-27), guild master of a fairly large guild on Forever whose members start to
have many alts: officers should assign alts to members once, for everyone, and give players a nickname that
shows when they log in or talk in guild chat, so people see who they are talking to. Only officers may set
them, against griefing. GRM does this today.

Today "Set main..." (`GuildyDB.myMains`) counts on the player's own computer only. What the whole guild shares
are the character lists of Guildy users (FAM) and notes like "Alt, Ranfred".

## Goals

- An officer sets a member's main, or "no alt", for the whole guild.
- An officer gives a player a nickname; it shows on all of that player's characters.
- Every Guildy user of the guild gets both, also those who were offline at the time.
- The same on Forever and Retail.

## Not goals

- Changing guild notes, or showing anything to members without Guildy.
- Alts outside the guild.
- Taking data over from GRM.
- Nicknames in Blizzard's own chat and in "has come online": step 2, see the end.

It has failed if a member who is no officer can change an entry for others with Guildy as it is shipped, if a
deleted entry comes back, or if an older Guildy version shows errors.

## Approaches

- **A, chosen by Sven (2027-01-01): a list of its own, shared like the blacklist.** Leaves notes alone and has
  room for nicknames. Only Guildy users see it.
- B: Guildy writes "Alt, Ranfred" into the public note. Everyone sees it, but it overwrites notes and has no
  room for a nickname. Writing such a note by hand works already.

## What it does

**Menu.** Officers see two more entries on a member: "Main for the guild..." and "Nickname for the guild...".
The box for the main is the one of "Set main..." (the name is completed while typing, an empty one takes the
entry back), with "No alt for the guild" next to it. Everybody else sees no new entries.

**Which main counts**, first match wins:
1. what the player set by hand on their own computer
2. what an officer set
3. character lists of Guildy users, and notes, as today

**Nickname.** At most 20 letters, one line. Set on an alt, it is stored on the main. A character shows its own
nickname, else its main's, else the newest one in its family (so it survives a change of main).

| Place | Shown |
| --- | --- |
| Guildy's guild and officer chat | `[Fredwild (Sven)]: on my way` |
| Online list next to the chat | `Fredwild · Sven`, in the place of the main's name |
| Members | a "Nickname" column that can be switched on; the search finds nicknames |
| Tooltip and character page | the nickname, and who set main and nickname and when |

An option under Chat switches nicknames off for the player alone. Pictures made with `/guildy shots` never show
them: they can be real names.

## Rules for sharing

- Main and nickname each carry their value, the officer and the time. The newest wins, per field, so two
  officers working on the same member do not undo each other. Same time: the larger officer name.
- Taking something back is an entry with an empty value. It stays, so an older copy cannot return.
- A received entry counts when the officer named in it, or the member who sent it, holds an officer rank in the
  receiver's roster (`Roster.IsOfficer`). The second half keeps the entries of an officer who left: any other
  officer passes them on. Entries a client already has stay when their officer leaves or is demoted.
- Times more than an hour ahead of the own clock are refused, as with the blacklist.
- A changed client can name an officer who did nothing. The blacklist has the same limit; the addon channel
  offers no proof.
- Entries of characters that left the guild are kept and do nothing.

## For the builder

- New pure file `Core/OfficerBook.lua`: `guild.officerBook[nameKey] = { n = name, m = { v, by, ts }, k = { v, by,
  ts } }`; `m.v` is a name, `false` (no alt) or `""` (taken back), `k.v` a text. Validate, Merge, Wire, Digest,
  Differs and Ahead follow `Core/Blacklist.lua`. A new file in the TOC needs a full restart of the game.
- `Core/Family.lua`: officers' mains go the way `manual` goes today. Build one table from the book and lay
  `myMains` over it; "automatic again" by hand falls back to the officers' entry. Callers: `Game/Activity.lua`,
  `UI/TabMembers.lua`, `UI/CharacterPage.lua`. The activity cache must notice a change (fire `FAMILY`).
- A chain (A is an alt of B, B of C) and a circle must end in one family without an endless loop.
- `Game/Sync.lua`: new message `OFC {e = {entry, ...}}`, 40 entries each, one change right away; new summary
  field `o = {n, m, s}` with the first slice, offered the blacklist's way. The protocol stays version 1: older
  versions have no handler for `OFC` and ignore `o`. Until the roster is there, received entries wait.
- Text from others is escaped ("|") and cut by letters as the blacklist's reasons are. Names go through
  `Names.Normalize`, so Retail keeps the realm.
- New texts in all eight languages.
- Tests: rights (officer, no officer, officer who left, relayed), newest wins per field, taken back stays taken
  back, order of the three sources, chain and circle, nickname through the family, malformed entries, old
  summaries without `o`, Forever and Retail names, no nickname in pictures.

## Step 2, apart

Nicknames in Blizzard's chat and at "has come online". Guildy changes nothing there today, and the game keeps
names secret in some places. First a test in the game on both clients; a design of its own follows from that.

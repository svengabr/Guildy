# Post an event to guild chat any time: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The "Announce in guild chat" button works again and again until the event starts, for the event's
creator and anyone the calendar lets edit it, with a 5-minute cooldown per event.

**Architecture:** Game/Events.lua decides who sees the button (`GE.CanAnnounce`), how long it still waits
(`GE.AnnounceWait`) and which line it posts (`GE.Announce`). UI/TabEvents.lua shows the button, greys it out
while it waits and names the wait in its tooltip. The new lines go into all seven locales.

**Tech Stack:** Lua 5.1 (WoW Forever addon), tests with `luajit tests/run.lua` against the stubbed client.

**Spec:** docs/superpowers/specs/2026-11-30-event-repost-design.md

## Global Constraints

- Who sees the button: the creator (`GE.IsCreator(key)`) or anyone the calendar lets edit the event
  (`GE.CanEdit(item)`), only while the event has not started.
- Cooldown: 5 minutes (300 s, `GE.REPOST_WAIT`) per event after a post from this client, counted with
  `GetTime()`.
- New line, enUS: `EV_REPOST = "[Guildy] Reminder: %s – %s, %s. Sign up in the calendar."` (title, short date,
  time, formatted like `EV_ANNOUNCE`).
- Every new locale key exists in enUS, deDE, esES, frFR, koKR, ptBR and ruRU (tests/test_locales.lua checks).

## Review Focus

1. The first press right after creating an event in this session still posts "New event" (`EV_ANNOUNCE`), as
   today; every later press posts `EV_REPOST`. Covered in Task 1.
2. The post queued by the form's "Announce in guild chat" box starts the cooldown too, so the button cannot
   post a second line straight after it. Covered in Task 1.
3. An event that started meanwhile hides the button even while it is picked. Covered in Task 1.
4. A member who neither created nor may edit the event sees no button. Covered in Task 1.
5. The button comes back on its own once the 5 minutes are over, without picking the event again. Covered in
   Task 2.

---

### Task 1: Repeatable announce in Game/Events.lua

**Files:**
- Modify: `Game/Events.lua:498-502` (`CreatedLine`), `:526-529` (creation queue), `:639-656` (`CanAnnounce`,
  `Announced`, `Announce`), `:903` (the reset of session state)
- Modify: `Locales/enUS.lua` and the six other locales (add `EV_REPOST` after `EV_ANNOUNCE`)
- Test: `tests/test_eventsflow.lua` (rewrite the announce part of "creates a sign-up event, then announces it
  with a click of its own", add one test)

**Interfaces:**
- Produces: `GE.REPOST_WAIT = 300`; `GE.CanAnnounce(item) -> boolean` (button shown);
  `GE.AnnounceWait(key) -> number` (seconds until the next post, 0 when it may post now);
  `GE.Announce(item) -> boolean` (true when a line went out).

- [ ] **Step 1: Write the failing tests**

In the existing test, replace the four `CanAnnounce`/`Announce` lines and `#chat == 1` after the first post with:

```lua
    T.eq(GE.CanAnnounce(item), true)
    T.eq(GE.Announce(item), true)
    T.eq(GE.CanAnnounce(item), true, "still shown")
    T.eq(GE.AnnounceWait(item.key), 300)
    T.eq(GE.Announce(item), false, "not again within 5 minutes")
    T.eq(chat[1].text, "[Guildy] Neues Ereignis: Schlachtzug: Geschmolzener Kern – Fr 11.12., 20:00. Anmelden im Kalender.")
    T.eq(#chat, 1)
```

and the form-box line `T.eq(GE.CanAnnounce(...), false, "no button for it")` with
`T.truthy(GE.AnnounceWait("Mit Ansage@" .. (stamp + 120)) > 0, "the queued post starts the wait")`.

New test `"posts an event again after 5 minutes, as a reminder, for whoever may edit it"`: an event listed
by the calendar that this client did not create (no `GE.Create`), `env.canEdit = true`:
- `GE.CanAnnounce(item) == true`, `GE.Announce(item) == true`, `chat[#chat].text` equals the deDE `EV_REPOST`
  line for it;
- clock advanced 299 s: `GE.Announce(item) == false`; advanced to 300 s: `GE.AnnounceWait(item.key) == 0`,
  `GE.Announce(item) == true`, again the `EV_REPOST` line;
- `env.canEdit = false` (and not the creator): `GE.CanAnnounce(item) == false`, `GE.Announce(item) == false`;
- an event that has started: `GE.CanAnnounce(item) == false`;
- `errors == {}`.

Advance time through the clock the file's `GetTime` stub reads (add a settable clock there if it returns a
constant).

- [ ] **Step 2: Run the tests to see them fail**

Run: `luajit tests/run.lua 2>&1 | grep -A3 "^FAIL"`
Expected: both tests FAIL (`AnnounceWait` is nil; `CanAnnounce` false after a post).

- [ ] **Step 3: Implement in `Game/Events.lua`**

- Replace `announced[key] = true` with `postedAt[key] = GetTime()` (a session table, reset with the others at
  line 903). The creation queue sets it too.
- `GE.CanAnnounce(item)`: `item ~= nil and not item.started and (GE.IsCreator(item.key) or GE.CanEdit(item))`.
- `GE.AnnounceWait(key)`: `math.max(0, GE.REPOST_WAIT - (GetTime() - postedAt[key]))`, 0 without a post.
- `GE.Announce(item)`: false unless `GE.CanAnnounce(item)` and `GE.AnnounceWait(item.key) == 0`. The line is
  `CreatedLine` when `created[item.key]` and this client never posted the event, else a `RepostLine(title,
  stamp)` built like `CreatedLine` with `L.EV_REPOST`.
- `GE.Announced(key)` stays, true once `postedAt[key]` is set (keep its callers working).
- Add `EV_REPOST` to all seven locales; deDE: `"[Guildy] Erinnerung: %s – %s, %s. Anmelden im Kalender."`.

- [ ] **Step 4: Run the tests to see them pass**

Run: `luajit tests/run.lua 2>&1 | tail -1`
Expected: `N passed, 0 failed`

- [ ] **Step 5: Commit**

```bash
git add Game/Events.lua Locales tests/test_eventsflow.lua
git commit -m "feat: an event can be posted to guild chat again and again until it starts, by its creator and whoever may edit it, at most every 5 minutes"
```

### Task 2: The button in the Events tab

**Files:**
- Modify: `UI/TabEvents.lua:266-269` (button, tooltip), `:926-935` (shown and enabled)
- Modify: `Locales/*.lua` (add `EV_ANNOUNCE_WAIT`)
- Test: `tests/test_eventsflow.lua` (extend "draws the tab with events, a picked event and the form")

**Interfaces:**
- Consumes: `GE.CanAnnounce(item)`, `GE.AnnounceWait(key)`, `GE.Announce(item)` from Task 1.

- [ ] **Step 1: Write the failing test**

In the drawing test, after picking an event this client may edit: the Announce button `IsShown()` and
`IsEnabled()`; after `GE.Announce(item)` and a redraw, still shown but not enabled; clock advanced 300 s and
the timers run: enabled again.

- [ ] **Step 2: Run the test to see it fail**

Run: `luajit tests/run.lua 2>&1 | grep -A3 "^FAIL"`
Expected: FAIL on `IsEnabled()` after the post.

- [ ] **Step 3: Implement**

- Shown with `GE.CanAnnounce(item)` (as now); `d.Announce:SetEnabled(GE.AnnounceWait(item.key) == 0)`.
- While it waits, a single `C_Timer.After(wait, ...)` redraws the detail (one timer per picked event, not
  one per redraw).
- Tooltip via `W.Tooltip(d.Announce, L.EV_ANNOUNCE_BUTTON, function() ... end)`: while waiting,
  `L.EV_ANNOUNCE_WAIT:format(minutes)` with minutes rounded up; else nil. enUS:
  `EV_ANNOUNCE_WAIT = "Posted. You can post it again in %d min."`, deDE:
  `"Gepostet. In %d Min. kannst du es wieder posten."`; all seven locales.
- A disabled button gets no OnEnter in WoW: call `d.Announce:SetMotionScriptsWhileDisabled(true)` when the
  client has it.

- [ ] **Step 4: Run the tests to see them pass**

Run: `luajit tests/run.lua 2>&1 | tail -1`
Expected: `N passed, 0 failed`

- [ ] **Step 5: Commit**

```bash
git add UI/TabEvents.lua Locales tests/test_eventsflow.lua
git commit -m "feat: the announce button stays in the Events tab, greyed out for 5 minutes after a post, its tooltip names the wait"
```

# Post an event to guild chat any time

## Why

A CurseForge user (2026-11-30) likes the post when an event is created and the reminder 30 minutes before,
and wants to post an event to guild chat more often, whenever they choose: more posts, more sign-ups.

## Today

The event detail in the Events tab has "Announce in guild chat" (`GE.CanAnnounce`, `GE.Announce` in
Game/Events.lua). It is shown only to the event's creator, only once per session (`announced[key]`), and
only before the event starts. It posts `EV_ANNOUNCE` ("New event: …"). Forever lets an addon write in guild
chat only inside a click, so every post is a button press.

## Goals

- The button can be pressed again and again, for as long as the event has not started.
- The event's creator and anyone the calendar allows to edit the event (`GE.CanEdit`, usually officers)
  see it.
- A post made with the button reads as a reminder, not as a new event.

## Non-goals

- No posts on a timer and no extra automatic reminders. Forever does not allow them without a click.
- No change to the post on creation or to the 30-minute reminder.

## Anti-goals

- Guild chat flooded by a double click or by several officers pressing at once.

## Approaches

1. Creator only, repeatable. No room for spam, but nobody can post while the creator is offline.
2. **Creator plus anyone who may edit the event in the calendar (chosen by Sven).** Officers can post for
   an event someone else created; the calendar already decides who that is.
3. Any Guildy user. The most reach, but anyone could spam guild chat.

## Design

- `GE.CanAnnounce(item)`: not started, and `GE.IsCreator(item.key)` or `GE.CanEdit(item)`.
- Cooldown, my call: after a post from this client the button stays greyed out for 5 minutes for that event.
  Its tooltip says when it can be pressed again. A post someone else made is not counted, because this client
  cannot tell an announcement from other guild chat.
- The button posts a new line `EV_REPOST`: "[Guildy] Reminder: %s – %s, %s. Sign up in the calendar."
  (title, short date, time; the same date and time format as `EV_ANNOUNCE`). The post on creation keeps
  `EV_ANNOUNCE`, and so does the first press for an event created in this session (today's flow).
- `EV_REPOST` and the tooltip line go into every locale (enUS, deDE, esES, frFR, koKR, ptBR, ruRU).
- Tests: who sees the button (creator, editor, neither, started event), the cooldown, and the text that is
  posted.

## Left to the builder

The tooltip's wording, and where the cooldown is kept (session memory in Game/Events.lua is enough).

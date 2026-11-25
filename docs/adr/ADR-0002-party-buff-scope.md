# ADR-0002: Separate party buff tracking scope

**Status**: Accepted
**Date**: 2026-11-25

## Context

`m_buffs` scanned only the `player` unit and showed one reminder icon per missing
buff. Users also need to see which party members lack a buff they provide (for
example paladin blessings). Party tracking has different rules: several units per
spell, a need to identify the member on the reminder, and no reason to inherit
self-tracked selections.

## Decision

Add **On me** and **On party** subtabs to the `m_buffs` config page. Both scopes
share the config controls, but store independent `buffs`, `groups`, and
`buffConditions` tables: self in `db`, party in `db.party`. Every data method
takes an optional `party` flag; omitting it keeps the original self behavior and
API.

Party reminders scan `party1` through `party4` only and render one labeled icon
per missing member+buff on a second draggable panel with its own saved position
and lock state. The icon-size slider is shared. Restricted aura data suppresses
reminders for the affected unit rather than treating unknown auras as missing.
`HasBuff()` evaluates against the unit being checked; all other condition helpers
keep referring to the player.

## Alternatives

- Reuse the self list for both units: less UI, but blessing-style buffs and
  self-oriented buffs cannot be tracked independently.
- One aggregated icon per buff with a tooltip list: more compact, but hides who
  needs the buff at a glance.
- Include raid units: broader coverage, but many more aura queries per update.

## Consequences

Reminder count grows with party size (up to four icons per tracked buff), so
party rules should stay narrow. Non-party aura events do not trigger party
updates; group-roster changes and party aura events do. Self reminders, saved
data, and public methods remain backward compatible.

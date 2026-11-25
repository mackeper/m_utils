# ADR-0001: Restricted buff condition expressions

**Status**: Accepted
**Date**: 2026-11-24

## Context

Buff and group reminders need editable conditions, preset buttons, and dual-spec
slot checks. Expressions run frequently inside the WoW UI process.

## Decision

Interpret a bounded Lua-style expression subset in `Modules/BuffConditions.lua`.
Allow named read-only helpers, literal arguments, boolean literals, parentheses,
and `and`/`or`/`not`. Presets append an `and` clause.

Store individual settings by spell ID and group settings on the group itself.
Conditions default to disabled with an empty expression. Spell knowledge is an
opt-in condition via `KnowsTrackedSpell()`. Invalid enabled expressions fail
closed and expose an error in configuration.

## Alternatives

- Full Lua with a restricted environment: familiar but permits infinite loops
  and expensive code; an environment alone cannot bound execution.
- Preset checkboxes only: simpler but cannot express custom boolean combinations.

## Consequences

No arbitrary globals, functions, statements, or loops execute. Expression length,
token count, nesting, and cache size are bounded. This is not a full Lua runtime;
new helpers must be explicitly implemented. Active-spec detection depends on the
client exposing its talent-group API; an unavailable API does not assume slot 1.

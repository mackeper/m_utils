# ADR-0003: Preserve hidden Quick Chat entries

**Status**: Accepted
**Date**: 2026-12-26

## Context

Players need to hide individual messages, emotes, and Console actions without
deleting them or changing existing character settings.

## Decision

Store hidden message and emote indices separately from their existing saved
entries. Shift the indices when an entry is removed. Store hidden Console
actions by stable action ID. Missing visibility settings mean visible.

Build a filtered wheel view and resolve selection against that view for display,
confirmation, and execution. The settings editor always lists all entries.
Resetting both grids clears message and emote visibility, not Console visibility.

## Alternatives

- Store visibility in each entry: messages can be strings or tables, and edits
  can change their shape, requiring migration and special preservation rules.
- Key all visibility by list position: simpler, but inserting or reordering
  built-in Console actions would change which actions are hidden.

## Consequences

Existing saved messages and emotes retain their format and remain visible by
default. Message and emote removal must update the corresponding hidden indices;
Console action IDs must remain stable across releases.

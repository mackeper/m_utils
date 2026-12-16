# m_aggro instance errors: debugging handoff

**Status:** Reported while tanking in instances on WoW Classic Era Forever (`_forever_`, interface `16001`). No errors reported solo or in a two-person party. No error text, stack trace, or confirmed reproduction yet. No fix applied.

## Get the failing line

On the next occurrence, capture the first `m_aggro error:` line from chat or the first line and stack from the Lua popup. [Event handlers report errors in chat](../Core.lua#L52-L57); the [polling callback](../Modules/m_aggro.lua#L319-L327) can surface them in the popup. Record the instance, party size, and which `m_aggro` display options are on.

While targeting an instance mob with a target, `/dump issecretvalue(UnitGUID("targettarget"))` checks whether that compound token returns a secret GUID. A `true` result confirms the restriction for that token. It does not identify which line crashed, and a `false` result does not clear other tokens or mobs.

## Suspects, in order

1. **GUID lookup or comparison.** [Forever’s API docs list `UnitGUID` as secret-capable](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua#L1241). [`CollectTargets()`](../Modules/m_aggro.lua#L34-L46) uses the mob’s target GUID in `members[targetGUID]` and the mob’s GUID in `seen[guid]`, before sorting. The [default threat badge](../Modules/m_aggro.lua#L105-L148) also uses GUIDs as lookup keys and compares the mob’s target GUID to the player’s. This can fail with party highlights and portraits off.
2. **Name sort.** [`CollectTargets()` sorts raw names](../Modules/m_aggro.lua#L38-L53). Comparing two secret strings, or a secret string with an ordinary string, can throw. The earlier `SafeName` proposal compares `name == ""` before calling `issecretvalue(name)`; reverse that order if the stack points here. A name guard alone leaves the GUID paths exposed.
3. **Threat percentage.** [`HoldPercentage()`](../Modules/m_aggro.lua#L74-L83) branches on `UnitIsUnit(unit, "target")` without checking whether the returned boolean is secret. Check this path if the stack points there. `UnitIsUnit` on a compound token is not a guaranteed replacement for comparing GUIDs.

## Fix and verify once confirmed

- Fix the operation identified by the error. Check `issecretvalue()` before using a GUID or name as a key or in a comparison. Treat a restricted identity as unavailable; skip any display that requires it.
- Preserve the badge’s meaning: the mob is attacking the player. A non-`nil` [`UnitThreatSituation("player", unit)`](https://warcraft.wiki.gg/wiki/API:UnitThreatSituation) includes statuses `0` and `1`, where the mob is attacking someone else. Don’t use non-`nil` alone as the badge gate.
- Run `lua tests/run.lua`. [The existing secret-threat test](../tests/aggro.lua#L277-L286) uses a plain Lua table as a sentinel. It checks fallback behavior, but cannot reproduce WoW’s errors on secret GUIDs, strings, or booleans. Add a focused regression for the confirmed path and retry the affected pull in-game with the same settings.

# m_utils

Personal utility addon for WoW Classic Era (`_forever_`, Interface 16001).
Features are **modules**: separate files that can be enabled/disabled independently.

## Layout

```
m_utils/
  m_utils.toc              <- load order (add new module files here)
  Core.lua                 <- registry, saved state, lifecycle, slash commands
  Config.lua               <- tabbed module options window
  Modules/
    ExampleFeature.lua     <- template only (not loaded) - copy to add a feature
    BuffConditions.lua     <- restricted condition expression evaluator
    m_buffs.lua            <- configurable missing-buff icons
    m_map_icon.lua         <- minimap shortcut to settings
    m_aggro.lua            <- enemies targeting party members
    m_stats.lua            <- per-hour gold, XP, kill and event rates
```

## Using it

| Command | Action |
| --- | --- |
| `/mutils` or `/mutils config` | Open the options frame |
| `/mutils list` | List modules and their state |
| `/mutils enable NAME` | Enable a module |
| `/mutils disable NAME` | Disable a module |
| `/mutils toggle NAME` | Toggle a module |

Module names are case-insensitive. All settings persist per character in
`m_utilsDB` (`SavedVariablesPerCharacter`), including module states, tracked buffs,
groups, conditions, and positions. Each character has independent settings.
Existing account-wide settings from older versions are not automatically migrated;
each character starts with defaults when switching to this version.
The options window has a separate tab for each module. Select a tab on the left
to access that module's enable checkbox and settings.

### m_map_icon

Enabled by default. Adds a small gear button anchored to the minimap's circular
border. Left-click it to open or close settings, just like `/mutils`. Drag with
the left mouse button to slide it around the border; its position saves across
reloads. Disable **m_map_icon** in its module tab to hide the button; this setting
also persists across reloads.

### m_aggro

Enable **m_aggro** in `/mutils` to show a **Party aggro** panel with a compact grid
of mob portraits. Hover a portrait to see the mob's name and current target.
It includes your character and up to four party members.

**Highlight enemies targeting other party members** defaults to enabled. A compact
red **! Attacking NAME** marker sits just above each visible enemy nameplate when
that mob is in combat targeting another living party member. It clears when the
mob targets you, leaves combat, dies, or its nameplate disappears. This shows the
current target—not historical threat—and can also flag mobs you never held aggro
on. The marker does not intercept normal nameplate clicks.

Mobs in combat that target you instead show how close you are to losing them,
as a small colored label beside their nameplate. Your current target shows an
estimated **hold percentage** (100% = nobody close, 0% = aggro lost); other
nameplates show a coarse state badge (`OK`, `!`, `!!`, red `!`). Client-side
restrictions can hide the numbers on nameplates other than your target, so those
plates use the state badge. The label clears when the mob retargets, leaves
combat, dies, or its nameplate disappears. This display is independent of
**Include yourself** and **Highlight enemies targeting other party members**.

Uncheck **Show portrait panel** for nameplate-only tracking. Markers continue to
update while the panel is hidden. Both display options persist per character.

Uncheck **Include yourself** in the module settings to show only enemies targeting
other party members. This defaults to checked, updates immediately, and persists
across reloads; it can also be configured while the module is disabled.
Only attackable enemies in combat whose current target is a living party member
are listed. Duplicate unit references are merged by enemy GUID; different mobs
with the same name remain separate portraits.

Turn on enemy nameplates (**V**) for the best coverage. The module observes
nameplates, your target/focus/mouseover and their targets, party members' targets,
and available boss units. **WoW cannot enumerate all nearby mobs**: enemies without
an accessible unit token/current target are not shown. Raid-wide tracking and pets
are not included.

The panel updates on target, nameplate, party, and combat events, with a
quarter-second refresh while enabled. It hides when empty and scrolls when more
than eighteen enemies are shown (six portraits per row). Drag the title to
reposition it; the position and enabled state persist across reloads.

### m_stats

Opt-in module. All counters, samples, active time, snapshots, and the selected
window are stored per character. Enable **m_stats** in `/mutils` to start
collecting datapoints; everything is displayed in its own tab, with no floating
window. Rates are shown for net gold, gold earned and spent, XP, kills, deaths,
honor gains, reputation gains, and quests. Gold earned is split into loot,
vendors, mail, auction house, and quest rewards; gold spent includes a repairs
line. XP is split into mob, quest, and other activity.

Choose a rate window in the tab: **5 min**, **15 min**, **1 hour**, or **Login**
(since the current login). Samples are stored every 2 minutes per character and
kept for 14 days, so rates survive `/reload` and logouts. Rates use accumulated
in-game time: logged-out time never counts, and history is not cleared on login.
**Reset stats** clears rate history, counters, and active time but keeps the
current gold balance and all long-term snapshots; window choices and saved data
persist across reloads.

The **Long-term snapshots** section stores one record every other real day.
While the module is enabled, the first 2-minute sample after the interval has
passed takes the snapshot, including shortly after a login or reload. Each
record keeps the character level, gold balance, and every profession reported by
the client (including fishing, cooking, and first aid where available) with its
current and maximum skill. Snapshots are kept forever, displayed newest first,
and can be browsed with **Prev** / **Next**. Reset stats does not delete them.

Attribution uses recent game events: loot messages, merchant/mail/auction
windows, quest turn-ins, and combat-log kills. Gold that cannot be attributed is
counted as Other; XP without a recent kill or quest turn-in is counted as other
activity. Honor and reputation count gain events rather than points because
Classic Era does not expose those totals to addons. Gold changes made while no
context is active (for example guild-bank or cross-character transfers) count as
Other, so net gold includes them.

### m_buffs

Open `/mutils` and select the **m_buffs** tab. Your active buffs appear in a
scrollable list with names, icons, and checkboxes. Check buffs to track them;
selections save immediately, even with the module disabled. Tracked buffs stay
in the list marked **(missing)** after they expire, so you can uncheck them.
Enable **m_buffs** to show icons below the center of the screen whenever tracked
buffs are absent. Hover a checkbox or reminder icon for its spell tooltip.
On clients that restrict aura access (for example, during combat), reminders hide
and the buff list pauses until aura data becomes available again. Clients without
these restrictions continue updating in combat.
Drag any reminder icon with the left mouse button to move the entire group.
Use **Lock position** in the **m_buffs** tab to prevent dragging, or **Unlock
position** to move the group again. The lock state persists across reloads;
tooltips and the size slider remain available while locked.
Use the **Reminder icon size** slider in the **m_buffs** tab to resize all reminders
(16–96 pixels). Changes apply immediately, and the slider also works while the
module is disabled.
Position and size save automatically and persist across reloads.

The **On me** and **On party** subtabs keep separate tracking lists, groups, and
conditions. Select **On party** to track buffs on `party1` through `party4`.
With the module enabled, each missing buff gets its own reminder icon labeled
with that party member's name, grouped by member. Party reminders use their own
draggable panel (below the self panel by default) with a separate **Lock
position** state; the **Reminder icon size** slider applies to both panels.
Party tracking is idle until you check a buff or group in the **On party**
subtab. The list there marks a buff **(missing on N)** when N party members
lack it. Aura updates for party members and group-roster changes refresh the
reminders; non-party unit auras do not. Restricted aura data hides party
reminders rather than treating unknown buffs as missing.

Use **Edit groups** to create, rename, or delete buff groups. Each group has a
**Track this group** checkbox. Use **Find spells** to search by name (partial,
case-insensitive matches) and click results to add members. Search includes your
spellbook, active buffs, and default/saved groups, not every spell in the game.
An exact name or ID may also resolve through the client's spell lookup.
Each search result and group member represents **all ranks** of that spell.
Group members appear in a scrollable icon grid:
hover for the spell tooltip and ID, or click an icon to remove it. Unknown spells
use a question-mark icon. Additions and removals are drafts until you save the
group. Buff tooltips in the main list also show their spell IDs. Select groups
from the scrollable tabs on the left; the selected group's editor appears on the
right. Use **New** to create a group and **Save** to apply edits.
Save before switching groups or closing the editor; **Delete** applies immediately.

Groups show one reminder only when none of their members are active, using the
first member with available spell information as the icon and spell tooltip.
Any rank with the same localized spell name satisfies a member. Greater versions
with different names (such as Greater Blessing of Might) remain separate members.
Existing rank duplicates are collapsed in the editor and removed when saved.
Group names also appear
in reminder tooltips. Groups can share members and are evaluated independently.

Editable defaults are provided for paladin blessings, paladin auras, and warlock
armor (Demon Skin/Demon Armor). Defaults and new groups start untracked. Existing
selections belonging to the old automatic groups migrate to tracked default
groups; other selections stay individual. Deleted defaults are not recreated.
Group edits, membership, and tracking persist across reloads and can be changed
while the module is disabled.

Tracked groups also appear alongside individual buffs on the main page, marked
**[Group]**, with an icon and **(missing)** when no member is active. Hover to see
members, or uncheck a group to stop tracking it. Use **Edit groups** to re-enable it.
Group saves, renames, and deletions update this list immediately.

Checkboxes in the main buff list track individual spells independently of groups,
with ranks tracked separately. Tracking a group does not select its individual members.

#### Conditions

Each buff/group row has a second checkbox beside a **cog**. The checkbox enables
its conditions; the cog opens an editor with preset buttons, a Lua-style
expression field, and **Test**, **Save**, and **Close** buttons.

Conditions default to disabled with an empty expression, so reminders do not
require you to know the tracked spell. To require spell knowledge, enable
conditions and use the **Has skill** preset (`KnowsTrackedSpell()`).

| Helper | Matches when |
| --- | --- |
| `KnowsTrackedSpell()` | You know the tracked spell; for a group, knowing any member at any rank qualifies |
| `HasBuff("Blessing of Kings")` | That named buff is active on you, at any rank; in the **On party** subtab, on the party member being checked |
| `HasBuff(20217)` | That exact aura spell ID is active on you; in the **On party** subtab, on the party member being checked |
| `InCombat()` | Your character is in combat |
| `not InCombat()` | Your character is out of combat |
| `InParty()` | You are in a party or raid |
| `WeaponEquipped("Quel'Serrar")` | A main-hand, off-hand, or ranged weapon has that exact name (case-insensitive) |
| `ActiveSpec(1)` / `ActiveSpec(2)` | That dual-spec slot is active, using the client's talent-group API |

**Active spec** means the dual-spec slot, not a talent tree. If the client exposes
neither `GetActiveTalentGroup()` nor `GetActiveSpecGroup()`, neither slot matches.
Buff names use the client's locale and match case-insensitively.

Preset buttons append **AND** clauses, so all added conditions must match.
For **Has buff** and **Weapon name**, first fill in the preset argument field.
For example:

```lua
KnowsTrackedSpell()
and ActiveSpec(2)
and InParty()
and not InCombat()
and HasBuff("Blessing of Kings")
```

Advanced expressions can use `and`, `or`, `not`, parentheses, `true`, and `false`.
This is a restricted Lua-style expression language, **not arbitrary Lua**: globals,
assignments, loops, user functions, and arbitrary API calls are unavailable.
Expression size and complexity are bounded so conditions cannot run infinite loops.

**Test** evaluates the draft without saving it. In the **On party** subtab it
reports how many party members match; `HasBuff()` then uses each member's auras,
while the other helpers still describe your character. **Save** applies valid
edits immediately, even while the module is disabled. Syntax errors reject the save;
invalid enabled conditions already in saved settings suppress the reminder and
show a configuration error. Turning conditions off bypasses them entirely.
Group membership/name edits preserve conditions. Both individual and group
conditions persist across reloads and reevaluate on relevant aura, combat, party,
equipment, spellbook, and active-spec events. Self and party conditions are
independent; `InCombat()`, `InParty()`, `KnowsTrackedSpell()`, weapons, and active
spec always refer to your character, while `HasBuff()` follows the unit whose
missing buff is being evaluated.

## Adding a new feature

1. Copy `Modules/ExampleFeature.lua` to `Modules/YourFeature.lua`.
2. Change the `name`, `description`, and `defaultEnabled` fields.
3. Add `Modules/YourFeature.lua` to `m_utils.toc` after `Core.lua`.
4. Implement `OnEnable` and (if needed) `OnDisable`.

```lua
local addon = _G.m_utils
local mod = addon:RegisterModule({
    name = "MyFeature",
    description = "What it does",
    defaultEnabled = false,
})

function mod:OnEnable()
    -- set up events and frames here; set frame visibility on every enable
end

function mod:OnDisable()
    -- optional: clean up anything not handled by the helpers
end
```

## Module API

Available as `self:` inside `OnEnable`/`OnDisable` and event callbacks:

- `self.db` — this module's saved table (`m_utilsDB.modules["Name"]`), available after the addon's `ADDON_LOADED` event and in lifecycle callbacks, not during file loading.
- `self:RegisterEvent(event, handler)` — handler signature is `(self, event, ...)`.
- `self:TrackFrame(frame)` — frame is hidden on disable; set its visibility in `OnEnable`.
- `self:RegisterSlashCommand(command, handler)` — handler receives `(self, msg)`; supports multiple commands per module and no-ops while disabled.
- `self:Print(msg)` — prefixed chat message.
- `self:IsEnabled()`.

Anything registered through those helpers is automatically cleaned up on disable, so
toggling a module off/on does not require `/reload`. Avoid registering events directly
on your own frames unless you unregister them in `OnDisable`.

## Notes

- If `OnEnable` throws, the module is rolled back and left disabled with the error in chat.
- One broken module cannot take down the others; callbacks are wrapped in `pcall`.
- `m_utilsDB.version` mismatch resets stored settings (bump carefully).

## Tests

From the addon directory, run `lua tests/run.lua`. These mocked WoW API tests cover
saved-variable loading, toggles, callbacks, commands, frame cleanup and UI setup.
They also cover condition parsing, restricted execution, helper functions, condition
editor controls, self and party reminders, party subtab separation, restricted party
auras, live reminder updates, condition persistence, and stats sampling,
attribution, rate windows, reset, long-term snapshots, and persistence.
Check appearance and behavior in-game as well; mocks do not replace client testing.

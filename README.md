# m_utils

Personal utility addon for WoW Classic Era (`_forever_`, Interface 16001).
Features are **modules**: separate files that can be enabled/disabled independently.

## Layout

```
m_utils/
  m_utils.toc              <- load order (add new module files here)
  Core.lua                 <- registry, saved state, lifecycle, slash commands
  Config.lua               <- tabbed module options window
  Lib/
    SpellSearch.lua         <- shared spell search and picker UI
  Modules/
    ExampleFeature.lua     <- template only (not loaded) - copy to add a feature
    BuffConditions.lua     <- restricted condition expression evaluator
    BuffPresets.lua        <- curated presets and read-only Blizzard buff discovery
    m_buffs.lua            <- configurable missing-buff icons
    m_map_icon.lua         <- minimap shortcut to settings
    m_aggro.lua            <- enemies targeting party members
    m_stats.lua            <- per-hour gold, XP, kill and event rates
    m_frames.lua           <- class-colored player and target health bars
    m_flight.lua           <- flight timer with learned route estimates
    m_macro.lua            <- account/character macro creation
    MacroBuilder.lua       <- gameplay command/condition building blocks
    MacroConsumables.lua   <- managed food/drink/potion selection and updates
    MacroEquipment.lua     <- bound-only weapon/shield/caster off-hand selection
    m_professions.lua       <- Fishing/Enchanting subtabs and one-key fishing
    FishingRod.lua          <- fishing-bonus ranking and safe rod equipment
    FishingSession.lua      <- current fishing-session timer and catch totals
    ProfessionEnchanting.lua <- expected material values in item tooltips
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
Module controls, lists, and editors use the enlarged window's available space.
This does not resize floating gameplay displays or change their saved positions.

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
line. Quest XP is tracked separately. Kill rates and mob-XP attribution are
shown as **Unavailable**: this client restricts combat-log event registration
to Blizzard's UI. Total XP and the other statistics continue to work.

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
windows and quest turn-ins. Gold that cannot be attributed is
counted as Other; XP without a recent quest turn-in is counted as other
activity. Honor and reputation count gain events rather than points because
Classic Era does not expose those totals to addons. Gold changes made while no
context is active (for example guild-bank or cross-character transfers) count as
Other, so net gold includes them.

### m_frames

Enabled by default. Colors the health bar on your player portrait frame and on
the target frame with that unit's class color. NPCs and disconnected units keep
Blizzard's default health bar appearance. The module observes color changes and
reapplies class colors without changing bar values, textures, or layout.
Disable **m_frames** in its tab to restore the client's latest colors and the
original texture desaturation state.

Use **Color player health bar** and **Color target health bar** in the module tab
to control each frame independently. Both settings save immediately, apply while
the module is enabled, and persist across reloads.

### m_flight

Opt-in module. Enable **m_flight** in `/mutils` to show a timer while taking a
flight path. New routes show elapsed time; after completing a route, subsequent
flights from that origin to that destination show an estimated countdown.
Each direction is learned separately, using the latest completed flight.
Estimates can vary if your available connections change the path taken.
The timer hides on landing, not when the estimate reaches zero.

Drag the timer with the left mouse button during a flight to reposition it.
Learned times and the position persist per character. Early-landing requests
switch to elapsed time and do not replace the saved estimate. Reloading,
logging in, or enabling the module mid-flight starts an elapsed-only timer
from that point; partial flights are not learned. Disabling stops tracking.

### m_macro

Enabled by default, but never creates macros automatically. Open `/mutils` and
select **m_macro**. The **Predefined macros** subtab keeps the preset workflow;
**Macro builder** provides category dropdowns for gameplay commands and conditions. Each subtab
keeps its own editable draft while switching (drafts are not saved across reloads).
Choose **Sit**, **Skull**, or **Ping** in **Predefined macros** to preview a preset,
or type your own name and multiline body. Then click **Add to account** (shared
across your characters) or **Add to character** (current character only).
The added macro is placed on your cursor: click an action-bar slot to place it,
or right-click to cancel placement. Re-adding an identical macro picks up the
existing macro without creating another copy.
Presets are grouped under **Util** (Sit, Skull, Ping), **Spell**
(casting and aura presets), **Consumables** (Use item, BestFood, BestDrink,
BestHpPotion, BestManaPotion, BestHealthstone), and
**Equipment** (the four bound-equipment presets below).
Each category uses the same compact dropdown style as the builder. Hover an
entry for its description; selecting it only fills the editable preview.
**Open WoW macros**, right-aligned beside the module heading, opens Blizzard's
macro window using the same entry point as `/macro`.
Names can contain up to 16 characters; bodies can contain up to 255 bytes.
Skull uses the raid skull marker, Ping uses
the minimap ping marker, and Sit uses a resting icon. Re-adding an identical utility macro upgrades its
default question-mark icon but preserves custom icons. Other macros keep the
question-mark icon for automatic spell/item icons. You can change icons in `/macro`.
Autorun requires WoW's **Toggle Autorun** key binding (default: Num Lock);
`/run ToggleAutoRun()` is blocked by the client's protected-action restrictions.
Previously created Autorun macros are not changed or deleted; remove them in `/macro`.

Click any spell/item preset to preview it immediately. If **Spell or item name**
is empty, the preview uses `SPELL_NAME` or `ITEM_NAME`. Changing or selecting a
name automatically regenerates the selected spell/item preset's preview and
default macro name. Clearing the field restores its placeholder. You can also
edit the draft manually; changing the input afterward regenerates it.

For **Spell**, **Mouseover spell**, and **Interrupt spell**, you can enter a name
as plain text or use **Find spells** before clicking the preset. The picker shares
its search and UI with the buff-group editor. It searches your spellbook by
partial name (case-insensitive); an exact name or spell ID may also resolve
through the client. Ranks are combined into one result per localized name.
Selecting a result fills the spell-name field and updates the selected
spell/item preset's draft, but never creates a macro. Manual entry remains available.
Spell presets default the macro name to the spell name, shortened to 16
characters if needed; the cast always keeps the full spell name.

Additional presets use the same **Spell or item name** field:

- **Cancel aura**: `#showtooltip`, then `/cancelaura SPELL`.
- **Use item**: `#showtooltip`, then `/use ITEM` (enter the item name manually).
- **Pet attack spell**: `#showtooltip`, `/petattack`, then `/cast SPELL`.
- **Cursor spell**: `#showtooltip`, then `/cast [@cursor] SPELL`.

All four default the macro name to the entered name, shortened to 16 characters.
Scroll the module settings to reach the preview and add buttons.

Spell uses `/cast`; Mouseover spell
tries a living friendly mouseover, then friendly target, then yourself.
Interrupt spell adds `/stopcasting` and tries a living hostile mouseover, then
hostile focus, then your normal target. All three include `#showtooltip`.
Manually entered names are not validated. Edit the macro name/body as needed
before choosing **Add to account** or **Add to character**. This picker does
not require the **m_buffs** module to be enabled.

Skull prefers mouseover, then target; raid marking still requires the usual
permissions. Ping prefers mouseover, then target, then a normal cursor ping.
**Sit** previews `/sit`. Adding it reuses an identical existing Sit macro and
upgrades its question-mark icon without changing its commands.

#### Macro builder

Category dropdowns cover Classic Era spell/item commands, attack/target commands, pets,
equipment, action bars, and gameplay movement commands. Chat/emotes, Lua/console
commands, and Retail-only building blocks are excluded.
Each category has one dropdown; selecting an entry appends it immediately.
Long menus scroll, while the compact category grid leaves the name/body editor visible.
Hover any menu entry for a description, usage examples where helpful, and
whether it appends a new line or inline text.

Choose a command (for example `/cast`), then its conditions, then type the spell
or item name in the body. Commands append on a new line; consecutive condition
selections combine with commas: `[@mouseover]`, `[help]`, `[nodead]` produce
`[@mouseover,help,nodead]`. `[]` begins another condition group, `;` separates
alternatives, and sequence helpers append `reset=...` and commas. Edit reset
values, spell lists, slot numbers, and other arguments manually.

For example, `#showtooltip`, `/cast`, `[@mouseover]`, `[help]`, `[nodead]`, `[]`,
then typing `Holy Light` builds:

```text
#showtooltip
/cast [@mouseover,help,nodead] [] Holy Light
```

The live counter measures the **255-byte** limit. Selections refuse additions that
would exceed it; manually entered/pasted text stays editable and is validated
when adding. Use **Add to account** or **Add to character** as with presets.
Menu selections only edit text; nothing is cast, used, equipped, or executed in the builder.
Normal WoW macro restrictions still apply, including the global cooldown.
Manual `/equip` and `/equipslot` commands use normal item-binding behavior:
**only the predefined Best-equipment macros enforce bound-only selection**.

#### BestFood / BestDrink

In **m_macro**, choose **BestFood** or **BestDrink**, then **Add to account** or
**Add to character**. No spell/item argument is needed. Put the resulting macro
on an action bar directly from your cursor. It starts with `#showtooltip` and uses the selected item via
normal `/use item:ID`, so WoW supplies its icon, tooltip, and item count.
Nothing is consumed until you press it; there are no custom slash commands.

The addon scans carried bags, not the bank. **BestFood** prefers usable food
whose English tooltip mentions **Well Fed**, then chooses the largest total
health restoration within that group. If none is available, it falls back to
the strongest ordinary food. **BestDrink** still chooses the largest total mana
restoration, regardless of Well Fed. Level requirements apply to both.
Combined refreshments qualify for both macros; there is no preference for
conjured items, cheaper food, or smaller stacks.
Potions, bandages, recipes, pet-only food, locked items, and unusable items are
excluded. Detection reads English numeric restoration-over-time tooltips;
percentage-based or unrecognized descriptions are skipped.
Uncached items are retried when item information arrives.

Only explicitly created managed macros update when bags change, you level up,
log in, or leave combat. Updates and scanning are deferred during combat.
Without suitable items, the macro becomes a harmless `/stopmacro`. Account
macros update for whichever character is currently logged in.

Managed macros contain a `# m_utils:BestFood` or `# m_utils:BestDrink` comment.
Remove that line to stop automatic updates, or disable **m_macro** to pause all
updates. Renaming a managed macro does not stop updates. Custom macros without
the marker, or with additional custom commands, are left untouched.
Deleted macros are never automatically recreated.

Other existing macros with the same name in the selected scope are never overwritten.
Re-adding an identical macro does not consume another slot. Full macro lists and
combat lockdown produce a message without creating anything; retry out of combat.
Disabling the module prevents additions but does not delete created macros.
WoW itself saves the macros; they are not stored in `m_utilsDB`, automatically
recreated, placed on action bars, or executed by the addon.

#### BestHpPotion / BestManaPotion

Select either preset in **Consumables**, then add it to account or character
macros as usual. **BestHpPotion** chooses between healing potions and Classic
Healthstones (including Improved Healthstone variants). **BestManaPotion**
chooses mana potions. Rejuvenation potions can qualify for both.

Items are ranked by **average immediate restoration**: a 1050–1750 healing
potion scores 1400, while a Healthstone healing 1440 scores 1440. Equal scores
use the lower item ID. Carried-bag, level, usability, lock, and item-data checks
apply just as for food/drink. Detection reads English numeric tooltips;
percentage effects, restoration over time, bandages, and non-potion items
other than Healthstones are excluded.

These macros use the same outside-combat updates and marker/unchanged-body
ownership rules as BestFood/BestDrink. Nothing is consumed until pressed.
Each macro uses **one selected item**, not both a potion and a Healthstone;
normal cooldowns apply. It does not switch to a weaker item on cooldown or
reselect after an item is depleted during combat. Selection refreshes afterward.
With no suitable item, it becomes a harmless `/stopmacro`.

#### BestHealthstone

Select **BestHealthstone** under **Consumables** for a Healthstone-only macro.
It chooses the carried usable Healthstone with the greatest healing, including
all Classic ranks and Improved Healthstone variants. Healing potions are never
selected, even if stronger. It uses the same managed-macro updates and creation
workflow as the potion presets, and becomes `/stopmacro` when none is available.

#### Bound-equipment presets

Choose a preset in **Equipment**, then **Add to account** or **Add to character**:

| Preset | Selection |
| --- | --- |
| **Best1HandShield** | Highest-DPS usable one-hander and highest-armor shield |
| **Best2Hand** | Highest-DPS usable two-handed weapon |
| **Best1HandOffhand** | Healing-ranked one-hander and caster-held off-hand (not a second weapon) |
| **BestStaff** | Healing-ranked usable staff |

Healing ranking is Paladin-first and compares **+healing → Intellect → spell
crit chance → MP5 → item level → rarity**, in that order, not a weighted score.
Spirit is not prioritized. Damage/healing spell power counts toward healing;
temporary procs, on-use effects, and set bonuses are not scored. DPS and armor
ties use item level, then rarity. Exact ties retain currently equipped gear.
Stat detection reads English tooltips, including healing enchants.
Equipment selection checks equippability, level, and red tooltip requirements;
ordinary weapons and shields do not need a usable on-use effect.

Only **already-bound item instances** in carried bags or your current weapon
slots are eligible. Unbound items and items whose binding cannot be confirmed
are always skipped, even if their item name/ID matches a bound copy.
The macro checks the actual instance's binding and identity again immediately
before pickup; it never equips by item name/ID or accepts a binding prompt.

Gear changes happen **only when you press the macro, outside combat**, with an
empty cursor. Selection is recomputed on every press, so a stale tooltip or
rearranged bag cannot select an unbound replacement. Complete pairs are required;
missing gear causes no action. Paladins cannot use staves, so **BestStaff** does
nothing for them. Normal equipment restrictions and available bag space still
apply; a refused swap may require another press after making space.

Managed equipment macros refresh their main-hand tooltip outside combat on
bag, equipment, level, login, and item-data updates. The same marker/unchanged-body
ownership rules apply as for BestFood/BestDrink. They require **m_macro** enabled
to equip anything; refreshing, creating, or previewing a macro never equips gear.

### m_professions

Disabled by default. The module contains **Fishing** and **Enchanting** subtabs;
switching pages does not enable/disable either feature or change settings.
The module's main enable checkbox controls both.

#### Fishing

In `/mutils` → **m_professions** → **Fishing**, click the fishing-key
button and press a keyboard key or modifier combination (for example `CTRL-G`).
**Escape** cancels capture; **Clear key** removes the assignment. No key is
assigned by default, and normal permanent bindings are never rewritten.

Enable the module, learn Fishing, and carry a usable fishing rod:

1. If needed, press your key to equip the best usable bound or non-bindable rod.
2. Press again to cast, or cast immediately if the best rod is already equipped.
3. When you see/hear the bobber splash, press the same key to reel in.
4. Finish looting normally, then press again for the next cast.

Rods are ranked by their permanent Fishing bonus, read from English tooltips;
temporary lures do not affect ranking. Ties keep the equipped rod.
Non-bindable rods, such as ordinary white fishing poles, can be equipped even
though they are not soulbound. **Unbound rods that can become soulbound must be
equipped manually**, including duplicate copies of a bound rod. Unknown binding
types are not allowed unless the item is already bound.
Each equipment press reselects and verifies the exact item's binding safety and GUID,
and only changes gear outside combat. Polling and settings never equip anything.
Level and red-tooltip requirements are respected, locked rods are skipped, and
normal equipment/bag-space restrictions still apply. Your original weapons are
not restored automatically.

Your first Fishing cast opens a draggable **Fishing session** frame, including
when casting from a normal action bar without a configured fishing key.
It lists collected items with icons, quantities, and elapsed time since the first cast,
including breaks between casts. Only collected fishing loot counts; unrelated
loot and items left in the loot window are excluded. The item list scrolls.
The frame displays at 70% scale and shows Fishing skill as **16/125 (+6)**: current base skill,
skill cap, and skill gained since the first cast, excluding equipment and lure bonuses.
Click **End session** to clear the totals and hide the frame; the next cast
starts a fresh session. Removing your pole does not end it. Disabling the module
hides the frame and stops collecting catches until re-enabled, without clearing
the session or pausing elapsed time. Sessions are not saved across reloads or logouts.

Hover an item's icon or row for the standard item tooltip, like hovering in a bag.
Each row shows that item's total vendor value and, when available, auction
estimate for the caught quantity. Prices use gold, silver, and copper icons.

**Tightly Sealed Trunks** caught during the current session are tracked by item
instance. When you collect the first item from one, the trunk is removed from
the session totals and replaced by its collected contents, including their
vendor and auction values. Opening and closing without collecting anything
keeps the unopened trunk counted. Partially looted trunks can be reopened
without subtracting the trunk twice. Older trunks and unrelated containers
are excluded; opening and looting remain manual.

The frame shows the total **vendor value** of collected items. If Auctionator's
pricing API is available, it also shows an **estimated auction value** using its
saved per-item prices multiplied by caught quantities. The item count, vendor
total, and auction total appear directly above their matching table headers.
These are alternative
valuations, not combined income; the auction estimate excludes fees and deposits
and does not guarantee a sale. No auction scans are started. Missing prices are
excluded, with partial totals marked **\*** and missing row prices shown as
**Unpriced**; uncached vendor data and
Auctionator price changes refresh automatically.

The key is temporarily borrowed with Fishing learned and either a pole equipped
or an eligible bound or non-bindable rod in your bags. Typing, clearing the key, removing all
eligible rods, or disabling the module releases
the override. Combat releases it through a secure state driver; protected
cleanup waits until combat ends, even if the module was disabled meanwhile.
Key choices save per character.

Casts use a secure action button; reeling uses the game's `INTERACTTARGET`
binding. Soft-interact settings are temporarily adjusted while fishing so the
game can select the bobber, then restored. A newer setting changed by you or
another addon is not overwritten on restoration. Saved originals also allow
cleanup after `/reload` or a normal logout; a crash cannot guarantee saving them.

**Every equip, cast, and reel requires your own keypress.** This does not detect bites,
fish automatically, apply lures, change sound, or enable auto-loot.
Face the bobber: soft targeting can choose another nearby object, and normal
interaction-range restrictions still apply.

Implementation references:
[KW One-Button Fishing](https://github.com/Krool/KroolWorldForever/blob/main/docs/features/fishing.md)
and [One Button Fishing](https://www.curseforge.com/wow/addons/one-button-fishing)
document the secure cast/temporary interact-binding approach on Forever 1.60.1.
Actual bobber interaction and secure input behavior still require in-game testing.

#### Enchanting

With **m_professions** enabled, hovering disenchantable weapons or armor adds an
**Expected disenchant (est.)** line to the normal item tooltip and clicked item links.
The value is per item, using Auctionator's saved material prices:

`expected value = sum(probability × quantity × material unit price)`

There is **no Auction House cut**, setup/salvager cost, item purchase cost, or
Arcane Salvager yield bonus in this estimate. It is the expected market value of
ordinary disenchant materials, not guaranteed proceeds or profit.

Drop probabilities come from the installed Auctionator's
`Constants.DisenchantingProbability` tables, selected by the item's detailed
item level, quality, and weapon/armor class. Separate quantity outcomes are
weighted individually and combined by material; required character level is
not used. Only Era materials are accepted, so later-expansion rows in the
shared Auctionator database cannot produce a misleading TBC/Retail valuation.

Auctionator is optional for Fishing but required for disenchant estimates.
No auction scans, item destruction, or equipment changes are performed.
Missing Auctionator, material prices, or supported probability data produce an
unavailable message, never a partial sum presented as the full expected value.
Hover again after item data or auction prices become available.
Items explicitly marked **Cannot be disenchanted**, shirts, tabards, fishing
poles, and non-equipment do not receive a value.

**Probability research:** public Forever disenchant tools still describe their
odds as estimates based on Classic tables, not published Blizzard Forever odds
([wow.gg](https://wow.gg/auction-house/forever/disenchant)).
[EnchantQuex](https://github.com/Zorgie/EnchantQuex) documents estimating
probability and average quantity from observed disenchants, grouped by quality,
class, and item level. An [open Forever report](https://github.com/ClassicWoWCommunity/forever-bugs/issues/351)
also documents differences from historical Classic weapon results.
The tooltip therefore always labels the result as an estimate; it does not
claim exact server probabilities or attempt live web requests.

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

Use **Edit groups** to create, rename, or delete buff groups. The left-hand list
contains your saved groups and all available built-in presets. Select one,
check **Track this group**, then **Save** to enable reminders.
Use **Find spells** to search by name (partial,
case-insensitive matches) and click results to add members. Search includes your
spellbook, active buffs, presets, and saved groups, not every spell in the game.
An exact name or ID may also resolve through the client's spell lookup.
Each search result and group member represents **all ranks** of that spell.
Group members appear in a scrollable icon grid:
hover for the spell tooltip and ID, or click an icon to remove it. Unknown spells
use a question-mark icon. Additions and removals are drafts until you save the
group. Buff tooltips in the main list also show their spell IDs. Select groups
from the scrollable tabs on the left; the selected group's editor appears on the
right. Use **New** to create a group and **Save** to apply edits.
Save before switching groups or closing the editor; **Delete** applies immediately.
For presets, **Reset** beside **New / Delete** restores the default name and
members in the draft. Click **Save** to apply; tracking and conditions are kept.
Reset stays available after renaming a preset saved through this editor and is
disabled for custom groups.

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
groups; other selections stay individual. Deleting a saved group removes its
tracking and edits, but a matching built-in preset remains available untracked.
Group edits, membership, and tracking persist across reloads and can be changed
while the module is disabled.

The left-hand list includes those three defaults plus
**Mage armor**, **Hunter aspects**, **Paladin seals**, **Shaman elemental shield**,
**Intellect**, **Fortitude**, **Spirit**, **Shadow protection**, **Mark of the
Wild**, and **Well Fed**. Intellect through Mark of the Wild pair their
single-target and group-wide versions.
The shield preset includes Forever's Water Shield, and the seal preset includes
Seal of Fury. An "any seal" reminder does not check seal twisting or require a
particular seal; edit the members to accept only the buffs you want.
The **Well Fed** preset uses one representative spell: any active buff with
the same localized name satisfies it, regardless of spell ID or food stat bonus.
It does not accept unrelated food buffs with different names.

An unsaved preset opens as an **untracked draft**. Review its name and members,
check **Track this group**, then **Save**. Nothing is saved merely by browsing
or selecting, and there is no separate import step. A saved group with the same
name replaces the preset's sidebar entry, preserving its members, conditions,
and tracking state. Renamed/custom groups remain alongside the available presets.
Edits belong to the current **On me** or **On party** scope and persist per character.

**Blizzard buffs** opens an optional, read-only browser of the client's Group
Buffs list and personal-aura entries from its cooldown-manager categories.
Search by name or spell ID, select an entry to preview, then save it like any
other group. Each spell starts its own draft: linked spells and display
categories are **not** assumed to be equivalent buffs. Use curated presets for
known equivalents or add members yourself with **Find spells**.
Available entries depend on what the client exposes, not a complete spell
database. If the API is unavailable, its data is not loaded, or you open the
browser in combat, an explanation is shown; try reopening out of combat.
This does not alter Blizzard's frames/layouts or bypass aura restrictions.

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
| `IfPetActive()` | Your own pet is summoned and alive |
| `IfWarlockImpActive()` | You are a warlock with a living Imp summoned |
| `IfWarlockVoidWalkerActive()` | You are a warlock with a living Voidwalker summoned |
| `IfWarlockSuccubusActive()` | You are a warlock with a living Succubus summoned |
| `IfWarlockFelhunterActive()` | You are a warlock with a living Felhunter summoned |

Pet conditions have preset buttons in the condition editor. They always check
your own pet, including for **On party** rules, and update on pet changes,
death, and revival.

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
auras, live reminder updates, condition persistence, stats sampling,
attribution, rate windows, reset, long-term snapshots, class-colored health bars,
hook repainting, flight timing, learned estimates, macro scopes and creation safeguards, preset/import previews,
read-only Blizzard discovery, and persistence.
Check appearance and behavior in-game as well; mocks do not replace client testing.

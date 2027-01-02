# m_utils

Personal utility addon for WoW Classic Era (`_forever_`, Interface 16001).
Features are **modules**: separate files that can be enabled/disabled independently.

## Layout

```
m_utils/
  m_utils.toc              <- load order (add new module files here)
  Core.lua                 <- registry, saved state, lifecycle, slash commands
  ConfigStyle.lua          <- buttons, tabs, dropdowns and list rows for settings pages
  ConfigPad.lua            <- controller navigation for the options window
  Config.lua               <- options window: group tabs and a list of features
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
    m_userinterface.lua    <- class-colored health bars and optional low-mana warning
    m_flight.lua           <- flight timer with bundled route estimates
    m_navigate.lua         <- waypoints: /way, list, map markers and arrival
    WaypointBeam.lua       <- follows a waypoint and draws its beam
    m_supplies.lua         <- automatic vendor purchases and low-item warnings
    SuppliesOpener.lua     <- opens looted containers
    m_addon_extender.lua   <- extensions and fixes for installed addons
    m_gamepad.lua          <- Quick Chat and gamepad, mouse, and keyboard wheels
    QuickChatBar8.lua      <- secure Macro Wheel with its own actions
    WheelStatus.lua        <- cooldowns, counts and gray icons on the open wheel
    QuickChatHints.lua     <- the controls shown in Quick Chat
    QuickChatQuests.lua    <- the Quests tab of Quick Chat
    QuestItemWheel.lua     <- finds the items of the Quest Item Wheel and the Item Wheel
    QuickChatQuestParty.lua <- party members' quests and progress
    QuickChatQuestMap.lua  <- its Show on map button
    QuickChatLog.lua       <- recent player chat, its links and coordinates
    QuickChatLogPane.lua   <- the Chat tab of Quick Chat
    m_auction.lua          <- items to sell with prices, beside the auction house
    AuctionBuy.lua         <- the buy bar below the auction house results
    AuctionPad.lua         <- controller buttons for the buy bar
    m_macro.lua            <- account/character macro creation
    MacroBuilder.lua       <- gameplay command/condition building blocks
    MacroConsumables.lua   <- managed food/drink/potion selection and updates
    MacroEquipment.lua     <- bound-only weapon/shield/caster off-hand selection
    m_professions.lua       <- profession subtabs and one-key fishing
    FishingRod.lua          <- fishing-bonus ranking and safe rod equipment
    ActivitySession.lua     <- shared loot/crafting session display and values
    ActivityTracking.lua    <- manual/automatic starts and owned loot detection
    ActivityHistory.lua     <- completed sessions, best zones and deleting
```

## Using it

| Command | Action |
| --- | --- |
| `/mutils` or `/mutils config` | Open the options frame |
| `/mutils list` | List modules and their state |
| `/mutils enable NAME` | Enable a module |
| `/mutils disable NAME` | Disable a module |
| `/mutils toggle NAME` | Toggle a module |
| `/way 46, 74 Name` | Add a waypoint in your current zone; the name is optional |

Module names are case-insensitive. Settings persist per character in
`m_utilsDB` (`SavedVariablesPerCharacter`), including module states, tracked buffs,
groups, conditions, and positions. Each character has independent settings.
Existing account-wide settings from older versions are not automatically migrated;
each character starts with defaults when switching to this version.
The options window has two panes: the features on the left, in five groups with plain names, and the
selected feature's settings on the right.

| Group | Features |
| --- | --- |
| Controller | Wheels & Quick Chat (`m_gamepad`), Macros (`m_macro`), Auction house (`m_auction`) |
| Combat | Buff reminders (`m_buffs`), Threat (`m_aggro`), Health & mana (`m_userinterface`) |
| World | Minimap button (`m_map_icon`), Waypoints (`m_navigate`), Flight timer (`m_flight`) |
| Gold & skills | Fishing & activity sessions (`m_professions`), Supplies (`m_supplies`), Hourly stats (`m_stats`) |
| Extras | LayerSwap (`m_addon_extender`), Error log (`m_taint`) |

Click a feature to see its settings; the checkbox beside it turns the module on or off. The search box
finds a setting in any feature by its name or explanation.

Hold LT + RT and press Menu to open or close the window with a controller, outside combat. The button below the
features changes the shortcut: click it, hold the new buttons and let go. For a keyboard key, bind **Open settings**
in WoW's key bindings.

With a controller, press the D-pad to start. Up/Down move through the features and show each one,
A or Right goes to its settings, and B or Left comes back. X turns the feature on or off, L1/R1 go to the
next feature and L2/R2 scroll. Left/Right change a slider. Moving the mouse switches back. In combat the
buttons control the game.
All production modules are enabled by default for new characters; existing saved
on/off choices are preserved. This does not create
macros, assign a fishing key, or enable Activity auto-start choices.

### m_gamepad

The Macro Wheel has four wheels per character with up to 12 actions each,
without using action bar slots. In settings, choose a slot on the wheel and then a spell, item or macro
from the list beside it, or drag one onto the wheel. With a controller, the right stick points at a slot
and the D-pad goes around the wheel without leaving it. The slot you are on is the one you fill. A goes to the list,
X empties the slot, L1/R1 go to your other Macro Wheels and B goes to the wheel tabs. A on a tab goes back to its wheel.
Actions on Action Bar 8 are copied to the first wheel once; the bar itself is not changed.
While a wheel is open, L1/R1 or Left/Right on the keyboard go to your other Macro Wheels, in combat too.
Wheels without actions are skipped, and the names beside the title show which wheel comes next.
Each wheel opens separately: bind **Open Macro Wheel** (2, 3 or 4) in WoW's key bindings, or drag
its macro from settings. Wheels can be named in the settings tab.
With a controller, press A on a wheel's icon (or the Quick Chat icon) in settings, then the button it should be on:
a D-pad or face button with LT, RT or both held, or the D-pad alone. It goes into that slot of the game's controller
bars, on the page shown. A slot that is in use asks for a second press first. Outside combat only.
**Slots** sets how many slots each wheel has: 4, 6, 8, 10 or 12. Actions in removed slots are kept and return
when the slots do. Up/Down select occupied slots, Enter uses the selection,
and Escape cancels. Click an icon with the mouse. Tilt the right stick and let it go to use
an action, or press A/R3; B cancels. The open wheel shows cooldowns and counts, and grays out what you
cannot use now, in combat too. A macro shows the state of the spell or item it would use, when the game can tell. **Use on stick release** turns the release off.
Release needs the game's `GamePadStickAxisButtons` setting, which is on only while the wheel is open. Wheel bindings temporarily
override their normal bindings. Action use is designed to work in combat.

The **Quest Item Wheel** fills itself with up to 12 usable quest items from your bags, nearest quest first, starting at the
top. Items without a known distance and items of finished quests come last. Drag its bag icon from settings, put it on a
controller button, or bind **Open Quest Item Wheel**. A, R3 or Enter without choosing uses the nearest item. The items
are updated when the wheel opens and as combat starts, and stay as they are during combat. With Questie loaded, its
data helps match items to quests.

The **Item Wheel** does the same for every other item in your bags that has a use, such as potions, food and the
Hearthstone. Items are in bag order, so move them in your bags to change the order. Above 12 items it continues on
Item Wheel 2 and 3, for up to 36 items. L1/R1 or Left/Right go between the Quest Item Wheel and the Item Wheels, in
combat too; empty ones are skipped. Here you always choose an item first. Drag its icon from settings, put it on a
controller button, or bind **Open Item Wheel**.

Quick Chat opens with `/quickchat`, its binding, or its draggable macro. Use
Q/E to change tabs, Up/Down to select, Left/Right to page, Enter to
use, C to change channel, and Escape to close. Mouse buttons and gamepad
controls also work. **Slots** in settings sets how many entries (4 to 12) are on the wheel
at a time; the rest go on further pages. Quick Chat consumes keyboard input while open.
**Count uses** in settings, on by default, counts how often you use each message and emote. Press
**Sort by most used** to put those first in the shown list. The order never changes by itself.
On a wheel with hidden entries, X or H shows them in gray, and hides them again. This applies to Messages,
Emotes and Console until you next open Quick Chat; **Toggle hidden** on the Console wheel does the same.
The Console wheel starts with group actions. **Ready check**, **Role check** and **Pull countdown** (10 seconds)
are for the group leader or a raid assistant, and **Reset instances** for the group leader or when alone.
**Roll 1-100** and **Leave party** work for anyone. Pull countdown, Roll, Reset instances and Leave party need
A, R3, Enter or a click, not a stick release.
Views 2-5 and Save view 2-5 start hidden; select them in the Console settings tab and check **Show on wheel** to use them.
The controls at the bottom show your controller's own button icons, or key names after you press a key.

The **Quests** tab lists your quest log beside the selected quest's objectives and full text.
Left/Right on the D-pad or keyboard sorts by zone (your current zone first), progress, level or distance (nearest first, in yards);
the choice is saved per character. LT/RT or Page Up/Page Down jump between groups, and the right
stick or mouse wheel scrolls the text. A, R3 or Enter sends the quest link. X sends the link with
your progress, leaving out objectives that do not fit in one chat message. A mouse click selects
a quest, and the two buttons send it.

In a party, a number such as 2/3 on a row shows how many party members have the quest. The selected
quest also lists each member and their progress. Party members do not need an addon.

The **Chat** tab, one LB press from opening, lists recent player chat, newest first. Left/Right filters it: All, Links,
Whispers, Group (with guild) or Channels. The selected line shows its item or quest link in full: items with what you
wear in that slot, quests with whether you have or completed them. LT/RT or Page Up/Page Down change link, and the
right stick or mouse wheel scrolls. A, R3 or Enter replies where the line came from and Y or C whispers the player,
both with a message from the Messages wheel. X invites the player. View or M adds a waypoint from
coordinates or a map pin link in the line, in the zone the line names, or else the zone you were in when it arrived. A reply to a public channel needs A, R3, Enter or a click, not a stick release.
Lines are kept until you log out or reload, up to 100 each for nearby, group, whispers and channels.
Text the game hides from addons is left out.

**Show on map** (View on a controller, or M) opens the quest in the game's own quest log, which
moves the map to it, and selects it there: its marker and area are highlighted, replacing any
other quest or waypoint you were following. It works only outside combat. The first time the log opens, a quest that is
not tracked can need a second press; a chat line says so.

### m_addon_extender

Enabled by default. Optionally enable
**Accept invites while swapping layers** (off by default).
A swap action opens a 10-second invite window.
Any group invite in that window may be accepted, including unrelated invites.
The extension does not leave the accepted group. The invite popup may stay open after joining.
No LayerSwap patch is required. See [setup and verification](docs/layerswap-autoaccept.md).

At login and `/reload` it also turns off a stick setting (`GamePadStickAxisButtons`) that Forever Controller Tweaks can leave
on when you switch characters. Left on, Blizzard's own spell wheels close as soon as you tilt the stick. Characters
with one of that addon's rings or Healer mode on a button keep the setting.

### m_navigate

Enabled by default. Waypoints show as numbered stars on the minimap and world map, and save per character.

- `/way 46, 74 Gold vein` adds one in your current zone. The name is optional, and the comma too.
- `/way Westfall 46, 74 Gold vein` adds one in another zone. Write the zone's full name in the game's language.
- `/way #1436 46, 74` uses a map ID.

**Following and the beam.** A new waypoint is followed right away; **Follow** in the settings list moves to another.
The followed waypoint becomes the game's own map pin, with a gold beam of light and its name at the point. The beam is
drawn on the screen over hills and buildings, so you can see it from far away. It disappears while the point is off
screen; the game's own marker then shows the direction. There is no beam where the game gives no position, such as
another continent. Quests, map pins and your corpse get a blue beam when the game follows them; choosing one of those
replaces the waypoint until you press **Follow** or add a waypoint. For a quest with an area, the beam stands at the
nearest part of its border and disappears while you are inside. **Show beam** and **Beam for quests and other
targets** turn the beams off. **Beam design** changes the look: Soft light, Thin line, Pillar, Arrows, Sparks or Spiral. The game follows one point at a time, and its in-game navigation setting must be on.

In combat or with the world map open, a change of the followed waypoint waits until that ends, because the game can
block it. Pins set by you or another addon are not removed.

**Remove on arrival** (on by default) removes a waypoint within the **Arrival distance** (15 yards by default) and
follows the nearest one left. Flying over it does not count, and neither does adding it where you already stand.

The list shows each waypoint's name, place and distance in yards, also for other zones on the same continent. Click a
name to change it. Hover a star on either map for the same details. Distant minimap stars stay at the edge to show the
direction. With OpenMap installed, stars also appear across its seamless map.

Disabling the module hides the stars and beam without deleting waypoints. Only one addon should own `/way`; disable
conflicting waypoint addons.

### m_supplies

Enabled by default with an empty item list. Add food, water, ammo or any other vendor item from the **Add item**
list (the last vendor's items and your bags), or drop it on the page. Each item has a checkbox and two amounts:

- **Buy** and **Keep**: with Buy checked, opening a vendor that sells the item buys up to this amount, once per visit. Bundles are bought whole, so
  you can get slightly more. Items that cost anything but gold are skipped. Chat shows what arrived and its cost.
- **Warn below**: shows a draggable icon with the remaining count and prints one chat line. 0 turns it off.

**Open looted containers** opens clams, bags and boxes that came from a loot window. It waits for combat, casting,
fishing and open vendor, bank, mail, trade or auction windows to end, and for a free bag slot. Locked boxes and
containers you got any other way are left alone. A container that does not open is tried three times.

### m_auction

Enabled by default. It adds a buy bar and a sell list to Blizzard's auction house.

**Buying.** Search as usual and choose a result. It opens in the bar below the results instead of on a new page. Set the amount with - and +, **1**, **Stack** or **5 stacks**, or type it; the total
follows. The amount you last bought of an item is remembered per character. For gear, - and + step through the auctions, cheapest first.

- **Ask before buying** is on by default: **Buy** gets the final price, and **Confirm** pays it.
- **Price**: with that setting off, one press buys at the price you saw or lower. If the price went up, it still asks.
- **Wait...**: the game allows only a few auction house requests at a time. The button is ready again after a moment.
- **Details** opens Blizzard's own page, with every auction and bidding. Auctions without a buyout are only there.

With a controller the cursor stays in the results, and the bar shows what each button does:

| Button | Does |
| --- | --- |
| A | Puts the result in the bar |
| X | Buys, and confirms |
| B | Cancels before you confirm; otherwise closes the window as usual |
| L1 / R1 | One less or more, in fives while held; for gear, the previous or next auction |
| Y | Goes to the search box; press it again there to search for the text in it. After searching, the cursor goes to the first result |
| Right stick button | Details |

**Selling.** The auction house shows a list of everything in your bags that you can sell, beside Blizzard's window
and on every tab. Each item shows its minimum buyout and vendor price, both for one.
The items with the largest difference between the two come first, and items without a price last.

Choose an item to put it in Blizzard's sell form, which opens the **Sell** tab and looks up the price again: all you have of it, or one piece of gear, at the minimum buyout.
**Create Auction** posts it. With a controller the cursor goes to that button, and to the next item after posting.

- **No auctions**: nobody sells the item. The form keeps Blizzard's own starting price.
- **Not sure**: only other versions of the gear are for sale, or the game did not answer. The price stays empty until
  you pick one of the auctions beside the form or type it.
- **Not loaded**: a long search on the Buy tab is still loading as you scroll, and asking for prices would cut it off.
  They load on the Sell and Auctions tabs, or when you choose an item.
- **Orange vendor price**: a vendor pays more than the auction house does after its 5% cut.

The module never posts or buys by itself: every purchase starts with your press.

### m_map_icon

Enabled by default. Adds a small gear button anchored to the minimap's circular
border. Left-click it to open or close settings, just like `/mutils`. Drag with
the left mouse button to slide it around the border; its position saves across
reloads. Disable **m_map_icon** in its module tab to hide the button; this setting
also persists across reloads.

Right-click starts an Activity session; it does not replace an existing running
or paused session. The **m_professions** module must be enabled. Shift-right-click
runs `/reload` outside combat. Both actions can be independently disabled in the
**m_map_icon** tab and save per character; both default to on. Left-click and
dragging are unchanged. Reload uses a secure click action and is unavailable in
combat; reload-setting changes made in combat take effect after combat ends.

### m_aggro

Enabled by default, with **Show threat on nameplates** on. **Include yourself**,
**Show portrait panel**, and **Highlight enemies on other party members**
default to off. Existing saved choices are preserved.
Enable **Show portrait panel** for a compact grid of mob portraits; hover a
portrait to see the mob's name and current target.

When **Highlight enemies on other party members** is enabled, a compact
red **! Attacking NAME** marker sits just above each visible enemy nameplate when
that mob is in combat targeting another living party member. It clears when the
mob targets you, leaves combat, dies, or its nameplate disappears. This shows the
current target—not historical threat—and can also flag mobs you never held aggro
on. The marker does not intercept normal nameplate clicks.

**Show threat on nameplates** shows your threat and your living active pet's
threat against each tracked enemy in combat. `You N%` and `Pet N%` measure
progress toward pulling aggro, with 100% at the pull threshold. When you hold
your current target, `Hold N%` instead estimates your hold (100% secure,
0% at the bottom of the hold scale). Both segments appear when available.
Client restrictions or missing data can hide numbers; a coarse state badge
(`OK`, `!`, `!!`, red `!`) may replace the player segment. The label clears
when no usable threat remains, the mob leaves combat, dies, or its nameplate
disappears. This display is independent of
**Include yourself** and **Highlight enemies on other party members**.

Uncheck **Show threat on nameplates** to hide threat labels without changing
party-member highlights or the portrait panel. All options persist per character
and update immediately; nameplate indicators continue while the panel is hidden.

Check **Include yourself** to also list enemies targeting you in the portrait panel;
it does not affect your nameplate threat labels. Options can also be configured
while the module is disabled.
Only attackable enemies in combat whose current target is a living party member
are listed. Duplicate unit references are merged by enemy GUID; different mobs
with the same name remain separate portraits.

Turn on enemy nameplates (**V**) for the best coverage. The module observes
nameplates, your target/focus/mouseover and their targets, party members' targets,
and available boss units. **WoW cannot enumerate all nearby mobs**: enemies without
an accessible unit token cannot be shown. The portrait panel requires an eligible
current target and does not include raid-wide tracking or pets.

The panel updates on target, nameplate, party, and combat events, at most ten times
a second however many arrive, with a quarter-second refresh without any. It hides when empty and scrolls when more
than eighteen enemies are shown (six portraits per row). Drag the title to
reposition it; the position and enabled state persist across reloads.

### m_stats

Enabled by default. All counters, samples, active time, snapshots, and the selected
window are stored per character. It collects datapoints while enabled;
everything is displayed in its own tab, with no floating
window. Rates are shown for net gold, gold earned and spent, XP, kills, deaths,
honor gains, reputation gains, and quests. Gold earned is split into loot,
vendors, mail, auction house, and quest rewards; gold spent includes a repairs
line. Quest XP is tracked separately. Kill rates and mob-XP attribution are
shown as **Unavailable**: this client restricts combat-log event registration
to Blizzard's UI. Total XP and the other statistics continue to work.

Choose a rate window in the tab: **5 min**, **15 min**, **1 hour**, or **Login**
(since the current login). Samples are stored every 2 minutes per character, and
the last hour of played time is kept, so rates survive `/reload` and logouts. Rates use accumulated
in-game time: logged-out time never counts, and history is not cleared on login.
**7 days** shows totals instead of rates: one column for each of the last seven days, their sum, and the time
played. Older days are dropped. Samples saved by older versions are turned into daily totals once.

**Reset stats** clears rate history, counters, and active time but keeps the
current gold balance, the daily totals and all long-term snapshots; window choices and saved data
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

### m_userinterface

Enabled by default. Colors the health bar on your player portrait frame and on
the target frame with that unit's class color. NPCs and disconnected units keep
Blizzard's default health bar appearance. The module observes color changes and
reapplies class colors without changing bar values, textures, or layout.
Disable **m_userinterface** in its tab to restore the client's latest colors and the
original texture desaturation state.

Use **Color your health bar** and **Color your target's health bar** in settings
to control each frame independently. Both settings save immediately, apply while
the module is enabled, and persist across reloads.

Enable **Blue screen edge when mana is low** for an optional blue warning
similar to the low-health effect. Set the threshold from 1–100% (default 20%).
The warning only appears while alive with mana as your active resource, and stops
when mana reaches the threshold. Existing `m_frames` settings migrate automatically.

### m_flight

Enabled by default. Shows a timer while taking a
flight path. Routes with a bundled time show an estimated countdown; other routes show elapsed time.
Each direction has its own time, and a route without one is added up from its stops when all of them are known.
Estimates account for the Frequent Flier perk. The addon does not learn times from your flights.
The timer hides on landing, not when the estimate reaches zero.

Drag the timer with the left mouse button during a flight to reposition it.
The position is saved per character. Requesting an early landing switches to elapsed time. Reloading,
logging in, or enabling the module mid-flight starts an elapsed-only timer
from that point. Times learned by older versions stay in `m_utilsFlightDB` but are not used.

### m_macro

Enabled by default, but never creates macros automatically. Open `/mutils` and
select **Macros** in the **Controller** tab. The **Predefined macros** subtab keeps the preset workflow;
**Macro builder** provides category dropdowns for gameplay commands and conditions. Both keep
their editable drafts while switching (drafts are not saved across reloads).
Choose **Sit**, **Skull**, or **Ping** in **Predefined macros** to preview a preset,
or type your own name and multiline body. Then click **Add to account** (shared
across your characters) or **Add to character** (current character only).
The added macro is placed on your cursor: click an action-bar slot to place it,
or right-click to cancel placement. Re-adding an identical macro picks up the
existing macro without creating another copy.

In **Import / Export**, check the installed macros to export, generate the export
text, then copy it. To import, paste the text, preview it, check the macros you want,
and click **Import checked macros**. Hover over any row to read its body. Macros
keep their account or character scope; character macros go to your current character.
Existing names in the same scope are skipped. Import is unavailable in combat.

Presets are grouped under **Util** (Sit, all eight raid markers, Ping,
Campfire, Sleeping Bag), **Spell**
(casting and aura presets), **Consumables** (Use item, BestFood, BestDrink,
BestHpPotion, BestManaPotion, BestHealthstone), and
**Equipment** (the four bound-equipment presets below), **Pet**, **Camera**, and
**AddOns**. AddOns includes a layer swap macro for LayerSwap or LayerAnarchy and
activity session start, stop, and pause/resume macros. **Enable m_utils** enables
the addon and reloads the UI; create it before disabling the addon. Existing layer swap macros
must be edited or recreated to support LayerAnarchy. Activity session macros require
**m_professions** enabled. Stopping a session archives it.
Hunters and Paladins also see a category for their class with combination presets
based on existing character macros. These use English spell names and may need editing
for your client language, known spells, or preferences. The Hunter Pet Care preset
revives, calls, or heals a pet according to the macro conditions.
Each category uses the same compact dropdown style as the builder. Hover an
entry for its description; selecting it only fills the editable preview.
**Open WoW macros**, right-aligned beside the module heading, opens Blizzard's
macro window using the same entry point as `/macro`.
Names can contain up to 16 characters; bodies can contain up to 255 bytes.
Raid marker presets use their corresponding marker icons, Ping uses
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
- **Spell (pet attack)** and **Spell (pet attack, mouseover)**: order your pet
  to attack when it has no target, then cast normally or on a hostile
  mouseover followed by your target. Both are also in the Pet category.
- **Cursor spell**: `#showtooltip`, then `/cast [@cursor] SPELL`.

These presets default the macro name to the entered name, shortened to 16 characters.
Scroll the module settings to reach the preview and add buttons.

Spell uses `/cast`. **Spell (no toggle)** uses `/cast !SPELL` to avoid
toggling off spells that support this behavior. Mouseover presets include:

- **Mouseover (friendly)**: living friendly mouseover, then friendly target, then yourself.
- **Mouseover (hostile)**: living hostile mouseover, then living hostile target.
- **Mouseover (any)**: any living mouseover without a friendly/hostile restriction, then normal targeting.

All three mouseover presets include the spell name in `#showtooltip SPELL`.

Interrupt spell adds `/stopcasting` and tries a living hostile mouseover, then
hostile focus, then your normal target. All include `#showtooltip`.
Manually entered names are not validated. Edit the macro name/body as needed
before choosing **Add to account** or **Add to character**. This picker does
not require the **m_buffs** module to be enabled.

Raid marker presets prefer mouseover, then target; raid marking still requires the
usual permissions. Skull uses `/tm [@mouseover,exists][@target,exists] 8` rather than a
blocked `/run SetRaidTarget(...)` call. Existing Skull macros using `/run`
must be edited manually; presets do not overwrite different macro bodies.
Ping prefers mouseover, then target, then a normal cursor ping.
**Sit** previews `/sit`. Adding it reuses an identical existing Sit macro and
upgrades its question-mark icon without changing its commands.

#### Macro builder

Category dropdowns cover Classic Era spell/item commands, attack/target commands, pets,
equipment, action bars, and gameplay movement commands. Chat/emotes, Lua/console
commands, and Retail-only building blocks are excluded.
Each category has one dropdown; selecting an entry inserts it at the body cursor
when the body is selected, or appends it otherwise.
Long menus scroll, while the compact category grid leaves the name/body editor visible.
Hover any menu entry for a description, usage examples where helpful, and
whether it inserts a new line or inline text.
Pet commands include `/petattack [@pettarget,noexists]` as a single block.

Choose a command (for example `/cast`), then its conditions, then type the spell
or item name in the body. Commands insert on a new line; consecutive condition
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

To edit a macro already in the game, choose **Edit Existing** and select its account
or character slot from the icon-labelled list, or use **Icon grid** to select it
visually (hover an icon to see its scope, slot, and name). Change its name or body
using the same builder tools, then choose
**Save Changes**. Saving preserves its icon and scope; it does not place the macro on
an action bar. **Cancel** restores your previous creation draft without saving.
Saving is unavailable in combat or while **m_macro** is disabled.

You can also drag an icon from the grid onto an action bar without editing the macro.
With a controller, press X on an icon in the grid to put that macro on a button, or A on **Add to account** or
**Add to character** to save the macro and then choose its button. It works as described for the wheels.
Both are unavailable in combat or while **m_macro** is disabled. If the macro list
changes while the grid is open, close and reopen it first.

If the macro list changes while you are editing, your draft stays visible for copying,
but saving is disabled. Choose **Cancel**, reopen **Edit Existing**, and select the
macro again. If a save cannot be verified, it may already have applied; reselect the
macro to check it before trying again.

Managed consumable and equipment macros display a warning in the editor. You can
rename them, but their bodies update automatically. To save a custom body, change it
so it is no longer recognized as managed—for example, remove the `# m_utils:` marker.
Normal WoW macro restrictions still apply, including the global cooldown.
Manual `/equip` and `/equipslot` commands use normal item-binding behavior:
**only the predefined Best-equipment macros enforce bound-only selection**.

#### BestFood / BestDrink

In **m_macro**, choose **BestFood** or **BestDrink**, then **Add to account** or
**Add to character**. No spell/item argument is needed. Put the resulting macro
on an action bar directly from your cursor. It starts with `#showtooltip` and uses the selected item via
normal `/use item:ID`, so WoW supplies its icon, tooltip, and item count.
Nothing is consumed until you press it; there are no custom slash commands.

The addon scans carried bags, not the bank. When you do not have **Well Fed**,
**BestFood** prefers usable food whose English tooltip mentions **Well Fed**,
then chooses the largest total health restoration within that group. If none is
available, or you already have Well Fed, it chooses the food with the largest
total health restoration. **BestDrink** follows the same preference for Well Fed
drink and otherwise selects by total mana restoration. If buffs cannot be read,
both retain their Well Fed preference. Level requirements apply to both.
Combined refreshments qualify for both macros; there is no preference for
conjured items, cheaper food, or smaller stacks.
Potions, bandages, recipes, pet-only food, locked items, and unusable items are
excluded. Detection reads English numeric restoration-over-time tooltips;
percentage-based or unrecognized descriptions are skipped.
Uncached items are retried when item information arrives.

Only explicitly created managed macros update when bags change, you level up,
log in, or leave combat. BestFood and BestDrink also update when Well Fed
changes. Updates and scanning are deferred during combat.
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

Enabled by default. The module contains **Fishing**,
**Activity session**, and **Activity history** subtabs; switching pages does not
enable/disable features or change settings. The module's main enable checkbox
controls tracking and profession helpers; history remains readable while disabled.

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

For session tracking, use **Activity session → Start session**, or enable
**Auto-start on Fishing** there. Fishing no longer starts a session by default.
The checkbox also recognizes normal action-bar casts without a fishing-key binding.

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

#### Activity session

Open `/mutils` → **m_professions** → **Activity session**, enable the module,
and click **Start session**. No profession is required: farming mobs works too.
There is only one running session, shared across loot, gathering, crafting, and
disenchanting; changing activities never resets its time or totals.

Independent **auto-start** checkboxes save per character and all start **off**:

- Ordinary loot from mobs and containers (not profession loot).
- Fishing, Skinning, Mining (including smelting), and Herbalism.
- Alchemy, Blacksmithing, Enchanting, Engineering, Leatherworking, and Tailoring.
- Cooking, First Aid, and Disenchanting.

Gathering and recognized recipe casts can start tracking when they begin.
Crafting recipes are recognized by spell IDs learned from opening the character's
profession windows; open the relevant window after learning new recipes.
Ordinary-loot auto-start waits until an item is actually received, not merely
until a loot window opens. The checkboxes only control **starting**, not filtering:
all supported item gains are recorded once a session is running. Individual
items can then be excluded from summaries as described below.

The draggable frame uses **320 × 194.2** base dimensions, adding 36 units for
either summary or 54 for both. A four-column strip shows items,
vendor value, AH estimate, and gold looted, with hourly rates beneath totals.
The item list shows about three rows at a time, with scrolling, icons, quantities,
and bag-style tooltips.
The Activity session tab's **Session font size** slider adjusts text immediately
without resizing the frame. Its **Session scale** slider adjusts the whole frame
from 50% to 150%, in 5% steps. Both settings save per character; scale defaults
to 100%. Scaling preserves the frame's screen position.
Drag the frame to move it; its position saves per character, even after ending a session.
The icon-only **Minimize activity session** button at the far top right collapses
the frame to a compact summary: time, skill, and the same summary strip. It hides the title,
column headers, item list, and Pause/End buttons without stopping tracking; the module
tab's session controls remain available. Click the plus icon to expand again.
The minimized choice saves per character, and the other summary toggles and
hover tooltips still work while minimized.
The session also stores its latest zone while running (not displayed), refreshing it on resume.
Elapsed time includes up to 60 seconds between input or tracked activities, but excludes
time after an inactivity pause and all manually paused/offline time.
The current/recent profession's skill is displayed
as **Fishing: 16/125 (+6)**, excluding equipment/lure bonuses; hover the skill area
for every known profession's current rank, cap, and gain since the session began.
Hover the skill display, item count, vendor total, AH estimate, or gold looted to see
the corresponding hourly rate in a live-updating tooltip. Money tooltips also show
the total if the value is wider than its column. Values of one gold or more omit
copper without rounding; the underlying amounts retain copper precision.
These are session-average rates using active elapsed time. Skill rate combines gains
across tracked professions; item rate counts quantities, not unique item types.
Rates show `--` until elapsed time is positive and exclude paused/offline time.
AH/hour is hidden without Auctionator; partial price data retains the `*` marker.
The **Toggle totals** and **Toggle hourly rates** icons independently show or hide
their summaries: either, both, or neither can be shown, including while minimized.
Enabled icons are bright and highlighted; disabled icons are dim and grayscale.
The choices save per character, defaulting to totals and rates on for new settings;
existing saved choices are preserved. The timer
and controls remain visible when both are off, and item rows always show raw totals.

Left-click **Items**, **Vendor**, or **AH est.** to sort the live rows by quantity
or stack value. Click the selected header again to reverse the order. The arrow
shows the active direction; unpriced rows remain last. A new or restored session
starts in acquisition order. Right-click a live item row to exclude that item ID
from session summaries and rates; right-click again to include it. Excluded rows
remain visible in gray, continue tracking receipts, and keep their tooltips.
Exclusions save with the session, including through reload, and do not carry to a
new session.

Only the client's own-player loot and crafting receipt messages count. Loot
window snapshots identify sources; another party member clearing a slot cannot
add their items to your totals. Uncollected items, purchases, mail, trades, bank
transfers, and direct quest grants are excluded. No combat-log access is requested.
Restricted/secret receipt data is skipped rather than guessed. Raw coin loot,
including the player's share of group loot, is tracked separately in the session
and its history, not included in these **item** valuations. Coin loot does not
start a session by itself. Quest rewards, sales, mail, and trades do not count.

**Tightly Sealed Trunks** acquired during the session are tracked by item
instance. Collecting the first item from one removes the tracked trunk and
replaces it with its collected contents; reopening a partial trunk never subtracts
it twice. Contents of older containers count as ordinary loot, without subtracting
a parent item that was never counted. Opening and looting remain manual.

The frame shows total **vendor value** and, with Auctionator, **estimated auction
value** using saved unit prices and acquired quantities. These are alternative
gross output values, **not profit**: crafting material costs, AH fees, and deposits
are not deducted, and consumed materials are not subtracted from acquired totals.
No auction scans are started. Missing prices show **Unpriced** in rows and **\***
on partial totals; values refresh when cached item data or prices change.

Sessions **auto-pause after 60 seconds without input or tracked activity**.
The timer shows
**Auto-paused** and stops at the 60-second deadline, even if an update arrives
late. Any key/mouse-button press, supported gathering/crafting cast, or accepted
item or coin receipt resets the timer and resumes an auto-paused session, regardless of
auto-start checkboxes. Input is observed without consuming keys or mouse clicks.
Mouse movement alone, unrelated spells, bag changes, and other players' loot do
not reset the idle timer. Manual pauses and sessions restored paused after reload do not
resume merely from a key or mouse press.
The adjacent icon at the top right (**Toggle auto-pause/resume**) enables or
disables this inactivity behavior. It defaults to on; both icon choices persist
per character across sessions and reloads. Bright/highlighted means enabled,
dim/grayscale means disabled. Turning it off resumes an auto-paused session,
but never a manually paused one. Enabling it starts a fresh 60-second idle window.

**Pause / Resume** is available on the session frame and Activity session tab.
Manual pausing freezes elapsed time, items, and skill gains without clearing totals.
A new instance of the last tracked activity automatically resumes the same
session, even if its auto-start checkbox is off; other activities leave it paused.
An existing cast or already-open loot window cannot undo a pause.
Manual Resume allows tracking any activity again.

Sessions save per character on pause, reload, and logout, including item and coin totals,
skill gains, elapsed time, and trunk provenance. They return **paused**, ready
for manual resume or automatic resume on the same activity. Offline time never counts.

**End session** clears the active session and hides the frame. It archives the
session only if it collected items or coins, or gained profession skill. Items
excluded from summaries still count as collected for this check. A still-running cast,
its eventual output, or an already-open loot window cannot auto-restart it;
a new enabled activity or another manual Start is required.
Disabling the module hides the frame and stops collecting items without clearing
the session or pausing elapsed time; its saved copy restores paused after reload.
Auto-start choices also persist per character.
Ending also prints a private chat summary with zone, elapsed time, included item
count, skill gain, vendor value, AH estimate, and gold looted; nothing is sent to other players.

#### Activity history

Completed sessions save per character in **Activity history**, newest first.
Each row shows the date, the session's latest zone, included item quantity, combined profession
skill gain, XP and gold per hour, and estimated AH value. Gold per hour is looted gold plus the vendor value of the items.
Above the list are the best zones for gold and XP per hour, from all saved sessions of a zone together; a zone needs at
least 10 minutes to count. Pause, resume, and reload do not
create extra history entries; only **End session** archives a nonempty session.

Click a row to view its details with date, elapsed time, gold looted, individual profession
gains, item icons, quantities, saved prices, and item hover tooltips. Excluded
items present at the end remain in the details in gray, but do not contribute to
the summary. **Delete session**, pressed twice, removes the session for good; nothing else can be changed.
Older entries show `—` for a date, gold or XP that was not saved.
**Back to history** returns to the list. Viewing history never pauses, resumes,
or replaces a current session, and works with the module disabled.

Prices are snapshots taken when the session ends, not recalculated against later
prices. Missing prices mark partial totals with **\*** and individual items as
**Unpriced**; the AH total shows **Unavailable** if Auctionator was absent.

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
A tracked buff also shows shortly before it ends, for you and for party members, with a sweep that finishes when the
buff does: the last tenth of its duration, but at most 60 seconds. **Warn before a buff ends** changes that limit
(up to 5 minutes) or turns the warning off. In a group, the buff that lasts longest counts.
A new reminder pops in with the same half-second animation as a proc alert.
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

#### Procs

The **Procs** subtab currently supports hunter **Mongoose Bite** (all ranks),
enabled by default. Its icon appears while the game marks the learned ability
usable in its dodge-triggered window, with enough mana and its own cooldown ready.
It hides when the window ends, the ability is consumed, or the data is unavailable.
This follows the client's ability state, including Forever talent changes, rather
than reading combat buffs or guessing a dodge timer. It does not check melee range.
The shared global cooldown does not hide an otherwise available proc.

Uncheck **Mongoose Bite** to stop its alerts. Proc alerts have their own draggable
position and **Lock position** state; the size slider applies to all three panels.
No Cooldown Manager setup is needed. Disabling `m_buffs` also stops proc alerts.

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
| `ActionBarPage(2)` | Your main action bar is on page 2 |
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
`ActionBarPage()` checks your own main action bar, including for **On party**
rules. If the client does not expose `GetActionBarPage()`, it does not match.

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
equipment, spellbook, active-spec, and action-bar page events. Self and party
conditions are independent; `InCombat()`, `InParty()`, `KnowsTrackedSpell()`, weapons, and active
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
- `self:RestorePosition(frame, key, x, y)` — places the frame at the position saved in `self.db[key]`, or at the default offset from the screen center.
- `self:StopDragging(frame, flag, key)` — ends a drag that set `self[flag]` and saves the position in `self.db[key]`.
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
editor controls, controller navigation of the options window, self and party reminders, party subtab separation, restricted party
auras, live reminder updates, condition persistence, stats sampling,
attribution, rate windows, reset, long-term snapshots, class-colored health bars,
hook repainting, flight timing, bundled estimates, macro scopes and creation safeguards, preset/import previews,
read-only Blizzard discovery, and persistence.
Check appearance and behavior in-game as well; mocks do not replace client testing.

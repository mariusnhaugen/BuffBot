# Forever client probe results

Finished probes from [TESTING.md](TESTING.md). The early ones ran on the
Forever beta, which closed on 2026-10-23; since launch they run on the live
servers. The results decided how the port handles each API.

## Interface number

`/dump select(4, GetBuildInfo())`

Result:
`16001`

## Rank 1 lookup by ID

`/dump C_Spell.GetSpellInfo(465)`

Result:
Returns the spell info on a Warrior: ID lookups resolve spells the player doesn't know

## Lookup by name

`/dump C_Spell.GetSpellInfo("Devotion Aura")`

Result:
`nil`

## Battle Shout by ID

`/dump C_Spell.GetSpellInfo(6673)`

Result:
Returns the spell info, with `spellID` 6673 (rank 1, same as Classic)

## Battle Shout by name

`/dump C_Spell.GetSpellInfo("Battle Shout")`

Result:
Returns the spell info, with `spellID` 5242 (the learned rank 2, same as Classic)

## Rank 1 ID known with a higher rank learned

`/dump IsPlayerSpell(6673)`

Result:
`false`: rank 1 ID not known once a higher rank is learned (same as Classic)

## Name lookup for an unknown spell (run on a Warrior)

`/dump C_Spell.GetSpellInfo("Devotion Aura")`

Result:
`nil` (empty result): name lookups only resolve spells in the spellbook (same as Classic)

## Usable with no rage

`/dump C_Spell.IsSpellUsable("Battle Shout")`

Result:
`false, true`: not usable, and the reason is insufficient power (same as Classic `IsUsableSpell`)

## Removed globals

`/dump GetSpellInfo, IsUsableSpell, GetSpellTexture`

Result:
All three are `nil`

## Old checkbox template

`/run local ok, f = pcall(CreateFrame, "CheckButton", nil, UIParent, "InterfaceOptionsCheckButtonTemplate") print(ok, ok and f.Text)`

Result:
`true`, table: the template exists and has a `.Text` label

## Add-on metadata

Should print `2.0.1`.

`/dump C_AddOns.GetAddOnMetadata("BuffBot", "Version")`

Result:
`2.0.1`

## Retribution Aura by ID

`/dump C_Spell.GetSpellInfo(7294)`

Result:
Returns the spell info

## Aura lookup with the buff on

Needs `duration`, `expirationTime` and `isFromPlayerOrPlayerPet`.

`/dump C_UnitAuras.GetAuraDataBySpellName("player", "<buff name>")`

Result:
Returns the aura data, with `duration`, `expirationTime` and `isFromPlayerOrPlayerPet` all present

## Aura lookup without the buff

Should be `nil`.

`/dump C_UnitAuras.GetAuraDataBySpellName("player", "<buff you don't have>")`

Result:
`nil`

## `UNIT_AURA` payload

`/run local f = CreateFrame("Frame") f:RegisterUnitEvent("UNIT_AURA", "player") f:SetScript("OnEvent", function(_, _, u, info) print(u, info and info.isFullUpdate, info and info.removedAuraInstanceIDs ~= nil) end)`, then gain and lose a buff

Result:
`player false false` on gain, `player false true` on loss: not a full update, and `removedAuraInstanceIDs` is only set when an aura goes

## Dropdown template

The menu-based dropdown should exist, so settings can use it instead of the taint-prone `UIDropDownMenu`.

`/dump MenuUtil ~= nil, Menu ~= nil` and `/run local ok, err = pcall(CreateFrame, "DropdownButton", nil, UIParent, "WowStyle1DropdownTemplate") print(ok, err)`

Result:
`true` for all three

## Settings panel

`/bb` with BuffBot loaded

Result:
The settings panel opens

## Keybind

Bind "BuffBot Cast" under Key Bindings > AddOns and press it once with a buff missing

Result:
The binding is listed and casts the missing buff

Since 2.7.1 it's listed under its own Key Bindings > BuffBot section, not AddOns

## Keybind on the settings page (2.6)

`/bb`, set a key on the BuffBot Cast row at the top, press it with a buff missing, and `/reload`. Then rebind it on that row and under Key Bindings > AddOns, out of combat and in combat, and rebind a Blizzard action in combat

Result:
The row sets a working key and it survives `/reload`. Out of combat, rebinding works on both pages. In combat, Blizzard's own rows still rebind, but BuffBot's row fails on both pages with `[ADDON_ACTION_BLOCKED] AddOn 'BuffBot' tried to call the protected function 'SetBinding()'`. BuffBot never calls `SetBinding`: the stack is only Blizzard's `KeybindListener` (`ProcessInput`, then `ClearBindingsForKeys` or `UnbindKey`). Leatrix Plus's row has the same issue, so this isn't BuffBot's registration, and the row stays. Probable cause, not proven: the addon-set `BINDING_NAME_` global is tainted, and the row's `Init` reads it through `GetBindingName` without `securecallfunction`, which taints the key capture. Rebind out of combat

A tester also saw the "blocked from an action only available to the Blizzard UI" popup while changing keybinds. Closed as the same taint from Blizzard's settings code, with no fix on BuffBot's side

Replaced in 2.7.1: the row is gone, along with the rest of the vertical-layout page (see "Settings search" below). The Cast key button that took its place takes the key in BuffBot's own frame and calls `SetBinding` itself, out of combat only, so this in-combat block no longer applies

## Settings search (2.7.1)

Search Settings for a Social word ("chat", "friends"), with only the main BuffBot page changed to an empty canvas page

Result:
Before: `[ADDON_ACTION_FORBIDDEN] AddOn 'BuffBot' tried to call the protected function 'IsUserOAuthed()'`, from `Social.lua` `prereq` under `SettingsPanel` `OnSearchTextChanged`. Search reads the rows of every vertical-layout page, BuffBot's rows tainted it, and on Forever `IsUserOAuthed` is protected. With the empty canvas page: no error. Canvas pages are skipped by search, so the main page is now a canvas page

## Cast key button (2.7.1)

Set the cast key with the button on the BuffBot page: a plain key, one already bound to something, Shift+F, mouse button 4; Escape, right-click; click then enter combat; rebind under Key Bindings with the page open

Result:
All work. `SetBinding` and `SaveBindings` from BuffBot's own code are allowed out of combat on Forever, and the button greys out in combat

## Holy buff in Shadowform

Cast Power Word: Fortitude while in Shadowform

Result:
Castable: casting it takes you out of Shadowform, so BuffBot shouldn't skip it

## Caster buff in a Druid form

Cast Mark of the Wild while in Cat or Bear Form

Result:
Castable: casting it takes you out of the form, so BuffBot shouldn't skip it

## Own-aura filter

Should return the aura with your own aura on, and `nil` with only another Paladin's.

`/dump C_UnitAuras.GetAuraDataBySpellName("player", "Devotion Aura", "HELPFUL|PLAYER")`

Result:
Returns the aura with your own Devotion Aura on, and `nil` with only another Paladin's

## Cast followed by `UNIT_AURA`

If `UNIT_AURA player` prints for each buff cast, the re-check after every cast is redundant and the cast event can be Warrior-only.

`/run local f = CreateFrame("Frame") f:RegisterUnitEvent("UNIT_AURA", "player") f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player") f:SetScript("OnEvent", function(_, e, u) print(GetTime(), e, u) end)`, then cast a buff BuffBot tracks, and refresh one you already have

Result:
`UNIT_AURA player` prints after both the new cast and the refresh

## Button anchor after a drag

Alt-drag the BuffBot button, then `/dump BUFFBOT_MacroButton:GetPoint()`

Result:
`"CENTER", nil, "CENTER", 301.67, 261.67`: no relative frame, so the old anchor frame is gone

## Saved button position

After the drag above, `/reload`, then `/dump BuffBotConfig.buttonPosition`, and check the button is where you left it

Result:
The position is saved and the button is where it was left

## Range event, for group coverage (in a party)

`/run local f = CreateFrame("Frame") local ok, err = pcall(f.RegisterEvent, f, "UNIT_IN_RANGE_UPDATE") print("registered:", ok, err) if ok then f:SetScript("OnEvent", function(_, _, u, r) print(u, r) end) end`, then walk out of and back into range of a party member

Result:
`registered: true`, but nothing printed when crossing 40 yards either way

## Group range check (in a party)

`/dump UnitInRange("party1")` near a party member, then again far away

Result:
`<secret>: true, <secret>: true` within 40 yards, `<secret>: false, <secret>: true` beyond it: the range is checked, but both values are always secrets

## Group range secret check (in a party, out of combat)

`/run local r = UnitInRange("party1") print(issecretvalue and issecretvalue(r))`, then `/run local r = UnitInRange("party1") print(pcall(function() if r then return "readable" end return "readable" end))`

Result:
`true`, then `false` with "attempt to perform boolean test on upvalue 'r' (a secret boolean value, while execution tainted by '*** ForceTaint_Strong ***')": `UnitInRange` is secret even out of combat, and add-on code can't branch on it

## Spell range check (in a party)

`/dump C_Spell.IsSpellInRange("<buff spell>", "party1")` near a party member, then again far away

Result:
`true` near, `false` far, as plain values (not secrets), in and out of combat

## Party aura lookup (in a party, out of combat)

`/dump C_UnitAuras.GetAuraDataBySpellName("party1", "Blessing of Might")` with Blessing of Might on party1

Result:
A readable table, with plain `duration` and `expirationTime`

## Party aura secret check (in a party)

`/run local a=C_UnitAuras.GetAuraDataBySpellName("party1","Blessing of Might") print(a and issecretvalue(a.duration), a and issecretvalue(a.expirationTime))` out of combat, then in combat

Result:
`false false` out of combat. `nil nil` in combat: the lookup returns nothing for a party member in combat, even with the buff on. Group buffing is out-of-combat only, so this doesn't matter

## Party unit state (in a party)

`/run local t={UnitExists("party1"),UnitIsConnected("party1"),UnitIsDeadOrGhost("party1"),UnitIsVisible("party1")} for i=1,4 do print(i,t[i],issecretvalue(t[i])) end` out of combat, then in combat

Result:
`true`, `true`, `false`, `true`, none of them secret, in and out of combat

## Party class and identity (in a party)

`/run local _,c=UnitClass("party1") print(c,issecretvalue(c),UnitIsUnit("party1","player"))`

Result:
The class token, `false`, `false`: the class is plain

## `UNIT_AURA` for party members (in a party)

`/run local f=CreateFrame("Frame") f:RegisterEvent("UNIT_AURA") f:SetScript("OnEvent",function(_,_,u) if u~="player" then print("UNIT_AURA",u) end end)`, then cast Blessing of Might on party1

Result:
`UNIT_AURA` fired for `party1`, `target` and `softfriend`. It fires for party members, and the same change also arrives under the other unit IDs that point at them, so the handler filters to `partyN` and `raidN`

## Raid subgroup (in a raid)

`/run local n,_,g=GetRaidRosterInfo(1) print(n,g,issecretvalue(g))`

Result:
The name, `1`, `false`: the subgroup is plain

## Reagent Economy by name

`/dump C_Spell.GetSpellInfo("Reagent Economy")`, then `/dump C_UnitAuras.GetAuraDataBySpellName("player","Reagent Economy")`, on a character with the Legacy perk

Result:
`nil` both times. It isn't in the spellbook (a search for "reag"/"econ" finds nothing) and it isn't an aura (listing every buff on the player doesn't show it)

## Legacy tree (trait config)

`/run for s=1,100 do local c=C_Traits.GetConfigIDBySystemID(s) if c and c>0 then local i=C_Traits.GetConfigInfo(c) print(s,c,i and i.name,i and i.treeIDs and i.treeIDs[1]) end end`, then `/run for t=1,3000 do local c=C_Traits.GetConfigIDByTreeID(t) if c and c>0 then print(t,c) end end`

Result:
`45 2444392 1118`, then trees 1118, 1187, 1188 and 1189, all on config 2444392. The Legacy perks are a trait config of their own, trait system 45, separate from the class talent config (`C_ClassTalents.GetActiveConfigID()` gave 2444389). Look the config ID up with `GetConfigIDBySystemID(45)` rather than storing it

## Reagent Economy node

Walk the nodes of the four trees with `C_Traits.GetTreeNodes`, `GetNodeInfo`, `GetEntryInfo` and `GetDefinitionInfo`, and print any spell whose name contains "Reag"

Result:
Node 110309, entry 136871, spell ID 1225503, "Reagent Economy", current rank 1

## Reagent Economy detection

`/run print(IsPlayerSpell(1225503), IsSpellKnown and IsSpellKnown(1225503), C_Traits.GetNodeInfo(C_Traits.GetConfigIDBySystemID(45),110309).currentRank)` with the perk, then `/run local c=C_Traits.GetConfigIDBySystemID(45) local i=c and C_Traits.GetNodeInfo(c,110309) print(IsPlayerSpell(1225503), c, i and i.activeRank, i and i.currentRank)` on an account that never learned it

Result:
`true false 1` with the perk, `false 605102 0 0` without it. `IsPlayerSpell(1225503)` tells them apart, so no trait lookup is needed. The Legacy config ID differs per account (2444392, 605102). A first try at "without" (refunding the perk without saving) gave `true false 0`: the perk was still learned, and `currentRank` showed the unsaved refund

## Blessing of Kings IDs

`/dump C_Spell.GetSpellInfo(20217), C_Spell.GetSpellInfo(25898)`, on a character without Kings. A lookup by ID resolves any spell, known or not

Result:
Both resolve, to Blessing of Kings and Greater Blessing of Kings. In Forever Kings is a trained spell from level 20, not a talent. BuffBot only uses the ID to get the client's name, then works by name, so the trained spell is found even if its own ID differs

## Bloodrage then Battle Shout (Warrior, "Always try Bloodrage out of combat" on)

With Battle Shout missing and no rage, the first press out of combat should cast Bloodrage. The second press should cast Battle Shout. Bloodrage does not start combat on Forever.

Press the BuffBot button twice

Result:
First press casts Bloodrage, second casts Battle Shout. In combat the button hides and the keybind gives plain Battle Shout with no "Not ready yet"

Why the option ignores rage: rage drains without an event, so a macro picked by the current rage goes stale. Bloodrage is always tried first out of combat, and the next press falls through to Battle Shout. The Bloodrage line is `[nocombat]`, so keybind presses in combat don't error on its cooldown.

## Button when dead or a ghost

With a buff missing, die, release, then resurrect. The button should hide on death, stay hidden as a ghost, and come back once alive.

`/dump UnitIsDeadOrGhost("player")` at each step

Result:
Hides on death, stays hidden as a ghost, comes back once alive

## Button on a flight path

With a buff missing, take a flight path. The button should hide on takeoff and come back on landing. If it stays up, check whether `PLAYER_CONTROL_LOST` fires on takeoff.

`/run local f = CreateFrame("Frame") f:RegisterEvent("PLAYER_CONTROL_LOST") f:RegisterEvent("PLAYER_CONTROL_GAINED") f:SetScript("OnEvent", function(_, e) print(e, UnitOnTaxi("player")) end)`, then fly

Result:
The control events fire before `UnitOnTaxi` changes (the probe prints `PLAYER_CONTROL_LOST false` on takeoff), so the button stayed up all flight. With the re-check delayed by half a second (`18aeb1d`), it hides on takeoff and comes back on landing

## Spell IDs added for client names

Should print each spell's name: Gift of the Wild, Arcane Brilliance, Prayer of Fortitude, Prayer of Spirit, Greater Blessing of Might, Greater Blessing of Wisdom, Aspect of the Monkey, Wild, Beast, Cheetah and Pack, then Frost, Shadow and Fire Resistance Aura. A `nil` means a wrong ID.

`/run for _, id in ipairs({21849, 23028, 21562, 27681, 25782, 25894, 13163, 20043, 13161, 5118, 13159, 19888, 19876, 19891}) do local i = C_Spell.GetSpellInfo(id) print(id, i and i.name) end`

Result:
All 14 IDs resolve to the expected names

## Non-English client (German)

Log in on a German client with buffs missing. The button should cast each buff, move on once it lands, and hide when fully buffed. The suggestion list should show German names. With a group buff on you, its single-target version should be skipped.

Press the BuffBot button until fully buffed

Result:
Casts work with the German names, the button moves on as buffs land, and the suggestion list shows German names. Group versions untested: the beta is capped below the level for group buffs.

## Weapon enchant lookup

`GetWeaponEnchantInfo` returns `false` for add-ons, and `C_PaperDollInfo.GetTemporaryEnchantmentInfo` returns nothing (it's Blizzard-only). `C_Item.GetWeaponEnchantInfo(0)` works: it returns one entry per enchant type on the main hand.

`/dump C_Item.GetWeaponEnchantInfo(0)` with and without Rockbiter Weapon

Result:
Without: both entries have `hasEnchant=false`. With Rockbiter: the second entry has `hasEnchant=true`, `enchantType=3` (Imbue), `enchantID=29` and `timeLeft` in ms (an hour on Forever). `UNIT_INVENTORY_CHANGED` fires when it lands and when it drops.

The numbers in `BuffBot.lua` come from the client enums. The argument is `Enum.WeaponSlot`: 0 main hand, 1 off hand, 2 ranged. `enchantType` is `Enum.ItemEnchantType`: 0 None, 1 Permanent, 2 Temporary (oils and stones) and 3 Imbue (Shaman imbues *and* Rogue poisons, see below). Permanent enchants don't count. Poisons need both numbers per hand: `invSlot` (16, 17) for `GetInventoryItemID` and `/use`, and `weaponSlot` (0, 1) for `C_Item.GetWeaponEnchantInfo`.

## Poison enchant lookup (Rogue, dual wielding)

`/dump C_Item.GetWeaponEnchantInfo(0), C_Item.GetWeaponEnchantInfo(1)` with a poison on each hand, then again after a few hits, and `/dump Enum.ItemEnchantType, Enum.WeaponSlot`

Result:
Poisons report `enchantType=3` (Imbue), not Temporary, in the second entry of each hand. Main hand: `enchantID=323`, `charges=60` counting down to 59 after hits, `timeLeft` of 30 minutes in ms. Off hand: `enchantID=22`, `charges=0` (a poison without charges). The enums match the numbers above, and off hand is weapon slot 1. Before 2.8.3, BuffBot looked for Temporary, so it never saw a poison and kept offering it.

## Poison and weightstone on one weapon (Rogue)

Applying a poison to a weapon that already has a weightstone, and the other way round

Result:
Both stay on the same weapon, and neither asks to replace the other, so the one-press poison button isn't stopped by a confirmation (checked by the developer, 2026-12-20).

## Shaman imbue IDs

Should print Rockbiter Weapon, Flametongue Weapon, Frostbrand Weapon and Windfury Weapon.

`/run for _, id in ipairs({8017, 8024, 8033, 8232}) do local i = C_Spell.GetSpellInfo(id) print(id, i and i.name) end`

Result:
All four IDs resolve to the expected names

## Shaman imbue on the button

With no weapon enchant, the button should offer Rockbiter Weapon (after Lightning Shield, if that's missing). Once it lands, the button should move on. Removing it should bring it back. An oil or stone should also count, and with no main-hand weapon the imbue shouldn't be offered.

Press the BuffBot button, then right-click the enchant icon by your buffs to remove it

Result:
Rockbiter Weapon is offered, the button moves on once it lands, and removing it brings it back. No main-hand weapon: not offered. A weightstone also counts: Rockbiter Weapon is no longer offered with it on. It reports `enchantType=2`, `charges=0` and `timeLeft` of 30 minutes, in the *first* entry of `C_Item.GetWeaponEnchantInfo(0)` (Rockbiter was in the second), so the entries aren't in a fixed order

## Poison item IDs

Should print each poison's name by rank: Instant Poison to Instant Poison VI, Deadly Poison to V, Crippling Poison and II, Mind-numbing Poison to III, and Wound Poison to IV. A `nil` can also mean the item isn't cached yet, so run it twice.

`/run for _, id in ipairs({6947, 6949, 6950, 8926, 8927, 8928, 2892, 2893, 8984, 8985, 20844, 3775, 3776, 5237, 6951, 9186, 10918, 10920, 10921, 10922}) do print(id, C_Item.GetItemNameByID(id)) end`

Result:
All 20 IDs resolve to the expected names and ranks

## Item API (Rogue, with a poison in the bags)

`C_Item.GetItemCount`, `C_Item.GetItemNameByID` and `C_Item.GetItemIconByID` should exist and return the count, the client's name and an icon.

`/dump C_Item.GetItemCount(6947), C_Item.GetItemNameByID(6947), C_Item.GetItemIconByID(6947)`

Result:
Checked on a Shaman with a Rough Weightstone (3239) instead: `2`, `"Rough Weightstone"`, `135255`. All three calls exist and work

## Item on a weapon by macro

The poison macro uses an item by ID, then picks the weapon: one press should apply it. Checked with a weightstone, which is applied the same way.

A macro with `/use item:3239` and `/use 16`, with a Rough Weightstone in the bags

Result:
One press applies the weightstone to the main hand after the cast

## Weapon dropdowns in the settings

The Shaman imbue and the two Rogue poison dropdowns should show the chosen option, list the client's names, and change the button as soon as an option is picked. Check they fit above the footer.

`/bb`, then pick an option in each dropdown

Result:
Each shows the chosen option and lists the right names, picking one changes the button straight away, and they fit above the footer

## Old template tooltips

`InterfaceOptionsCheckButtonTemplate` and `UIPanelButtonTemplate` with `tooltipText`, `tooltipRequirement` or `newbieText` set, hovered in the settings panel

Result:
No tooltip: the templates don't read these fields on Forever. Fixed with `OnEnter`/`OnLeave` scripts that use `GameTooltip` (`38cd20b`)

## Settings API functions

`/dump Settings.RegisterVerticalLayoutCategory ~= nil, Settings.RegisterAddOnSetting ~= nil, Settings.CreateCheckbox ~= nil, Settings.CreateDropdown ~= nil`

Result:
`true`, `true`, `true`, `true`

## Settings API checkbox

A vertical-layout category with one add-on setting bound to a table, and a checkbox for it:

`/run BBc=Settings.RegisterVerticalLayoutCategory("BBProbe") BBt={} BBs=Settings.RegisterAddOnSetting(BBc,"BBPROBE_X","X",BBt,Settings.VarType and Settings.VarType.Boolean or "boolean","Probe box",false) print(BBs)`, then `/run Settings.CreateCheckbox(BBc,BBs,"Probe tooltip") Settings.RegisterAddOnCategory(BBc) Settings.OpenToCategory(BBc:GetID())`. Hover over the checkbox, tick it, then `/dump BBt.X`

Result:
`RegisterAddOnSetting` takes the 11.0 arguments (category, variable, key, table, type, name, default) and returns a setting. The page opens with the checkbox, hovering shows "Probe tooltip", and ticking it sets `BBt.X` to `true`

## Settings API initializers

`/dump CreateSettingsButtonInitializer ~= nil, CreateSettingsListSectionHeaderInitializer ~= nil`

Result:
`true`, `true`: a vertical layout can hold the Reset Button Position button and the class headings

## Righteous Fury ID

`/run local i = C_Spell.GetSpellInfo(25780) print(25780, i and i.name)`

Result:
Prints Righteous Fury: 25780 is the right ID on Forever

## Settings page on the Settings API

`/bb`, then hover and change each setting (checkboxes and both weapon dropdowns), press Reset Button Position in and out of combat, and `/reload`

Result:
Every control shows its tooltip and changes the button straight away, so `setting:SetValueChangedCallback` fires. The dropdowns built with `Settings.CreateControlTextContainer` work, and the Class Settings header and the Reset button show through `layout:AddInitializer`. Reset is refused in combat. The values survive `/reload`

## Hide Text kept from 2.1.0

Tick Hide Text on 2.1.0 and log out, then install 2.2 and open `/bb`

Result:
Hide Text is still ticked: the `SUGGESTION_LIST` to `HIDE_TEXT` migration keeps the 2.1.0 setting

## Settings shown predicate

`/run local i=CreateSettingsListSectionHeaderInitializer("x") print(i.AddShownPredicate ~= nil)`

Result:
`true`: initializers can be hidden per player, for the tracking dropdown (27) and class-only settings (18)

## Tracking as an aura

With Find Minerals on: `/run for i=1,40 do local a=C_UnitAuras.GetAuraDataByIndex("player",i) if a then print(i,a.spellId,a.name) end end`, then the same with Find Treasure on as well (Dwarf)

Result:
The tracker is listed as a player aura, so the add-on can check it like any other buff. Find Treasure and Find Minerals both show, as separate auras

## Tracking texture

`/dump GetTrackingTexture and GetTrackingTexture()`

Result:
`nil`: `GetTrackingTexture` doesn't exist on Forever. Not needed, since tracking is an aura

## Tracking cast without a key press

With tracking off: `/run C_Timer.After(3,function() CastSpellByID(2383) end)`

Result:
Tracking comes on: `CastSpellByID` isn't blocked for tracking spells, so add-on code can turn tracking on from an event, without the button. The cast triggers a global cooldown, so a second tracker (Find Treasure for Dwarves) has to wait for it to end

## Tracking cast in combat

With tracking off: `/run C_Timer.After(5,function() print("combat:",InCombatLockdown()) CastSpellByID(2580) end)`, then pull a mob

Result:
Tracking comes on in combat. It also showed 18 errors, `EventFunctions.lua:5: attempt to perform boolean test on field 'isFullUpdate' (a secret boolean value, while execution tainted by 'BuffBot')`: in combat, `UNIT_AURA` payloads can be secret. The handler read `isFullUpdate` before checking the unit; it now returns for other units first, and checks `issecretvalue` for the player

## Tracking spell IDs

Each should print its name: Track Beasts, Humanoids, Undead, Hidden, Elementals, Demons, Giants, Dragonkin.

`/run for _,i in ipairs({1494,19883,19884,19885,19880,19878,19882,19879}) do local s=C_Spell.GetSpellInfo(i) print(i,s and s.name) end`

Result:
All eight print their names, in order: the Classic IDs are right on Forever

## Cast checks used by tracking

Should print `true true true` and then a table with `startTime` and `duration`.

`/run print(UnitCastingInfo~=nil, UnitChannelInfo~=nil, C_Spell.GetSpellCooldown~=nil)`, then `/dump C_Spell.GetSpellCooldown(2580)`

Result:
`true true true`, and `GetSpellCooldown` returns a table with `startTime` and `duration`

## Does death drop tracking

With tracking on, die, release and run back. Is tracking still on before BuffBot casts it? Run with BuffBot disabled, or read the chat for a cast.

Result:
Yes: tracking is off after death, and BuffBot puts it back

## Tracking on login and after a res

On a gatherer, `/reload` with tracking off: it should come on. Die and run back: it should come on after you're alive. Turning it off by hand should stick. Then spam an ability straight after a res: tracking should still come on, without "Spell is not ready yet" errors.

Result:
Comes on after `/reload` and after a res, stays off when turned off by hand, and comes on while spamming an ability after a res, with no errors

## Tracking dropdown

`/bb`: the Tracking dropdown should list "Default (…)", only the trackers this character knows, and Off. Picking one should switch tracking straight away. Log on another character: its own choice, not this one's. `/reload`: the choice is kept.

Result:
Lists Default, only the character's trackers, and Off. Picking switches straight away, each character keeps its own choice, and it survives `/reload`

## Find Treasure (Dwarf)

On a Dwarf gatherer, `/reload` with tracking off: the gathering tracker comes on, then Find Treasure about 1.5 seconds later.

Result:
The gathering tracker comes on, then Find Treasure after the global cooldown

## Range events for group members

In a group, `/etrace` while a member walks from out of view into buff range. Does `UNIT_IN_RANGE_UPDATE` fire? What does `UnitInRange("party1")` return?

Result:
`UNIT_IN_RANGE_UPDATE` never fires, and `UnitInRange` returns secret values. Only `C_Spell.IsSpellInRange` works, so range changes need the poll

## Add-on message prefix

`/dump C_ChatInfo.RegisterAddonMessagePrefix("BuffBot")`

Result:
`0`, success

## Add-on whisper to yourself

`/run local f=CreateFrame("Frame")f:RegisterEvent("CHAT_MSG_ADDON")f:SetScript("OnEvent",function(_,_,p,m,c,s)if p=="BuffBot"then print(m,c,s,issecretvalue(m))end end)`, then `/dump C_ChatInfo.SendAddonMessage("BuffBot","hi","WHISPER",UnitName("player"))`, then 30 of them in a loop

Result:
Nothing arrives: "No player named 'Smiil' is currently playing." `UnitName` gives only the first name (see Player names below). `SendAddonMessage` still returned `0` for all 30, so `0` only means queued, not delivered.

With `GetUnitName("player",true)` as the target it arrives: `a WHISPER Smiil Paladingle false false`. Whisper by the full name from `GetUnitName(unit, true)`

## Player names

`/run local a,b=UnitName("player") local c,d=UnitFullName("player") print(a,b,"|",c,d,"|",GetUnitName("player",true),"|",UnitGUID("player"))`

Result:
`Smiil Paladingle | Smiil Paladingle | Smiil Paladingle | Player-4613-00A108F8`. `print` puts a space between values, so `UnitName` and `UnitFullName` each return the first name and the surname as two values, in the slot that holds the realm elsewhere. Only `GetUnitName(unit, true)` gives the full name as one string. Forever has a single realm (split only by PvE, PvP and RP), which is likely why the surname takes the realm's place, so there's no `-Realm` suffix to handle. `GetNormalizedRealmName()` still returns a realm, `ClassicBetaPVP2` on the beta, but nothing needs it

## One blessing per Paladin per target

Blessing of Might on a party member, then Blessing of Wisdom on them, then `/run for _,b in ipairs({"Blessing of Might","Blessing of Wisdom","Blessing of Kings"}) do local a=C_UnitAuras.GetAuraDataBySpellName("target",b) print(b,a and tostring(a.sourceUnit) or "none") end` on them

Result:
Might `none`, Wisdom `player`: Wisdom replaced Might. A Paladin has one blessing on a target at a time, as in Classic

## Add-on message to the party (in a party)

Both players `/reload` and run `/run C_ChatInfo.RegisterAddonMessagePrefix("BuffBot") local f=CreateFrame("Frame")f:RegisterEvent("CHAT_MSG_ADDON")f:SetScript("OnEvent",function(_,_,p,m,c,s)if p=="BuffBot"then print(m,c,s,issecretvalue(m),issecretvalue(s))end end)` and `/run print(UnitName("party1"))`, then one sends `/dump C_ChatInfo.SendAddonMessage("BuffBot","hi","PARTY")`, out of combat and then in combat

Result:
Both players get it, the sender included. The sender is the full two-part name, the same as `UnitName("party1")` printed (both values) on the other side, so match senders against `GetUnitName(unit, true)`. Nothing is secret, in or out of combat

## Add-on message throttle (in a party)

With the listener from the probe above up on both screens, one player sends 30 at once: `/run local t={} for i=1,30 do local r=tostring(C_ChatInfo.SendAddonMessage("BuffBot",""..i,"PARTY")) t[r]=(t[r] or 0)+1 end for k,v in pairs(t) do print(k,v) end`

Result:
`0 10` and `3 20`: the first 10 go out and the other player gets those 10. The rest return `3` (throttled) and are dropped, not queued. Keep sends to a few at a time, and check the result

## No aura errors in combat

`UNIT_AURA` payloads can be secret in combat. The handler should now ignore other units' payloads, and the button should keep updating in combat.

Fight a mob that puts a debuff on you, with `/console scriptErrors 1`, and let a buff run out or cast one mid-fight

Result:
No errors on the live servers (2026-11-05)

## Spell and item IDs for raid roles and Greater Blessings

The IDs are Classic's. Each should print the English name. If Symbol of Kings is wrong, Greater Blessings never come up without Reagent Economy; if an aura's is wrong, Druids fall through to Inspect.

`/run for _,i in ipairs({1328548,24858,24907,24932}) do local s=C_Spell.GetSpellInfo(i) print(i,s and s.name) end`, then `/run print(C_Item.GetItemNameByID(21177))`

Result:
All correct on the live servers (2026-11-05): Oath of Light, Moonkin Form, Moonkin Aura, Leader of the Pack, Symbol of Kings

## Party names on the live servers

In a party with a buff missing on a member, read the list under the button and run `/bb status`

Result:
Both show the full two-part name (2026-11-05, 2.6.0): the list shows "Arcane Intellect > Oblivion Au", and `/bb status` shows "Next: Arcane Intellect on Oblivion Au"

## Righteous Fury on the button (Paladin)

With "Recommend Righteous Fury" ticked, the button should offer Righteous Fury after the blessing.

Tick the setting in `/bb`, then press the BuffBot button until the blessing is up

Result:
Works on the live servers (2026-11-05)

## Scroll buff auras (TODO 41)

Whether a scroll's aura can be identified, and whether it reports its strength.

Use a Scroll of Spirit, then `/dump C_UnitAuras.GetAuraDataBySpellName("player","Spirit")`

Result:
On the live servers (2026-11-05): `spellId` 8112, `name` Spirit, `duration` 30 minutes, `points` empty. The aura can be identified, but its strength has to come from a table

## Aura lookups during an encounter (Blackfathom Deeps)

Why the button listed every buff from a boss pull until the player's own combat, and stayed that way in Blackfathom Deeps.

`/dump C_Secrets.ShouldAurasBeSecret(), C_InstanceEncounter.IsEncounterInProgress(), InCombatLockdown()`, then `/run for i=0,5 do print(i, C_RestrictedActions.GetAddOnRestrictionState(i)) end`, then `/run local f=C_UnitAuras.GetAuraDataBySpellName print(f("player","<buff>")~=nil, f("party1","<buff>")~=nil)`. Later, in one line: `/run local f=C_UnitAuras.GetAuraDataBySpellName print(C_Secrets.ShouldAurasBeSecret(),C_InstanceEncounter.IsEncounterInProgress(),C_RestrictedActions.GetAddOnRestrictionState(4),f("player","<buff>")~=nil)`

Result:
On the live servers (2026-11-06), in Blackfathom Deeps after a wipe, out of combat with the mobs reset, with fresh buffs on the player and party1: `true`, `true`, `false`. Restrictions 1 (Encounter), 4 (Map) and 5 (Chat) were active (state 2); 0 (Combat), 2 (ChallengeMode) and 3 (PvPMatch) weren't. Both lookups returned nothing. The one-line version, also out of combat inside, printed `true true 2 false`. Outside any dungeon, on another character: `false false 0 true`.

So aura lookups can return nothing out of combat, for the player too. Not known: why the encounter flag stays on there, what clears it, and whether the Map restriction outlasts it. If it does, `BuffBot.AurasUnreadable` has a gap, since it only checks the encounter flag

## Group finder roles in a party (TODO 31)

Whether a party's roles can pick blessings. `/dump UnitGroupRolesAssigned ~= nil`, then `/dump UnitGroupRolesAssigned("player"), UnitGroupRolesAssigned("party1")`, `issecretvalue(UnitGroupRolesAssigned("party1"))` in and out of combat, and a frame printing on `PLAYER_ROLES_ASSIGNED` while a member changes role.

Result:
On the live servers (2026-11-17), in a party: the API exists (`true`). The dump printed `"TANK"`, `"DAMAGER"`. Roles are plain strings, not secret, in and out of combat. `PLAYER_ROLES_ASSIGNED` fires when a role changes.

New party members are `DAMAGER` by default. A role is set from the party menu or by a role check someone starts by hand, which also fires `PLAYER_ROLES_ASSIGNED`. The group finder only helps players find each other; they still form an ordinary party, unlike Retail's dungeon groups, so many parties never set roles. So `TANK` and `HEALER` can be trusted, but `DAMAGER` can't: it may just mean nobody set a role. `GroupRole` (`Roles.lua`) already falls through on it. Since `UnitGroupRolesAssigned` exists, `GroupRole` never falls back to `GetRaidRosterInfo`'s `combatRole`. In a raid, whether it returns roles is still the open roster probe in TESTING.md.

The wiki also lists `ROLE_CHANGED_INFORM` (who changed a role, from what, to what; it drives the chat message). BuffBot only needs `PLAYER_ROLES_ASSIGNED`, as a cue to re-check.

## Improved Righteous Fury (Paladin)

Whether BuffBot can tell that a Paladin has the Protection talent, for Righteous Fury's talent button. Wowhead gives 20468, 20469 and 20470 for its three ranks.

`/dump IsPlayerSpell(20468), IsPlayerSpell(20469), IsPlayerSpell(20470), C_Spell.GetSpellTexture(20468)`, with and without the talent

Result:
On the live servers (2026-11-30), with 3/3 Improved Righteous Fury: `true`, `false`, `false`, `135962`. Without it: `false`, `false`, `false`, `135962`. Every rank is spell 20468 on Forever, so BuffBot checks only that. The button shows the group finder's tank icon, not the talent's

## Points per talent tree

Whether Forever gives the points spent in each talent tree, for your own talents and for an inspected member's (config -1). LibSpecialization reads them with `C_Traits.GetGroupDisplayInfoByTreeID` and `C_Traits.GetGroupCurrencyInfo`; each "group" of the class's one tree is what Classic calls a talent tree (Holy, Protection, ...).

`/run BBG=function(c)local T=C_Traits local g={}for _,x in ipairs(T.GetGroupDisplayInfoByTreeID(T.GetConfigInfo(c).treeIDs[1]))do g[#g+1]=x.groupID end BBC=T.GetGroupCurrencyInfo(c,g)end`, then `/run BBG(C_ClassTalents.GetActiveConfigID())` (yours) or, after `/run NotifyInspect("target")`, `/run BBG(-1)`, and `/run for _,i in ipairs(BBC)do print(i.traitNodeGroupID,i.currencyInfos[1].spent)end`

Result:
On the live servers (2026-12-06), from a Paladin: your own talents print as `11559 4`. Inspecting a 0/31/11 Paladin prints `11541 31`, `11559 11`: the right points, with the empty Holy tree left out, and not in tab order. Without `NotifyInspect` first, config -1 still held an earlier inspect (`11541 8`, `11486 12`, `11559 31`), so it is only read when the answer for the member asked about comes. `Roles.lua` uses the tree with the most points when no signature talent is taken (`TREES`, LibSpecialization's group IDs).

# Testing BuffBot

## Automated

Requires Lua 5.1, [busted](https://lunarmodules.github.io/busted/) and [luacheck](https://github.com/lunarmodules/luacheck).

```sh
sudo apt install lua5.1 liblua5.1-dev luarocks
luarocks --local --lua-version=5.1 install busted
luarocks --local --lua-version=5.1 install luacheck
export PATH="$HOME/.luarocks/bin:$PATH"

luacheck .   # flags WoW API globals that don't exist on the target client
busted       # scenario specs
```

The specs load the addon files in TOC order into a sandbox backed by a fake
game state (`tests/mocks/state.lua`), with the Forever API mocked in
`tests/mocks/api_forever.lua`. Specs only describe behaviour, never API
calls, so they are unchanged from the Classic build and prove the port
behaves the same.

## Forever client probe

From WSL, `./deploy.sh` copies the addon into `BuffBot_Dev` in the
`_forever_` AddOns folder, next to CurseForge's `BuffBot`; it shows as
"BuffBot (dev)" in the AddOns list. Enable only one of the two. Run it after
each change and `/reload`; restart the client for new files or TOC changes.

Run each probe on the live servers with `/console scriptErrors 1`, and fill
in the results. Once a probe has a result,
move it to [PROBE_RESULTS.md](PROBE_RESULTS.md).

### Size sliders

With a buff missing, so the button shows, open `/bb` and drag **Icon Size** and **Text Size**, and use the arrows at their ends. The button and the text should change as you drag, the lines should stay under the button without overlapping, and the number to the right should follow. Both should survive `/reload`. Set Icon Size in combat: no error, and the new size shows after.

Result:

### Borderless Icon

With a buff missing, open `/bb` and tick **Borderless Icon**. The icon's border should disappear straight away, with no part of the border left on any side, and stay gone when the button moves on to another buff and after `/reload`. Unticking brings it back.

Result:

### Rogue poisons on the button

With Instant Poison in the bags and nothing on the weapons, one press should apply it to the main hand (a 3-second cast), and the next press to the off hand. Removing a poison, or running low on charges, should bring it back. With none in the bags, the button should skip poisons, and buying some should bring them back.

Press the BuffBot button, then right-click the poison icons by your buffs to remove them

Result:
On 2.8.3 (2026-12-21): with nothing on, the button shows Instant Poison. One press poisons the main hand, the next the off hand, and then the button hides. Removing the off-hand poison brings it back, and one press puts it back on. Not checked yet: low charges bringing it back (and whether that asks to replace the enchant), and skipping poisons with none in the bags.

### Shaman imbue with an oil or stone (2.6.9)

Oils and stones stack with imbues on Forever, so they no longer count as the imbue. With a weightstone or oil on and no imbue, the button should offer Rockbiter Weapon; once it lands, the button moves on, and the stone stays on. With both on, removing the imbue brings it back.

`/dump C_Item.GetWeaponEnchantInfo(0)` with a stone and Rockbiter on: expected one entry with `enchantType=2` and one with `enchantType=3`

Result:

### Poison and weightstone together (Rogue)

A weightstone is Temporary (2) and a poison Imbue (3), so a stone on the main hand should no longer hide the poison: with a stone on and no poison, the button offers the main-hand poison, and once it lands the button moves on and the stone stays on. (They share a weapon without a replace prompt: see `PROBE_RESULTS.md`.)

`/dump C_Item.GetWeaponEnchantInfo(0)` with both on: expected one entry with `enchantType=2` and one with `enchantType=3`

Result:

### Talent API (any class with talents)

Forever has no `GetTalentTabInfo`: `/bb status` in a party errored on it (2.6.10). Since then, roles from your own talents or from Inspect are skipped, and the class default stands. Which of these exist, and what do they return?

`/dump GetTalentTabInfo, GetNumTalentTabs, GetSpecialization, GetInspectSpecialization, C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo, C_ClassTalents`

Result (2026-11-25):
`GetTalentTabInfo`, `GetNumTalentTabs` and `GetSpecialization` are nil. `GetInspectSpecialization` and `C_SpecializationInfo.GetSpecializationInfo` are functions. `C_ClassTalents` is retail's, with loadouts, starter builds and hero talent specs (`GetActiveConfigID`, `GetActiveHeroTalentSpec`, `GetTraitTreeForSpec`, ...)

### Talents through C_Traits (TODO 50, 40)

`C_Traits` works for the Legacy tree ([result](PROBE_RESULTS.md#legacy-tree-trait-config)), and `C_ClassTalents.GetActiveConfigID()` returns a config. On retail, Inspect fills a config of its own (`Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID`, -1), read the same way. Does Forever do both, and do talent names show which job a Feral Druid or Enhancement Shaman does?

Two helpers first, each one line (the chat box takes 255 characters):

`/run BBS=function(c,n) local T=C_Traits local i=T.GetNodeInfo(c,n) local e=i.activeEntry if e and i.currentRank>0 then local s=T.GetDefinitionInfo(T.GetEntryInfo(c,e.entryID).definitionID).spellID return s and C_Spell.GetSpellName(s) or "?" end end`

`/run BBL=function(c) for _,t in ipairs(C_Traits.GetConfigInfo(c).treeIDs) do for _,n in ipairs(C_Traits.GetTreeNodes(t)) do local s=BBS(c,n) if s then print(t,s) end end end end`

1. Your own talents: `/run BBL(C_ClassTalents.GetActiveConfigID())`. Does it list the talents you've taken, by tree?
   - Result (2026-11-25): yes, the talent names, all on one tree (1089), not in tree order. One tree for the class, as on retail, so the tree doesn't give the spec; the talent names have to.
2. Inspected talents: target a group member, `/run NotifyInspect("target")`, wait a second, then `/dump Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID, GetInspectSpecialization("target")` and `/run BBL(-1)`. Does it list their talents?
   - Result (2026-11-25, a Hunter in the party, several zones away): `-1` and spec `1485`; `BBL(-1)` listed their talents on tree 1091 (Strider Kick, Trueshot Aura, Lone Wolf, ...). Inspected talents can be read.
3. Spec: `/dump C_SpecializationInfo.GetSpecialization and C_SpecializationInfo.GetSpecialization(), C_ClassTalents.GetActiveHeroTalentSpec()`
   - Result (2026-11-25, a 9/32/10 Feral Druid): `1`, and nil for the hero spec. Spec 1 is Balance on retail, so the spec doesn't follow the points. 1485 isn't a retail spec ID, and `SPEC_ROLES` in `Roles.lua` only knows retail's, so it never matches. Probably one spec per class; see step 4.
4. Spec names: `/dump GetSpecializationInfoByID(1485)`, then `/dump C_SpecializationInfo.GetSpecializationInfo(1)`
   - Result (2026-11-25): one spec per class, named after it: 1485 is "Hunter" and the Druid's spec 1 is 1484 "Druid", both with role `DAMAGER`. Specs say nothing about the job; only the talents do.

Result: inspected talents can be read through `C_Traits` with config -1, from one tree per class, so a role has to come from which talents are taken (Stormstrike, Leader of the Pack, ...), not from the spec. Points per tree were later found through `C_Traits` groups, for your own talents and Inspect alike ([result](PROBE_RESULTS.md#points-per-talent-tree)), and back a role when no signature talent is taken (2.8.1).

### Signature talents (2.8, Druid, Shaman, Paladin, Warrior)

A hybrid's own role comes from talents only one role takes (`SIGNATURES` in `Roles.lua`), checked with `IsPlayerSpell`. The IDs are Classic's, apart from Eclipse, Primal Bite and Shifting Power (warcraft.wiki.gg, Forever 1.60.1). On a character with the talent, and on one without, run the line for the class; each should be `true` only for talents taken:

- Druid: `/dump IsPlayerSpell(408248), IsPlayerSpell(16966), IsPlayerSpell(407995), IsPlayerSpell(1322605), IsPlayerSpell(18562)` (Eclipse, Shredding Attacks, Primal Bite, Shifting Power, Swiftmend). Shredding Attacks' 16966 is the ID LibSpecialization reads from the tree. A Druid can take both Primal Bite and Shifting Power (2026-12-02), and then reads as tank. Primal Bite has an ID per rank, unlike Improved Righteous Fury: rank 3 is 1238070 (`C_Spell.GetSpellInfo("Primal Bite")`, 2026-12-02), rank 1 407995; rank 2 still to find. Passive multi-rank talents keep one ID (Tidal Mastery, Mental Dexterity matched by Inspect, 2026-12-02). So your own role is read from your talent tree first, which gives one ID per talent whatever the rank, as Inspect does, and `IsPlayerSpell` only as a fallback. The "Your talents" line of `/bb debug talents` shows the tree's IDs. Result (2026-12-02): with Primal Bite at rank 3, the tree gives 407995 (rank 1's ID), and it shows TAKEN
- Shaman: `/dump IsPlayerSpell(16166), IsPlayerSpell(17364), IsPlayerSpell(16194), IsPlayerSpell(16188), IsPlayerSpell(16578), IsPlayerSpell(415140)` (Lightning Mastery, Stormstrike, Tidal Mastery, Nature's Swiftness, Elemental Alacrity, Mental Dexterity). Lightning Mastery reuses Classic Elemental Mastery's ID
- Paladin: `/dump IsPlayerSpell(1328548), IsPlayerSpell(20925), IsPlayerSpell(20150), IsPlayerSpell(20066), IsPlayerSpell(20375)` (Oath of Light, Holy Shield, Shield Specialization, Repentance, Seal of Command). Result (2026-12-04): on a Protection Paladin, Holy Shield 20925 and Shield Specialization 20150 show TAKEN, and Classic's Shield Specialization ID 20148 shows `no`, so 20148 was dropped from `SIGNATURES`
- Warrior: `/dump IsPlayerSpell(23922)` (Shield Slam). Result (2026-12-02): Shield Slam shows TAKEN

Quicker: `/bb debug talents` prints every signature talent of your class with `TAKEN` or `no`, and the role it gives. A `false` with the talent taken: find the ID with `/run BBL(C_ClassTalents.GetActiveConfigID())` (helpers under "Talents through C_Traits") and `/dump C_Spell.GetSpellInfo("<name>")`. Then in a group, `/bb debug` should show `BR:v1:<role>` going out on joining and after a dual spec swap, and `/bb debug messaging` the channel, the role sent and the roles heard.

Result (2026-12-04): Oath of Light, Repentance and Seal of Command (Paladin), Eclipse (Druid), Lightning Mastery and Elemental Alacrity (Elemental Shaman), Stormstrike and Mental Dexterity (Enhancement Shaman), Shield Slam (Protection Warrior), and Holy Shield and Shield Specialization 20150 (Protection Paladin) show TAKEN. A 21/0/30 Shockadin with Oath of Light and Repentance read as healer, so Repentance now comes before Oath of Light. Swiftmend (Druid) shows TAKEN too, so every signature talent is confirmed.

### Signature talents by Inspect (2.8)

Paladins read other members' talents from config -1 after Inspect (`InspectedTalents` in `Roles.lua`) and match the spell IDs against the same list. Does a talent's definition carry the IDs in `SIGNATURES`? Target a hybrid in the group, `/run NotifyInspect("target")`, wait a second, then:

`/run local T=C_Traits for _,t in ipairs(T.GetConfigInfo(-1).treeIDs) do for _,n in ipairs(T.GetTreeNodes(t)) do local i=T.GetNodeInfo(-1,n) local e=i.activeEntry if e and i.currentRank>0 then local s=T.GetDefinitionInfo(T.GetEntryInfo(-1,e.entryID).definitionID).spellID print(s, s and C_Spell.GetSpellName(s)) end end end`

Their signature talents should print with the IDs in the table (e.g. `1322605 Shifting Power`). Or just target them and run `/bb debug talents`: it inspects them and lists their class's signature talents with `TAKEN` or `no`, and the role they give. A multi-rank talent should print one ID whatever its rank. Then in a raid, `/bb debug` should show `role: <name> is <role> (Inspect)`.

Result (2026-12-02, 2026-12-06): Inspect matches Tidal Mastery, Nature's Swiftness, Stormstrike and Mental Dexterity (2026-12-02). `/bb debug talents` on a level 60 Retribution Paladin read 18 talents, Repentance and Seal of Command TAKEN, role melee. In a raid of four BuffBot Paladins, the queue waited for the hello to settle, asked once, read a Protection Paladin as tank and shared it (`BS:v1:<guid>=tank/i/0`); another 2.8 client inspected them too, which the random start (below) is meant to prevent. Note: with 2.7.3 and the dev build both enabled, every line shows twice and 2.7.3's own queue logs `is unknown (Inspect)`, since it still reads talent points.

### Still to check in game (2.8)

- **Role change:** in a raid, on a Paladin with only the dev build, set a hybrid without BuffBot (e.g. Fay Nus) to Tank, then to DPS. `/bb debug` should show `role: <name>'s group role changed; inspecting them again`, then `inspect: asking <name>`, and `/bb raid` their role with `(Inspect)`. Then the same with a real dual spec swap between a healing and a damage build. Result: (2026-12-06) works: the leader setting Snoomie Silver (Protection Paladin) to Healer, then Tank, logged `group role changed; inspecting them again` each time and placed them by the group role, `(group)`, with no inspect; set to Damage, the queue asked once and read `tank (Inspect)`, then shared it. `/bb raid` shows `(default)` for class defaults. A real dual spec swap not tried yet.
- **Random start beside other Paladins:** in a raid with two or more 2.8 Paladins, a hybrid joins. Usually only one Paladin's `/bb debug` shows `inspect: asking <name>`; the others get its `BS` and don't inspect. Result:
- **The talent window:** `/dump PlayerSpellsFrame.IsInspecting` (open your talents once first, so the window has loaded). A function means the queue only waits while someone else's talents are shown; nil means it waits whenever the window is open, your own talents and spellbook too. Then in a raid with a hybrid waiting, inspect someone, open "View Talents" and wait: `/bb debug` shows `inspect: stopped, someone's talents are open` and the window keeps showing the player you picked. On closing it, `inspect: asking <name>`. Result: (2026-12-06) the queue stops while someone's talents are open from "View Talents", and keeps going with your own talent window open, so `IsInspecting` works on Forever.
- **Two copies warning:** with BuffBot (2.7.3) and BuffBot (dev) both enabled, `/reload` prints "both BuffBot and BuffBot (dev) are enabled" once. Result: (2026-12-06) it printed; now in red.
- **Slots with four Paladins:** `/bb raid` shows one holder each for Kings, Wisdom and Might, and the fourth as reserve (on 2026-12-06 two Paladins sent `BB:v1:W`, but one of them had both copies enabled). Result:

### Another member's spec swap (TODO 32)

BuffBot users announce their own swap. For members without BuffBot, is there anything to see? With another character in the group swapping dual spec, out of combat:

`/run local f=CreateFrame("Frame") f:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED") f:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED") f:SetScript("OnEvent",function(_,e,u,_,s) if u~="player" then print(e,u,s) end end)`

Does `PLAYER_SPECIALIZATION_CHANGED` fire with their unit, and does `UNIT_SPELLCAST_SUCCEEDED` show the swap's spell ID for their unit? If either does, a swap can drop their seen role and inspect them again, instead of waiting out the 30 minutes.

Result (2026-12-06): `PLAYER_SPECIALIZATION_CHANGED party1` fires only when someone joins the party, even while they aren't visible, and the swap is no `UNIT_SPELLCAST_SUCCEEDED` (an ordinary cast by the same member printed). But `/etrace` on a Druid next to you swapping from a damage build to a healing one shows `ROLE_CHANGED_INFORM "Fay Nus", "Fay Nus", "DAMAGER", "HEALER"`, then `GROUP_ROSTER_UPDATE` and `PLAYER_ROLES_ASSIGNED`: Forever sets the group role from the build on a swap. Not from the spec: in the healing build `UnitGroupRolesAssigned("player")` is `HEALER` while `C_SpecializationInfo.GetSpecializationInfo(1)`'s role is still `DAMAGER` (one spec per class, 1484 "Druid"). Not stored per slot either: set to Tank by the leader, they swapped to the damage build (Damage) and back (Healer, not Tank). So a swap between healer or tank and damage is seen (`ROLE_CHANGED_INFORM`, handled since 2.8); a swap between two damage builds still sends nothing. Your own swap fires `ACTIVE_TALENT_GROUP_CHANGED 2` and then `PLAYER_SPECIALIZATION_CHANGED player`.

To check in a raid: with a hybrid inspected (`/bb raid` shows `(Inspect)`), have them swap between a healing and a damage build. `/bb debug` should show them inspected again within a few seconds, and `/bb raid` their new role. Result:

### Inspect at any range (TODO 50)

On retail, group members can be inspected from anywhere. Inspect only runs for Paladins in a raid today; working at any range would let it run in parties too.

Watch for `INSPECT_READY`: `/run local f=CreateFrame("Frame") f:RegisterEvent("INSPECT_READY") f:SetScript("OnEvent",function(_,_,g) print("INSPECT_READY",g,g==UnitGUID("party1")) end)`

With `party1` far away (another zone if you can): `/dump CanInspect("party1")`, then `/run NotifyInspect("party1")`. Does `INSPECT_READY` print `true`, and does `/run BBL(-1)` list their talents?

Result (2026-11-25): a party member several zones away was inspected from the party frame target: `BBL(-1)`, the spec and item links all came back. `CanInspect("party1")` is `true` at that range too, so the queue in `Roles.lua` can inspect anyone in the group, wherever they are.

Exception (seen by the developer, 2026-12-07): a member inside an instance can't be inspected from outside it. Not yet checked: whether `CanInspect` is false then, or `NotifyInspect` just gets no `INSPECT_READY`.

### Inspect in a party (TODO 50)

As a Paladin buffing the group in a party with a Feral Druid or Enhancement Shaman who doesn't run BuffBot and has no group role set: `/bb debug` should log "inspect: asking <name>" within a few seconds, then "role: <name> is melee (Inspect)", and the button should switch them to Might. `/bb role <name> tank` in the party should switch them to Kings.

Across instances: with the member inside a dungeon and you outside, the inspects get no answer ("no answer in 5 s", three times). Entering the dungeon should start asking again. Also worth a look, to skip them up front instead: `/dump CanInspect("party1")` and `/dump UnitPosition("party1")` while they're inside and you're outside.

Result:

### The inspect talent window (TODO 50)

On retail, someone's talents open in a window of their own, separate from `InspectFrame`. BuffBot's Inspect queue only waits while `InspectFrame` is shown, so it could change the target of that window while you're reading it.

Inspect someone and open their talents, then `/dump PlayerSpellsFrame and PlayerSpellsFrame:IsShown(), ClassTalentFrame and ClassTalentFrame:IsShown(), InspectFrame and InspectFrame:IsShown()`. If neither name is right, `/fstack` over the window gives it. Then, with the window still open, `/run NotifyInspect("party2")` on someone else: does the window change or go blank?

Result (2026-11-25): the Inspect window has no talents button; "View Talents" opens them. The dump printed `true, false`. With that window open, `NotifyInspect` on another player switches it to the new player, so the Inspect queue would take over the window. `MayInspect` has to wait while it's shown too.

### Item links after Inspect (TODO 40, 50)

A backup for talents that don't match the job: a two-hander or a second weapon means melee.

After inspecting a group member (near and far): `/dump GetInventoryItemLink("target",16), GetInventoryItemLink("target",17)`

Result (2026-11-25, a party member several zones away): item links come back.

### Party blessings by group role (2.6.10)

As a Paladin in a party, set a Warrior's role to tank from the party menu: the button should offer them Kings instead of Might, right away. Set a Paladin or Druid to healer: Wisdom instead of Kings. Members left as damage dealers keep their class's blessing. With Oath of Light, it should go on the member set as tank. `/bb status` shows it in one screenshot: the "Next:" line has each member's blessing. On any class, its "Roles:" line should list the members set as tank or healer, with "(group)".

Result:

### Fire Shield and Thorns (Druid, TODO 52)

With a Warlock's Imp casting Fire Shield on you, the button shouldn't offer Thorns, and `/bb status` lists it under Skipped as "Fire Shield is up". It comes back when Fire Shield drops. The check finds the aura by the name of spell 2947 (Imp's Fire Shield rank 1): `/dump C_Spell.GetSpellName(2947)` should print `Fire Shield`.

Also check, by casting Thorns with Fire Shield up: the exact error text, and whether every rank of Fire Shield blocks every rank of Thorns (a low-rank Fire Shield against your top Thorns). If a weaker Fire Shield lets Thorns through, the check needs ranks, like the scrolls.

Result (2026-12-07, developer): `C_Spell.GetSpellName(2947)` is `Fire Shield`. The error is "A more powerful spell is active" (from memory). Not checked: ranks. The strength is likely the damage reflected, so a Balance Druid with enough spell power may beat a weak Fire Shield, if Thorns scales with spell power on Forever (also asked in TODO 55). BuffBot skips Thorns anyway: a hidden cast that would have worked costs less than offering one that fails. To compare, `/dump C_UnitAuras.GetAuraDataBySpellName("player", "Fire Shield").points` with Fire Shield up would show whether the aura reports its damage (scrolls report nothing).

Result (2026-12-07, on a Warlock's target): it does. Rank 5 (`spellId` 11771) had `points = { 36 }`, the damage reflected. It scales with the Warlock's gear: the same Warlock with all gear off gave 30. So the strength can be compared, if Thorns' own aura reports its damage the same way: `/dump C_UnitAuras.GetAuraDataBySpellName("player", "Thorns").points` with Thorns up. Also to check: whether a tie blocks the cast.

Result: Thorns reports its damage too (`{ 18 }`). A tie is assumed not to block. BuffBot now remembers the strength of the player's own Thorns whenever it's up, and skips Thorns only under a stronger Fire Shield ("Fire Shield is stronger" in `/bb status`). Until its own Thorns has been seen, or when Fire Shield reports no amount, it skips as before. To check: a Druid with a stronger Thorns is offered it over a Fire Shield, and the cast lands.

Tooltip instead of the aura (2026-12-07, developer): could the description give the strength before the player's own Thorns has been seen? No. `C_Spell.GetSpellInfo("Thorns").spellID` is 9910 (the top rank, from the name), and its description said 19 while the aura said 18. With more spell power on, a recast aura said 22 and the description still 19: the description doesn't follow spell power, so it can't stand in for the aura.

Spell power (2026-12-07, developer): Thorns no longer snapshots, it follows the caster's spell power live (a change after beta players swapped gear before casting it), and falls back to base damage if the caster isn't found or is far away. `GetSpellBonusDamage(4)` (nature) went from 0 to 64 with four items of 15, 15, 16 and 18 spell power, and Thorns from 18 to 22: 18 + 0.06 × 64 = 21.84, so 6% holds (also in Blizzard's patch notes). Fire Shield blocking Thorns is confirmed by the developer from full dungeon runs. BuffBot now works out the base (points − 0.06 × spell power) whenever the player's Thorns is up, and while it's down estimates it from the current spell power, so food, flasks, gear and buffs count. It offers Thorns only when the estimate beats Fire Shield by a point. Not covered: effects that change the damage without spell power. To check: a Druid with more spell power than when Thorns was last up is offered it over a Fire Shield between the two, and the cast lands.

### Thorns on tanks (Druid, TODO 54)

With Buff your group on, in an open-world party, set a member as tank (party menu, or `/bb role <name> tank`): the button offers Thorns on you, then on them, and the cast lands. A member not set as tank isn't offered it. With another Druid's Thorns on the tank, it isn't offered until that drops. In a dungeon, it's offered only on the tank, and `/bb status` lists yours as Skipped "only on tanks in instances"; set as tank yourself, you get it too. In a raid, the main tanks get it. In a battleground, only you. With Buff your group off, only you everywhere.

Result:

### Thorns sharing (two Druids, TODO 55)

Two BuffBot Druids in a party with a tank, both with Buff your group on and Thorns up on themselves. `/bb debug messaging` on each should show "Thorns heard:" with the other's strength, and "Thorns on tanks:" naming the stronger one. Only the stronger Druid's button offers Thorns on the tank. Put on spell power on the weaker one until it's stronger (a point or more, out of combat): the tank moves to it. The stronger one dying or leaving hands the tank to the other.

After 2.8.5, also check:
- `/reload` with no Thorns up: "Thorns strength: sent N" is still there.
- On a character whose strength shows "not seen yet", cast Thorns on the tank only: it changes to "sent N". If it doesn't, compare `/dump C_UnitAuras.GetAuraDataBySpellName("target", "Thorns").spellId` with `/dump C_Spell.GetSpellInfo("Thorns").spellID`; they have to match.
- With `/bb debug` on, zone in and start a ready check: `BT?:v1` and `BT:v1:N` go out about 5 s after zoning, and `BT:v1:N` within 2 s of the ready check.

Result:

### Weapon buffs with a fishing pole (2.6.9)

With a fishing pole equipped, a Shaman shouldn't be offered an imbue and a Rogue shouldn't be offered poisons; `/bb status` lists them under Skipped as "fishing pole equipped". Swapping back to a weapon brings them back. The check reads the item's class and subclass:

`/dump select(6, C_Item.GetItemInfoInstant(GetInventoryItemID("player", 16)))` with the pole on, expected `2, 20`

Result:

### Oath of Light (Holy Paladin, 2.5.2)

A Holy Paladin with the Oath of Light talent (spell 1328548, from Wowhead) keeps their Oath on one group member, never themselves, and never in a battleground or alone. The button puts it on the main tank, or a member set to `tank` with `/bb role`. With no tank, in a dungeon or raid only, it offers "Oath of Light > Target" last, cast on whoever you have targeted. After that it stays on whoever you put it on: it's offered again on them in its last minute or once it's gone, never on someone else while they're in the group, even if they're dead.

1. In a raid, mark a Warrior as main tank: the button offers Oath of Light on them, before any raid blessings. Check that `/dump IsPlayerSpell(1328548)` prints `true` with the talent and `false` without it.
2. Cast it on a Priest yourself. The button doesn't offer to move it to the tank. Right-click it off the Priest: the button offers it on the Priest again.
3. With "Buff your group" off, the Oath is still offered.
4. In a dungeon party without a tank, the list ends with "Oath of Light > Target" (and outside an instance, the Oath isn't offered at all). Pressing the button with nothing targeted, an enemy, or a dead member targeted casts nothing (no error, no Oath on you). With a party member targeted, it lands on them, and the button then keeps it there.
5. Assumptions to confirm: it lasts 5 minutes, casting it on a new target moves it there (the old one loses it), and two Paladins' Oaths both stay on one target.
6. Passed on the live servers (2026-11-05). On any character, `/dump C_Spell.GetSpellInfo(1328548).name` prints `Oath of Light`. The ID is from Wowhead; if it's wrong, the talent is never found and the Oath is never offered, with no error.
7. In a party with your Oath on party1, `/dump C_UnitAuras.GetAuraDataBySpellName("party1", "Oath of Light", "HELPFUL|PLAYER") ~= nil` prints `true`, and `false` when only another Paladin's Oath is on them. The button finds its target by this.

Result:

### Righteous Fury with Improved Righteous Fury (Paladin, 2.7.2)

Righteous Fury starts on but waits for the Improved Righteous Fury talent. Its row on the Class Buff Order page has a second button, the group finder's tank icon: lit means only with the talent, greyed means always. The button hides while Righteous Fury is off.

1. Passed on the live servers (2026-11-30): [the talent's spell ID](PROBE_RESULTS.md#improved-righteous-fury-paladin) is 20468 at every rank, the ID BuffBot uses.
2. With the talent and the button lit: the button offers Righteous Fury after your aura and blessing. Unlearn the talent (or test on a Paladin without it): it doesn't, and `/bb status` says "Righteous Fury (no Improved Righteous Fury talent)".
3. Without the talent, click the button: it greys out, the list's reset button shows, and the button offers Righteous Fury. The tooltip changes as you click.
4. Turn Righteous Fury off and on: the button hides and comes back as you left it. Move Righteous Fury up: the button moves with it, and the label isn't cut short.
5. A Paladin who had Righteous Fury turned on before 2.7.2 still gets it with the button greyed (always).

Result:

### Water Shield (Restoration Shaman, 2.7.2)

Water Shield comes from a Restoration talent on Forever. It starts off on the Class Buff Order page, above Lightning Shield.

1. Passed on the live servers (2026-11-29): with the talent, `/dump C_Spell.GetSpellInfo("Water Shield")` gives spell 408510, the ID BuffBot uses.
2. Turn Water Shield on: the button offers Water Shield instead of Lightning Shield. With either shield up, it offers neither.
3. Without the talent, with Water Shield turned on: the button offers Lightning Shield as before.

### Arcane Censer (any class, 2.7.3)

Turn on "Use Arcane Censer" with the Censer (item 275730) in your bags.

Known (2026-12-01): 30 second cooldown, 2 hour buff, and an early use refreshes the buff.

1. Without Magical Awareness: the button shows the Censer's icon, the text says "Arcane Censer", and a press uses it and puts the buff on you.
2. With the buff up, the button stays hidden until under 5 minutes are left, then offers the Censer again. With the Censer out of your bags, it stays hidden.
3. Use the Censer, then click Magical Awareness off: the button stays hidden for the cooldown and shows the Censer again soon after. `/dump C_Container.GetItemCooldown(275730)` should show a 30 second duration.

Result:

### Group buffing on the button (in a party)

The button buffs you, then each member who is missing the buff and in range, and the text shows their name. Warriors and Rogues never get Arcane Intellect or Divine Spirit. A member out of range drops off the list and comes back within a couple of seconds of walking back. No errors in combat.

Result:
Works as a Paladin with a Rogue in the party: the button offers Blessing of Might on them. Still to check: a caster class (Arcane Intellect skipping a Warrior or Rogue), walking out of and back into range, and combat

### Paladin blessings on the party

Blessing of Might on Warriors and Rogues, Blessing of Kings on Hunters and Paladins (level 20+; Wisdom before that), Blessing of Wisdom on everyone else, and your own blessing from the "Paladin blessing on yourself" dropdown. An old "Recommend Blessing of Wisdom" setting should carry over as Wisdom. Blessings last 60 minutes on Forever, so they're only due again when a member drops one or has under 5 minutes left. A member with another Paladin's blessing isn't buffed again.

Result:
A Rogue in the party gets Blessing of Might. A tester's Paladin on 2.3 got Kings offered for a Hunter and Wisdom for a Shaman and a Warlock: "does exactly what's needed". Still to check: the dropdown and the old setting carrying over

### Raid blessings (2.5, at level 60)

Needs a raid, and for sharing, two to four Paladins on BuffBot 2.5 (`/bb debug` on prints the messages). See [docs/plan/SPEC.md](docs/plan/SPEC.md) for the rules.

- Alone in a raid: Greater Blessings per class (with Symbol of Kings or Reagent Economy), singles for a class of one, nothing for members with every blessing on their list from other Paladins. The text under the button reads "Greater Blessing of Wisdom > Priests".
- Two Paladins: one gives Kings, the other Might or Wisdom by role; `/bb raid` agrees on both clients. A third joining splits Might and Wisdom; one leaving merges them back. A `/reload` keeps your slot.
- Roles: `/bb role <name> melee` on a Druid switches them to Might; a main-tank mark makes a tank; Moonkin Form and Leader of the Pack are picked up; Inspect fills in the rest without opening the Inspect window or fighting it.
- Battlegrounds: only you are buffed.

Result: (2026-12-06, three Paladins in a raid) two Paladins split Kings and Might + Wisdom; a third joining split them into Kings, Might and Wisdom; one leaving merged them back to Kings and Might + Wisdom. Members with every blessing on their list from other Paladins get nothing more. The role signals all work. Before Inspect (2.8), a Paladin with no other signal fell back to the class default, healer, which was wrong for them; since Inspect, no wrong roles seen. Still to check: alone in a raid (Greater Blessings per class, singles, the button text), a `/reload` keeping your slot, and battlegrounds.

### Raid blessing handovers (2.5, at level 60)

Needs a raid with three BuffBot 2.5 Paladins (call them Ann, Bob and Cid, sorted by name) and a Warrior, plus a fourth for the reserve check. Turn `/bb debug` on everywhere: it prints each message sent. `/bb raid` shows who holds which slot. Expect Ann Kings, Bob Wisdom, Cid Might.

1. **Goodbye.** Bob turns "Buff your group" off in `/bb`. Bob's chat shows `BB!:v1:-`. Within a second, Ann's and Cid's `/bb raid` drops Bob, and Cid takes Might and Wisdom. Bob turns it back on: Bob sends `BB?:v1:-` and gets a slot back, and the others agree on the slots.
2. **Reserve.** A fourth Paladin joins and waits as a reserve: their button shows no raid blessings, only self-buffs and auras. When a Paladin with a slot leaves, the reserve takes it.
3. **Kings from a Paladin who left.** With the Warrior wearing Ann's Kings, Ann leaves the raid. Cid takes Kings and Bob takes Might and Wisdom. First, on Cid, `/dump C_UnitAuras.GetAuraDataBySpellName("raidN", "Greater Blessing of Kings").sourceUnit` for the Warrior's unit prints `nil` or something other than a raid unit. Cid's button doesn't offer another blessing for the Warrior while Ann's Kings is up, and offers Kings once it runs out (right-click it off the Warrior to skip the wait).
4. **Might from before a slot change.** Back to three. Cid's Might is on the Warrior. Cid leaves: Bob now holds Might and Wisdom, and isn't offered anything for the Warrior while Cid's Might is up. Then Cid rejoins and gets Might back. If Bob's blessing went on the Warrior meanwhile, Cid waits for it to run out too.
5. **Joining straight away.** Invite a Paladin who already has BuffBot: within about 2 seconds of them joining, everyone's `/bb raid` lists them with a slot, without a `/reload`.
6. **Two Paladins on one slot.** Hard to force. If `/bb raid` ever shows two Paladins with the same slot, the first by name sends its state again (`BB:v1:<slot>` in its chat) and the other moves within a second.

No Lua errors throughout (`/console scriptErrors 1`).

Result: (2026-12-06, three Paladins, not the exact steps above) 5 passes: a third Paladin joining got a slot within seconds, without a `/reload`. 3 and 4 pass loosely: after a Paladin left and the slots merged back, nobody was offered a recast on members still wearing the leaver's blessing; Cid rejoining onto a blessing Bob put on meanwhile wasn't tried. 1 is half done: leaving the raid merged the slots, but turning off "Buff your group" (the `BB!` goodbye) wasn't tried. Still to check: 2 (needs a fourth Paladin) and 6.

### Group versions and reagents (at the level of the group buffs)

Needs a character of level 48 to 60; the beta was capped at 30. With two or more party members missing a buff and the reagent in the bags (or Reagent Economy), the button casts the group version on the first of them, and it covers the party. Without either it casts single-target. The reagent check takes any reagent for the buff, so a rank 2 caster holding only the rank 1 reagent (Wild Berries, Holy Candle) may get "Missing reagent".

Result:

### Tracking in battlegrounds and combat

Die in a battleground: nothing is cast there. Tracking comes back on after leaving. Get resurrected in combat: tracking waits until combat ends.

Result:

### Auras in battlegrounds (Hunter, from a player report 2026-11-15)

A Hunter in a BG got Trueshot Aura and Aspect of the Hawk offered while both were up. Suspect: the PvPMatch add-on restriction (3) hides auras there, and `BuffBot.AurasUnreadable` only checks combat and the encounter flag (see "Aura lookups during an encounter" in PROBE_RESULTS.md). Out of combat, with both buffs up, in a BG before the gates open, after they open, and once in the open world for a baseline:

`/run local f=C_UnitAuras.GetAuraDataBySpellName print(C_Secrets.ShouldAurasBeSecret(), C_RestrictedActions.GetAddOnRestrictionState(3), C_RestrictedActions.GetAddOnRestrictionState(4), f("player","Trueshot Aura")~=nil, f("player","Aspect of the Hawk")~=nil)`

Plus `/bb status`. Expected open world: `false 0 0 true true`. `true 2 ... false false` in the BG confirms it (fix: TODO 47). Lookups `true` in the BG means auras are readable and the self-buff check is wrong instead.

Result: (2026-12-07) the button stays quiet in battlegrounds with the `ShouldAurasBeSecret` check (TODO 47). The probe line itself wasn't run.

### Does `ShouldAurasBeSecret` cover every case?

`BuffBot.AurasUnreadable` checks combat, the encounter flag and `C_Secrets.ShouldAurasBeSecret()`. If the flag is `true` exactly when aura lookups come back empty, the other two checks can go and the function becomes that one call. So far it matched once each way: `true` with lookups empty in Blackfathom Deeps after a wipe, `false` with lookups working in the open world ([result](PROBE_RESULTS.md#aura-lookups-during-an-encounter-blackfathom-deeps)). With a buff of your own up (and in a party, on party1 too), run:

`/run local f=C_UnitAuras.GetAuraDataBySpellName print(C_Secrets.ShouldAurasBeSecret(), InCombatLockdown(), C_InstanceEncounter.IsEncounterInProgress(), f("player","<buff>")~=nil, f("party1","<buff>")~=nil)`

In combat it can't be typed, so bind it to a macro and press it mid-fight. `/bb status` shows the three checks too (`Auras: hidden (combat, encounter, game)`), so a player's status screenshot answers half of it. The lookups still need the line above. Run it:

1. In the open world, out of combat (baseline, expected `false false false true true`).
2. In the open world, in combat with a mob. The case that matters most: party1's lookup is known to come back empty here ([result](PROBE_RESULTS.md#party-aura-secret-check-in-a-party)). If the flag is `false` while a lookup is empty, the combat check stays.
3. In a dungeon, out of combat, before any boss.
4. In a dungeon during a boss pull, before your own combat starts, then in combat.
5. Just after a boss kill, and after a wipe once the mobs reset, until the encounter flag clears. Does the flag clear at the same time?
6. In a battleground (the TODO 47 probe above covers this).

The flag can replace the other checks only if it's `true` every time a lookup with the buff up comes back empty, and `false` every time lookups work. A `true` while lookups work means it fires too often, and `AurasUnreadable` would hide buffs that are really missing.

Result:

## Test at launch

Checks still waiting for a character of the right level or a tester. The steps are in each check above. Tick one off once it has passed on the live servers, and write its result above.

- [ ] [Rogue poisons on the button](#rogue-poisons-on-the-button): a dual-wielding Rogue, with poisons in the bags
- [ ] [Group versions and reagents](#group-versions-and-reagents-at-the-level-of-the-group-buffs): Gift of the Wild, Arcane Brilliance, Prayer of Fortitude and Prayer of Spirit need level 48 to 60, which the beta's cap of 30 kept out of reach. Includes Reagent Economy being detected by its spell ID
- [ ] [Tracking in battlegrounds and combat](#tracking-in-battlegrounds-and-combat): dying in a battleground and getting resurrected in combat
- [ ] Two Paladins, for blessing sharing: both cast Blessing of Might on the same target (does the second replace the first, or fail?), and `C_UnitAuras.GetAuraDataBySpellName("party1", "Blessing of Might", "HELPFUL|PLAYER")` returns `nil` when only the other Paladin's Might is on party1. Different Paladins' blessings stacking on one target is assumed, as in Classic
- [ ] Someone else's fading buff isn't offered: with another Mage's Arcane Intellect on you or a party member, the button stays quiet until it drops off, then offers it
- [ ] Two Paladins sharing blessings in a party: the second Paladin is offered Kings for a Warrior who has the first one's Might, and both blessings stay up

For 2.5 (raid coordination, `docs/plan/SPEC.md`). Run in a raid unless noted; Greater Blessings need level 60.

- [ ] Add-on messages on `RAID`: `C_ChatInfo.SendAddonMessage("BuffBot", "x", "RAID")` reaches every member, the sender included, and `CHAT_MSG_ADDON` gives the sender as "First Last" with channel `RAID`. The burst limit is 10 per prefix, refilling at 1 per second, as on PARTY
- [ ] Sends in combat: does `select(-1, C_ChatInfo.SendAddonMessage(...))` return `11` (`AddOnMessageLockdown`) in combat inside a raid instance, and in the open world?
- [ ] Sends during an encounter: the Chat restriction was active with the Encounter one in Blackfathom Deeps ([result](PROBE_RESULTS.md#aura-lookups-during-an-encounter-blackfathom-deeps)). Out of combat with an encounter in progress, does `select(-1, C_ChatInfo.SendAddonMessage(...))` fail, and is `/dump C_ChatInfo.InChatMessagingLockdown()` true? Since 2.8.1 BuffBot holds messages while it's true and sends them on `ADDON_RESTRICTION_STATE_CHANGED`: with `/bb debug` on, a hello or role during the lockdown prints `held on RAID until the messaging lockdown lifts`, and goes out after the encounter
- [ ] Offline members: `UNIT_CONNECTION` fires with the raid unit when a member goes offline and comes back
- [ ] Main tank: `GetPartyAssignment("MAINTANK", unit)` is true after marking a member from the raid frame
- [ ] Raid roster: `GetRaidRosterInfo(i)` gives the right subgroup, class and `online`; does `combatRole` (12th return) or `UnitGroupRolesAssigned(unit)` ever return `TANK` or `HEALER`?
- [ ] Feral cat or bear: a Druid with Shredding Attacks reads as melee (signature 2, any rank); a Feral Druid with none of the signature talents reads as tank by points. `/bb debug talents` on a cat (or targeting one) should show `Shredding Attacks 16966 TAKEN`; `no` with the talent taken means the tree gives it another ID. Result (2026-12-06): inspecting a Druid, the tree gave Shredding Attacks as 16966 with the right rank, so the ID holds
- [x] Specs: one spec per class, so no; `GetTalentTabInfo` is nil. Points per tree come from `C_Traits` groups instead ([result](PROBE_RESULTS.md#points-per-talent-tree))
- [ ] Talent-only auras: Moonkin Form (and its aura on the party) only comes from the Balance talent, and Leader of the Pack only from the Feral talent, with `sourceUnit` being that Druid
- [ ] Greater Blessings: they cover every raid member of the target's class (not just the subgroup), reach 40 yd, last 60 minutes, and replace the same Paladin's single blessing on that class
- [ ] Two Paladins' blessings stacking in a raid: different blessings from two Paladins both stay on one member
- [ ] Blessings from a Paladin who left: after a Paladin leaves the raid, `/dump C_UnitAuras.GetAuraDataBySpellName("raid1", "Blessing of Kings").sourceUnit` on a member with their Kings prints `nil` or a unit outside the raid (such as a nameplate), never a raid unit. The new Kings holder relies on it to wait for the old Kings to run out
- [ ] Goodbye: with three BuffBot Paladins, one turns "Buff your group" off; the others' `/bb raid` drops them and the slots close up. Turning it back on brings them back with a slot
- [ ] [Raid blessings](#raid-blessings-25-at-level-60): the in-game run of 2.5 with two to four Paladins
- [ ] [Raid blessing handovers](#raid-blessing-handovers-25-at-level-60): goodbye, reserves, waiting out an old holder's blessing, a joiner the roster doesn't show yet, and two Paladins on one slot
- [x] [Spell and item IDs for raid roles and Greater Blessings](PROBE_RESULTS.md#spell-and-item-ids-for-raid-roles-and-greater-blessings): Moonkin Form, Moonkin Aura, Leader of the Pack, Symbol of Kings
- [ ] [Righteous Fury with Improved Righteous Fury](#righteous-fury-with-improved-righteous-fury-paladin-272): the spell ID (step 1) passed; the rest needs a Paladin with and without the talent
- [ ] [Water Shield](#water-shield-restoration-shaman-272): the spell ID (step 1) passed; the rest needs a Shaman with the talent
- [ ] [Oath of Light](#oath-of-light-holy-paladin-252): the spell ID (step 6) passed; the rest needs a Holy Paladin who has the talent
- [x] Sanctuary is gone from Forever (TODO 21): not found on the live servers (2026-11-05), and BuffBot's code doesn't use it
- [ ] Boss pulls (next release): in a dungeon, fully buffed, stay out of combat while the tank pulls a boss. The button stays hidden until the fight ends, then offers only what's really missing. During that gap, `/dump C_InstanceEncounter.IsEncounterInProgress(), C_UnitAuras.GetAuraDataBySpellName("player", "<a buff you have>")` should print `true` and nothing else, and `/bb status` should say "the game is hiding buffs during this encounter". Also check that the list doesn't flash just after a kill or a wipe, and [what clears the encounter flag](PROBE_RESULTS.md#aura-lookups-during-an-encounter-blackfathom-deeps)
- [ ] Scroll buffs (2.6.3): on a Mage below Arcane Intellect rank 3, use an Intellect scroll stronger than your rank. The button stays quiet, `/bb status` shows "Skipped: Arcane Intellect on you (stronger scroll)", and Arcane Intellect comes back when the scroll drops. A weaker scroll should still offer the buff, and the cast should replace it
- [x] Eat reminder (2.6.2): confirmed working by testers on the live servers (reported 2026-11-06). `/dump C_Spell.GetSpellInfo(19705).name, C_Spell.GetSpellInfo(433).name` prints `Well Fed` and `Food`. With "Remind me to eat while leveling" on, below the level cap and with nothing else missing, the button shows a food icon and "Eat food (Well Fed)", and a press does nothing and gives no error. It hides while eating and once Well Fed lands, and comes back when it drops. Check that the XP food's buff is called Well Fed, or the reminder never clears
- [x] Skip Lightning Shield (2.6.1): confirmed working by testers on the live servers (reported 2026-11-06)
- [x] Settings page text (2.6.1): `/bb` shows "/bb or /buffbot opens this page. Alt+drag to move button. /bb help for more commands." in a small font at the very top, not overlapping the keybind row, and with no Lua error. `/bb help` lists the commands
- [x] `/bb status` (2.6): prints the version, class and level, list, and next cast or why it's quiet, with no Lua error; with `/bb debug` on, casting a buff logs one "next:" line. In a party of 5 it names members ("Arcane Intellect on Oblivion Au")
- [x] Keybind on the settings page ([result](PROBE_RESULTS.md#keybind-on-the-settings-page-26)): `/dump C_KeyBindings.GetBindingIndex("CLICK BUFFBOT_MacroButton:LeftButton")` prints a number, and `/bb` shows a BuffBot Cast keybind row at the top. Set a key there: it casts, shows under Key Bindings > AddOns, and survives `/reload`. If the row is missing or broken, fall back to a button that calls `SetBindingClick` and `SaveBindings` (TODO 35)
- [ ] Battlegrounds, for a later PvP release: which channel (`RAID` or `INSTANCE_CHAT`) reaches a battleground raid

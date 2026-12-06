# BuffBot TODO

Open work for the Forever branch. Tick items off as they land, and note the
commit.

## Bugs

- 47. Buffbot not properly hiding in battlegrounds/ not hiding when auras are unreadable (player report, 2026-11-15). Not the PvP guard:
  `BuffBot.InPvP()` already limits BGs to self-buffs. Likely aura lookups
  return nothing there (PvPMatch restriction), and `BuffBot.AurasUnreadable`
  (`BuffBot.lua:31`) only checks combat and the encounter flag, so every
  buff reads as missing. Probe: "Auras in battlegrounds" in TESTING.md (the
  player has stopped doing BGs for now). If confirmed, also return true from
  `AurasUnreadable` when `C_Secrets.ShouldAurasBeSecret()` is true, which
  keeps the button quiet in BGs and closes the Map-restriction gap from the
  Blackfathom Deeps probe. Add a spec with auras secret in a BG.
  - Done ahead of the probe: `AurasUnreadable` also checks
    `ShouldAurasBeSecret()`, with specs in `combat_spec.lua` and a
    `/bb status` reason. Whether the flag alone covers combat and
    encounters too: "Does `ShouldAurasBeSecret` cover every case?" in
    TESTING.md.

## Parked bugs

- 46. Taint blamed on BuffBot (BugSack reports from one player,
  2026-11-13). Blizzard action bar, party frame and Edit Mode code hits
  secret values or `ClearTarget()` while tainted, starting after a 4th
  action bar is turned on. No BuffBot frame is in any stack.
  - Leaning: not ours. The player runs EllesmereUI, which turns on the
    extra bars with `C_CVar.SetCVar` from add-on code, so Blizzard's CVar
    callbacks run tainted. WoW can name the wrong add-on in the blame.
  - If it is ours, the lead suspect was the keybinding row on the settings
    page (`CreateKeybindingEntryInitializer`), which sat in the same
    Settings panel as the bar toggles. The page is a canvas page now, with
    no keybind row and no vertical-layout rows, after Settings search was
    shown to run tainted by those rows (`IsUserOAuthed()` blocked from a
    Social row). Recheck if the reports come back.
  - Repro: only BuffBot, BugGrabber and BugSack; `/console taintLog 1`;
    `/reload`; turn on Action Bar 4; check BugSack and `Logs/taint.log`.

## Feature ideas

- 43. Untangle weapon buffs from consumables. Oils and stones stack with
  Shaman imbues and Rogue poisons on Forever, but `HasWeaponEnchant`
  (`BuffBot.lua`) counted any Temporary enchant as the buff.
  - [x] Shaman: an imbue only counts an imbue (`enchantType` 3), and its
    running low doesn't depend on the oil (2.6.9, `62eca96`).
  - [ ] Rogue: a poison is Temporary (2) like a weightstone, so the type
    can't tell them apart, and a weightstone still hides the poison. Waits
    on the "Poison and weightstone together" probe in `TESTING.md` for how
    the two show up: likely a table of poison `enchantID`s. Guessing the
    IDs risks offering a poison over one that's already on.
### Functionality

- 48. Track camp buffs, and avoid overriding them, behind a setting.
### User Interface
- 18. Settings page cleanup. Show only the current class's settings. General UX. (Paladin prio is done: the Paladin Blessings page.)
- 25. Size sliders for the icon and the text. The icon scales the 48px
  button (`SetSize`, out of combat only), and the text changes the font
  size of the suggestion list. Both use the game's own slider, with no
  library.
- 34. A window for checking the raid's roles and fixing wrong ones.
  `/bb raid` prints roles and their sources to chat, but a long raid is
  hard to read there and a fix means typing `/bb role <name> <role>` per
  member. A window could list members by group or role, with each one's
  role, source (manual, mark, aura, Inspect, class default) and blessing,
  and a dropdown or click to set the role (saved to the manual list) or
  clear it. Maybe also re-inspect a member or drop their cached result,
  since a swap between two damage builds can't be seen (TODO 32).

### Role detection

- 31. Roles in parties. Part 2 (29) gives raid members a role (tank,
  melee, ranged, caster, healer) that picks their blessings; parties keep
  the class lists for now. Inspect doesn't help while leveling: talents
  rarely match the role a character fills in a dungeon. Signals that would:
  the manual list, the group finder role (`TANK`, `HEALER`), and tanking
  auras (Righteous Fury, Defensive Stance).
  - Group finder role, probed in a party (2026-11-17, PROBE_RESULTS.md):
    `UnitGroupRolesAssigned` works there, isn't secret, and
    `PLAYER_ROLES_ASSIGNED` fires on a change, so it's usable. But members
    are `DAMAGER` unless someone sets a role from the party menu or a role
    check, so only `TANK`/`HEALER` mean anything.
  - Group arithmetic: in a full 5-person party, a role only one member can
    fill goes to them (3 Mages, a Priest and a Druid: the Druid tanks).
    Keep the tank and healer classes in a table, since Forever may change
    them.
- 50. Inspect in parties, for Feral Druids and Enhancement Shamans without
  BuffBot. BuffBot users announce their role (2.8), and in raids Inspect
  now reads talents against the same signature list (2.8). Parties still
  use the class lists for the rest, because Inspect only runs for Paladins
  in a raid. Waits on "Inspect at any range" in TESTING.md.
- 36. Share out other classes' raid buffs (distant future). Raid buffs
  are raid-wide, so there's nothing to split by subgroup. The scope is more
  like hiding the buff for some of the casters (two Mages: only one is
  offered Arcane Intellect). Not decided yet.
- 44. Oil reminders (distant future). Remind players to apply a mana or
  wizard oil, building on 43, along the lines of the eat reminder (42).
- 49. Pick Paladin auras by spell power (distant future), for Retribution
  Aura specifically.

## Decided against

- **Salvation (30).** Forever removed Salvation and Mass Salvation
  (development notes, 2026-11-03), so there's nothing to share out.
- **Timer-based refresh for expiring buffs.** `UNIT_AURA` fires often
  enough, and it fires when the buff drops, so the player is never left
  without it.
- **Limiting `UNIT_AURA` to the player.** Group coverage needs it wide, and
  the current cost is one string comparison per event.
- **Debouncing `GROUP_ROSTER_UPDATE` (14).** A rebuild only checks the
  player's own short buff list, so dozens of them while a raid fills cost
  nothing noticeable. The group coverage re-scan is scheduled with
  `C_Timer.After`, which covers it once rebuilds scan every member.
- **Button tooltip and cooldown swipe (19).** More distracting than
  useful. The icon dims along with the blue tint when out of mana or rage
  instead.

## Done

- [x] 32. Stale roles after a spec swap, for members without BuffBot (2.8): Forever sets a member's group role from the build on a swap between healer or tank and damage, and `ROLE_CHANGED_INFORM` drops their seen role and inspects them again. A swap between two damage builds (Feral to Balance, Enhancement to Elemental) sends nothing and waits out the 30-minute expiry. Probe: "Another member's spec swap" in TESTING.md
- [x] 40. Roles from talents (2.8): signature talents (`SIGNATURES` in `Roles.lua`) replace points per tree, which Forever can't read, for the player (`IsPlayerSpell`) and by Inspect (`C_Traits`, config -1). Rejected: an own-role dropdown, since the talents answer it
- [x] 33 and 37. Shared roles (2.8): hybrids running BuffBot announce their role from signature talents (`IsPlayerSpell`), on joining, after a spec swap, and when a Paladin asks; Paladins share roles seen from auras and Inspect, so they agree and only one inspects each member. `/bb role` lasts until logging out. Signature IDs to check: "Signature talents" in TESTING.md

- [x] 51. Use Arcane Censer (2.7.3), off by default: the button uses the Censer (item 275730) when Magical Awareness (spell 1297774, 2 hours) is missing or under 5 minutes, and the Censer is in the bags. An early use refreshes the buff. Skipped while on its 30 second cooldown, and picked up on the next event after
- [x] 45. No weapon buffs while a fishing pole is equipped (2.6.9, `d83cba0`): Shaman imbues and Rogue poisons are skipped while the hand holds an item of weapon class 2, subclass 20 (`C_Item.GetItemInfoInstant`). Checking that Forever reports that subclass is in TESTING.md
- [x] 41. Skip a buff under a stronger scroll (2.6.3), since the cast fails with "A more powerful spell is active". Arcane Intellect (2, 7, 15, 22, 31) and Power Word: Fortitude (4, 10, 26, 42, 56, 70) against scrolls of 4, 8, 12, 16, from Wowhead's Forever database. Divine Spirit rank 1 (17) beats the best Spirit scroll (15), so it's left out. Ranks that beat every scroll never look at auras. Not covered, until someone reports it: a high-rank caster's buff dropping to a lower rank on a low-level target
- [x] 42. Remind players to eat while leveling (2.6.2), since Forever's cooked food gives 5% more XP from kills. A reminder only, off by default: no food list or bag check, and any Well Fed counts. Offering the food on the button is a possible next step
- [x] 35. Usage text on the settings page (2.6.1): one small line at the top on opening the page and Alt+drag, from a plain label template (`SettingsText.xml`); `/bb help` and unknown commands list the commands. The 2.6 Commands section with a button per command was clunky and is gone
- [x] 38. A role whose blessing the class can't use falls through to the next on the role's list (a Mage set to `melee` gets Kings, not nothing) (2.5.2)
- [x] 39. Oath of Light for Holy Paladins (2.5.2): on the main tank or a `/bb role` tank, else the player's target, then kept on whoever the player cast it on; never on the player or in PvP. Spell ID, duration and stacking are launch checks in TESTING.md
- [x] Blessing of Light removed: three blessings, no Light filler, a 4th Paladin is a reserve (2.5.1)
- [x] 29, part 2. Raid coordination for 2.5: roles, Greater Blessings with exceptions, slots shared out over add-on messages, `/bb role` and `/bb raid` (`d57f9d6`, `9999d4a`, `267d427`, `de356f9`, `4ea5463`; design in `docs/plan/SPEC.md`)
- [x] 21. Blessing of Light as the raid filler (`2a815e1`). Sanctuary isn't on the live servers, so there's nothing to add for it
- [x] 29, part 1. Blessings shared out between Paladins by class lists, and only your own buffs refreshed early (`5b6d413`, `472a85e`)
- [x] Paladin blessings on the party by class, Kings, and a self-blessing dropdown (`7e411d7`)
- [x] Group buffing: party, own raid subgroup and optional whole raid, with group versions and the class skip list (`7fc9031`)
- [x] Turn tracking back on automatically after death and login (`5e871be`)
- [x] Fill in settings missing from an older saved config (`4ba4a0b`)
- [x] Re-check buffs on a full aura update outside a raid (`aa27924`)
- [x] Group range checks added to the probe table (`ffaeffe`)
- [x] Remove unused `groupHasChanged` flag (`234fb0b`)
- [x] Skip single-target buffs covered by their group version (`2665b83`)
- [x] Reset Button Position does nothing in combat (`23f2cb2`)
- [x] `/bb buffs` prints the list instead of using `DevTools_Dump` (`7a0a88f`)
- [x] Only the player's own Paladin aura counts (`7bc2b80`)
- [x] Save the button position without the anchor frame (`54af139`)
- [x] Check every spell's availability the same way, without `RanklessSpells` (`39eeb24`)
- [x] Load message reads the version from the TOC; the TOC title keeps its own copy for the add-on menu (`b94f3e8`)
- [x] Probe results filled in (`a65e3f7`)
- [x] Copy-paste slips: Strict Armor debug message (`6977911`) and the global `t` texture (`c1139e3`)
- [x] Chain Bloodrage and Battle Shout in one macro, and remove the cast handler (`3d780ad`)
- [x] Show Battle Shout without rage, tinted blue and kept in sync (`d3804e0`)
- [x] Hide the button when dead, a ghost or on a flight path (`a043b8c`)
- [x] Button stayed up on a flight path: re-check after the taxi state changes (`18aeb1d`)
- [x] Shaman imbue setting is a dropdown (`8adf27a`)
- [x] 20. Rogue poisons, per hand (`d05f0ed`). The off-hand slot and charges still need a Rogue in game (see TESTING.md)
- [x] 28. Righteous Fury for Paladin tanks, opt-in (`fee1105`). Spell ID 25780 still to check in game
- [x] Turn on luacheck's unused-variable warnings (`57415f3`)
- [x] Remove dead code, including the `PLAYER_LOGOUT` handler (`57415f3`, `b056b5f`)
- [x] Hide Icon, and Hide Text in place of Show Suggestion List (`3ec0e15`)
- [x] Suggestion list follows the button's skip rules (`8ba46a6`)
- [x] Use the client's spell names, looked up by ID (`f279f20`)
- [x] Shaman weapon imbues, with a setting to pick the imbue (`8254999`)
- [x] Party members set as tank or healer get that role's list, and
    the rest keep the class lists; re-checked on `PLAYER_ROLES_ASSIGNED`.
    The group's tank also gets Oath of Light (2.6.10). Not covered:
    melee hybrids set as `DAMAGER` (see 50).

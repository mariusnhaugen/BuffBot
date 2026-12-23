# BuffBot

Maintenance buffs made easy. BuffBot puts a single button on your screen that
casts the next self-buff you're missing. Press it until it disappears and
you're fully buffed.

Made for **WoW Forever**. The Classic Era version is no longer updated.

## How it works

- The button shows the next missing buff. A press casts it, and the button
  moves on once the buff lands.
- The text under the button lists what's still missing.
- A buff counts as missing when it's not on you, or when it's about to run
  out (under 5 minutes and under a fifth of its duration left).
- The button hides in combat, while dead or a ghost, and on a flight path.
  The keybind still works when the button is hidden.
- The icon turns blue when you don't have the mana or rage to cast it.
- Spell names follow your client's language.

## Classes

| Class | Buffs |
|---|---|
| Druid | Mark of the Wild, Thorns |
| Hunter | Trueshot Aura, Aspect of the Hawk (any other combat aspect also counts) |
| Mage | Ice Armor (Frost Armor at low level), Mage Armor in a raid, Arcane Intellect, Dampen Magic |
| Paladin | An aura (Devotion by default), Blessing of Might, Wisdom or Kings, Righteous Fury if you have Improved Righteous Fury (or always, with the button on its row), Oath of Light on your tank (or your target) if you have the talent. Party members get a blessing by class, or by role if they're set as tank or healer in the group, shared out with other Paladins |
| Priest | Power Word: Fortitude, Shadowform, Divine Spirit, Inner Fire |
| Rogue | A poison on each weapon |
| Shaman | Lightning Shield (or Water Shield if you have the talent and turn it on), a weapon imbue |
| Warlock | Demon Armor or Demon Skin |
| Warrior | Battle Shout, with Bloodrage first if you want |

Buffs you haven't learned are skipped, and a single-target buff is skipped
while its group version (such as Gift of the Wild) is on you.

**Group buffing:** Mark of the Wild, Arcane Intellect, Power Word: Fortitude,
Divine Spirit and Paladin blessings also go on your party, one press per
member, after you. Each class has a list of blessings, best first:
Warriors and Rogues Might then Kings, Hunters, Druids and Paladins Kings then
Wisdom then Might, Shamans Wisdom then Kings then Might, and Priests,
Mages and Warlocks Wisdom then Kings. A member gets the first one no other
Paladin has given them, so blessings from several Paladins stack. Kings comes
at level 20.
Members who are dead, offline or out of range are skipped, and so are
classes a buff does nothing for (see [SKIP_LIST.md](SKIP_LIST.md)). When two
or more are missing a buff and you have the Reagent Economy talent or the
reagent, the button casts the group version instead. In a raid it buffs your
own subgroup, or the whole raid if you turn that on. Pets can't be buffed in
Forever.

**Weapon buffs:** an oil or a sharpening stone on the weapon also counts, so
BuffBot won't ask you to overwrite it. Rogues get the highest rank of the
chosen poison in their bags, or another poison if they have none of it, and
a poison running low on charges counts as missing.

## Setup

- **Keybind:** the Cast key button at the top of the settings page, or Key
  Bindings > BuffBot > BuffBot Cast. A key you can press repeatedly is the fastest way to buff.
- **Move the button:** hold Alt and drag it.
- **Settings:** `/bb` or `/buffbot`.

## Settings

- **Hide Icon / Hide Text:** text-only or icon-only buffing.
- **Borderless Icon:** crops the icon's border for a cleaner look. Off by default.
- **Icon Size / Text Size:** sliders for the button and the list under it.
- **Reset Button Position.**
- **Remind me to eat while leveling:** below the level cap, reminds you when
  you aren't Well Fed, since cooked food gives more XP from kills. It can't eat
  for you, so pressing the button does nothing while the reminder shows. Off by
  default.
- **Buff your group:** your party, or the whole raid starting with your own
  subgroup. On by default. Druids also put Thorns on the group's tanks:
  anyone set as tank with `/bb role`, marked main tank, set as tank in the
  group, or seen tanking. In the open world on you and the tanks; in dungeons
  and raids only on the tanks, you included when you tank. Skipped under a
  stronger Fire Shield. Battlegrounds get it only on you. With several
  BuffBot Druids in the group, only the one with the strongest Thorns offers
  it on the tanks.
- **Mage armor / Mage armor in a raid:** Ice Armor (Frost Armor until Ice is
  learned) or Mage Armor, for outside a raid and in one. Ice Armor and Mage
  Armor by default. Only the armor picked for where you are counts.
- **Always try Bloodrage out of combat:** casts Bloodrage before Battle Shout.
- **Paladin aura:** Retribution, Devotion, Fire, Frost or Shadow Resistance.
  Devotion until the one you pick is learned. Changing it swaps you to the
  new aura once; after that, any of your own auras counts as up, so you can
  swap by hand without being asked to swap back.
- **Paladin blessing on yourself:** Might, Wisdom or Kings. Might until the
  one you pick is learned. If another Paladin has already put it on you, you
  get the next one on the Paladin list. Changing it swaps you to the new
  blessing once; after that, any blessing of your own on yourself counts as
  up.
- **Reminder to leave Cheetah:** shows Aspect of the Hawk while you're in
  Cheetah or Pack.
- **Shaman weapon imbue:** Rockbiter, Flametongue, Frostbrand or Windfury.
- **Rogue poisons:** one for each hand.

Two more pages sit under BuffBot in the settings list. Each has a list per
class: the arrows reorder it (Shift-click moves to the top or bottom),
hovering an entry and clicking its icon ignores it (a green + suggests it
again), and the small reset button beside a list puts it back. Reset all resets the whole page.

- **Class Buff Order:** the order the button casts your own buffs. Ignore one to
  leave it out, such as Thorns or Dampen Magic. Righteous Fury, for Paladin
  tanks, has a tank button beside it: lit (the default), only with Improved
  Righteous Fury; greyed, always.
- **Paladin Blessings:** which blessing a Paladin gives each class, best
  first, in parties and solo. In a raid, the lists by role below decide
  instead. Keep those the same as the other BuffBot Paladins in your raid, or
  some members can miss a blessing.

`/bb help` lists the commands.

`/bb buffs` prints your current buff list.

`/bb status` prints what BuffBot sees, in one screenshot for a bug report:
your list and why anything is left off it, what the button casts next or why
it's quiet, buffs skipped for now (no poison in your bags, no weapon), your
blessing slot and where your Oath of Light goes.

`/bb debug` turns on a log in chat of what BuffBot decides as it happens: the
next cast, slot changes, roles found by Inspect, add-on messages. It stays on
until you turn it off.

`/bb role <name> <role>` sets a party or raid member's role for blessings:
tank, melee, ranged, caster or healer. Part of the name will do. `/bb role
<name>` clears it. Roles set this way last until you log out; without one, a
member's role comes from the group's roles, what they announce, their talents
(a Paladin buffing the group inspects them), or else their class.

`/bb raid` shows which blessing each BuffBot Paladin gives, the Paladins
not on BuffBot, and every raid member's role.

## Development

See [TESTING.md](TESTING.md) for the tests and the open in-game checks,
[PROBE_RESULTS.md](PROBE_RESULTS.md) for the finished ones, and
[TODO.md](TODO.md) for open work. Releases are built from a `v*` tag by the
BigWigs packager, with notes from [CHANGELOG.md](CHANGELOG.md).

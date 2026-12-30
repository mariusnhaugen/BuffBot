# BuffBot 2.5 spec: raid blessing coordination

Source: TODO 29 and three `/grill-me` design sessions (Q1–Q31, 2026-10-26 to
2026-10-28). Generated 2026-10-28. This file is the record of the design;
`PROGRESS.md` tracks the build, one slice at a time with `/slice next`.

BuffBot Paladins in a raid agree over add-on messages on who owns which
blessing, give each raid member the blessings for their *role*, and use
Greater Blessings with per-member exceptions. As automatic as reasonable,
with as few settings as possible (TODO 18).

## Requirements

| ID | Pri | Requirement | Slice |
|---|---|---|---|
| R1 | MUST | `RAID_BUFFING` deleted (cleared on load); in a raid, group buffing covers the whole raid, own subgroup first | 01 |
| R2 | MUST | `GROUP_BUFFING` renamed "Buff your group", the single opt-out; off = self-buffs only, no `BB` messages | 01, 10 |
| R3 | MUST | Battleground or arena: no group buffing and no messages | 02 |
| R4 | MUST | Roles tank/melee/ranged/caster/healer, with role lists and class defaults; raids only, parties keep class lists | 03 |
| R5 | MUST | ~~Light is the filler when a blessing does nothing for a member~~ (2.5.1: Forever removed Blessing of Light; a useless slot blessing gives nothing) | 03 |
| R6 | MUST | `/bb role <name> <role>` and `/bb role <name>`: manual roles saved account-wide, partial names | 04 |
| R7 | MUST | Your own role comes from your talents, overridable by the manual list | 04 |
| R8 | MUST | Greaters in raids: one per class by majority role; exceptions get singles; singles when the class has one member, the Greater can't be cast, or most of the class is out of range | 06 |
| R9 | MUST | A partly covered class compares cast counts; on a tie, Greater unless it wipes an exception | 06 |
| R10 | MUST | Cast order: own buffs, then Greaters (most missing first), then singles | 06 |
| R11 | MUST | Flat suggestion list (`Greater Blessing of Wisdom > Priests`, `Blessing of Might > Feralname`) | 07 |
| R12 | MUST | Protocol `BB:v1` on `RAID` under the `BuffBot` prefix; other versions are outsiders; `/bb debug` prints traffic | 08, 10 |
| R13 | MUST | Slot rules: table by Paladin count, name sort, sticky, collisions, reserves, Might/Wisdom split, shrink merges | 09 |
| R14 | MUST | Handshake: hello, answers, state, settle window; leaving or going offline frees a slot, dying doesn't | 10 |
| R15 | MUST | Slot to blessing per member, outsider fallback; the self-blessing dropdown ignored while coordinating | 11 |
| R16 | MUST | Reload restores your slot; login and leaving the raid clear it | 12 |
| R17 | MUST | Multi-client tests show every client agrees on the slots | 13 |
| R18 | SHOULD | Detection: main-tank mark, group-finder role | 14 |
| R19 | SHOULD | Detection: talent auras, cached per GUID | 15 |
| R20 | SHOULD | Detection: Inspect queue for unknown hybrids | 16 |
| R21 | SHOULD | `/bb raid` status output | 17 |
| R22 | MUST | TESTING.md launch checks, CHANGELOG, version 2.5.0 | 00, 18 |

## Assumptions & open questions

- **No probes before coding (Q27).** Everything unprobed is mocked on the
  Classic API and the probed `PARTY` behaviour, and listed in `TESTING.md`
  "Test at launch": `RAID` add-on messages and their burst limit,
  `GetPartyAssignment("MAINTANK", unit)`, `GetRaidRosterInfo`, Inspect and
  `GetTalentTabInfo` on Forever's trees, talent-only auras, Greater Blessing
  rules.
- Forever has three blessings: Might, Wisdom and Kings. Blessing of Light is
  gone (2.5.1); its place went to Oath of Light, a Holy talent that isn't a
  blessing (TODO 39).
- In a raid, assume everyone is level 60, but still check spells are learned
  (Kings at 20, Greater Blessings at 60).
- Forever facts from the user (not Classic knowledge): single and Greater
  Blessings both last 60 minutes; improved-blessing talents are gone;
  Sanctity Aura isn't a Ret talent; Sanctuary looks deleted; Salvation is its
  own spell; hybrid specs (Feral, Enhancement, Ret, Balance) are viable and
  common.
- **Add-on message API (from the API docs, 2026-10-28):**
  - Each prefix has 10 messages, refilling at 1 per second; past that, a
    send returns `AddonMessageThrottle` (3) and is dropped.
  - Read the result with `select(-1, C_ChatInfo.SendAddonMessage(...))`: a
    deprecation wrapper moves it to the last return value.
  - Results: 0 Success, 1 InvalidPrefix, 2 InvalidMessage, 3
    AddonMessageThrottle, 4 InvalidChatType, 5 NotInGroup, 8
    ChannelThrottle, 9 GeneralError, 11 AddOnMessageLockdown (new in
    12.0.0, likely in combat in instances), 12 TargetOffline.
  - Messages are at most 255 characters. `"RAID"` falls back to `"PARTY"`
    outside a raid.
- **Roster API (from the API docs):** `GetRaidRosterInfo(i)` returns name,
  rank, subgroup, level, class, fileName, zone, online, isDead, role, isML,
  combatRole. `GROUP_ROSTER_UPDATE` doesn't fire when a member goes offline;
  `UNIT_CONNECTION(unit)` does. `PLAYER_ENTERING_WORLD` passes
  `isInitialLogin, isReloadingUi`, and saved variables are loaded before it.
- **Talent API:** `GetTalentTabInfo` and the spec APIs
  (`GetSpecializationInfo`, `GetInspectSpecialization`, …) exist on the
  Classic clients; which return useful data on Forever is a launch check.
- One realm, so `GetUnitName(unit, true)` ("First Last") is the identity for
  names everywhere: message senders, the manual role list, name sort.

## Stack & run command

Lua add-on for WoW Forever (interface 16001). Tests: busted with the mocks in
`tests/`, plus luacheck:

```sh
export PATH="$HOME/.luarocks/bin:$PATH"; busted && luacheck .
```

In game: `./deploy.sh` copies the add-on into the AddOns folder.

## Domain model

### Roles (raids only)

| Role | Blessing list | Default for |
|---|---|---|
| tank | Kings > Might | main-tank marked |
| melee | Might > Kings | Warrior, Rogue |
| ranged | Kings > Wisdom > Might | Hunter |
| caster | Wisdom > Kings | Mage, Warlock |
| healer | Wisdom > Kings | Priest; Druid, Shaman, Paladin by default |

Feral, Enhancement and Ret are melee; Balance and Elemental are caster.

**Detection, first match wins:**
1. Manual list (`/bb role`), in `BuffBotConfig.ROLES`
   (`{ ["First Last"] = "melee" }`). Local, never shared, and cleared on a
   real login (kept on `/reload`): it fixes a mistake for one session.
2. Group markers: main-tank mark → tank; `combatRole` from
   `GetRaidRosterInfo` (or `UnitGroupRolesAssigned`) → tank or healer.
3. Announced (2.8): the role a member running BuffBot sends for themselves,
   from their signature talents (see "Shared roles"). Raids and parties.
   For yourself, your own role in its place: signature talents, then the
   talent tree with the most points (`C_Traits` groups; trees of different
   roles tied give nothing). Feral by points is a bear: a cat has
   Shredding Attacks, a signature talent.
4. Seen: talent auras (Moonkin Form, or Moonkin Aura from that Druid →
   caster; Leader of the Pack with `sourceUnit` = that Druid → melee), or
   Inspect, the player's own or shared by another BuffBot Paladin
   (source `shared`). Raids only; never for yourself.
5. Class default.

**Inspect** reads the member's talents from the trait config Inspect fills
in (`C_Traits`, config -1), and matches them against the same signature
talents, then falls back to the tree with the most points, as for yourself.
Talents read that place the member nowhere give up on them for the session
(the class default stands); talents not read yet count as a failed try.

Seen roles are kept in `roleByGUID[guid] = { role, source, at, shared }`
for 30 minutes, then dropped, which puts the member back in the Inspect
queue. A dual spec swap between healer or tank and damage makes Forever
set the member's group role from the new build, which fires
`ROLE_CHANGED_INFORM` for everyone: their seen role is dropped (and shared
roles seen before the change refused), and they're inspected again unless
the new group role places them. A swap between two damage builds fires
nothing, so the 30-minute expiry is the only cover there (TODO 32). Announced roles are
kept until the member sends another, clears it (`-`) or leaves. Until a
result arrives, the class default applies. When a role changes, a blessing
already up stays until due.

**Signature talents** (`SIGNATURES` in `Roles.lua`, checked with
`IsPlayerSpell`, first match wins): Druid Eclipse → caster, Primal Bite
→ tank (also with Shifting Power: pure bears are rare), Shifting Power →
melee, Swiftmend → healer; Shaman Lightning Mastery →
caster, Stormstrike → melee, Tidal Mastery or Nature's Swiftness → healer,
Elemental Alacrity → caster, Mental Dexterity → melee; Paladin Repentance → melee (first: deep
Retribution, so a Shockadin with Oath of Light is melee), Oath of Light →
healer (deep Holy beats shallow talents from other trees), Holy Shield or
Shield Specialization → tank, Seal of Command → melee; Warrior
Shield Slam → tank. No match: nothing is announced, and the other signals or the class default
decide.

### Slots: one blessing per Paladin for the whole raid

| BuffBot Paladins | Slots |
|---|---|
| 1 | No coordination: each member gets their role's first free choice |
| 2 | `K` Kings · `MW` Might or Wisdom per member, by role |
| 3 | `K` · `W` · `M` |
| 4+ | the rest hold `-` and are reserves |

**A useless slot blessing:** when a Paladin's slot blessing does nothing for a
member (Wisdom on melee and tanks, Might on casters and healers), that Paladin
gives them nothing. 2.5.0 gave Light here, and a 4th Paladin held an `L` slot;
Forever removed Blessing of Light in 2.5.1.

### State

- `peers["First Last"] = slot`: what each BuffBot Paladin last announced.
- `mySlot`: your own slot, announced on every change.
- `BuffBotCharConfig.SLOT`: your slot, saved for a reload.
- `settling`: true for ~3 s after a hello is sent or seen.

## Protocol contract

Prefix `"BuffBot"` (registered on load), channel `"RAID"`.

```
BB:v1:<slot>     state: the slot I hold        e.g. BB:v1:MW
BB?:v1:<slot>    hello: everyone answer with state   e.g. BB?:v1:-
BB!:v1:-         goodbye: I stopped buffing the group
```

`<slot>` is `K`, `W`, `M`, `MW` or `-`. A message with another version, or
another slot (2.5.0's `L`), makes its sender an outsider. Messages carry *facts* (who holds what); every
client derives *decisions* locally from the same rules. No negotiation.

**When to send:**
- Hello when the player starts taking part: joining a raid, logging in or
  reloading in one (the first roster check after load), or turning group
  buffing back on. Zoning doesn't restart the add-on, so it sends nothing.
- An answer (state) to every hello, after a random 0–2 s delay, unless the
  player already sent their state since the hello (a slot change does that).
  A Paladin whose own hello is still settling answers at its settle instead,
  once, even if its slot didn't change.
- State whenever your own slot changes.
- State again when a state claims the slot you hold and you keep it (you sort
  first), so the claimant gives way. It may have missed or dropped you.
- Goodbye when the player stops taking part while still in the raid
  (turning group buffing off). Receivers treat it as the Paladin leaving.
  Sent once; not retried.
- A message from a sender the roster doesn't show yet (just joined) is tried
  once more after 2 s.
- A send that doesn't return `0` (e.g. `AddOnMessageLockdown` in combat) is
  retried on `PLAYER_REGEN_ENABLED`, or after 2 s out of combat, until it goes
  out. While `C_ChatInfo.InChatMessagingLockdown()` is true (an encounter's
  Chat restriction, which can outlast combat) nothing is sent or retried; the
  held messages go out on `ADDON_RESTRICTION_STATE_CHANGED` once it lifts,
  as LibSpecialization does. A lost hello goes out as a new hello (it carries the slot, so it also
  covers a lost state); a lost state goes out as the slot held at the time.
- No other timers. A newcomer costs 1 hello + 1 answer per Paladin, well
  under the 10-message burst (excess is dropped, not queued).

**Settle window:** after a hello, wait ~3 s for answers, then compute. Seeing
another Paladin's hello also holds blessings for ~3 s.
Blessing casts are held while settling (self-buffs and auras aren't), so
nobody spends 60 minutes holding a blessing that belongs to another slot.

**Who sends nothing:** a Paladin with "Buff your group" off, anyone in a
battleground or arena, and every non-Paladin (slot messages; see below for
roles).

### Shared roles (2.8, TODO 33 and 37)

So every BuffBot Paladin works from the same roles, and only one of them
inspects each member. Same prefix; `RAID` in a raid, `PARTY` in a party.
Forever's group finder only puts players in an ordinary group (no instance
group, no teleport), so `INSTANCE_CHAT` is never needed.
Clients before 2.8 only parse `BB` tags, so they ignore these.

```
BR:v1:<role|->                      my own role; "-" clears the one I sent
BR?:v1                              a Paladin in a party asks for roles
BS:v1:<guid>=<role>/<a|i>/<age>,... roles seen on others (a aura, i Inspect), age in seconds
```

- `BR` is sent by any BuffBot user of a class with signature talents
  (Druid, Shaman, Paladin, Warrior), outside PvP: once on joining a group
  (or the first roster check after login or reload), when the role changes
  (`SPELLS_CHANGED`, which fires on a talent change or spec swap, checked
  once after 1 s), and in answer to a request after a random 0–2 s, unless
  it went out since. Without a role, nothing, unless one was sent before
  (then `-`).
- The request is the coordination hello (`BB?`) in a raid, and `BR?` in a
  party, sent by a Paladin buffing the group when it joins.
- `BS` goes out, in a raid among coordinating Paladins, for each role the
  player works out from an aura or Inspect, and in answer to a hello, from
  the first Paladin by name (not counting the newcomer) only, as batches
  that fit in 255 bytes. Receivers keep the entries as their own (source
  `shared`), dated by the age sent so a relayed entry still expires 30
  minutes after it was seen, and don't pass them on. A newer entry kept
  stands. Only a Paladin's `BS` counts.
- Inspects wait while a hello settles, so a newcomer has the shared roles
  before it starts.
- A refused `BR` or `BR?` is sent again on `PLAYER_REGEN_ENABLED` or after
  2 s; a refused `BS` is dropped (the newcomer inspects for itself).

### Thorns strength (TODO 55)

So only the BuffBot Druid with the strongest Thorns offers it on the group's
tanks (`ThornsSharing.lua`). Same prefix and channels as shared roles, and its
own version, so it changes without touching `BR`. Older clients ignore it.

```
BT:v1:<strength|?|->                my Thorns damage as it would be now, rounded; "?" unknown, "-" stops
BT?:v1                              a Druid who just joined or zoned asks for everyone's
```

- Sent by a Druid with Buff your group on, in a group, outside PvP, and only
  out of combat. On joining, `BT?`, then `BT` (its strength is estimated from
  a base learned off the aura and 6% of nature spell power), or `?` until the
  Druid's own Thorns has been seen, on itself or on a member in range. The
  base is saved per character, by Thorns rank and points in Balance, so it
  outlives a `/reload`. Both go out again 5 s after a loading screen, and
  `BT` within 2 s of a ready check, in case one was lost. Again whenever it moves by a point, checked on
  every buff check, so flasks, food and gear count. In answer to `BT?` after
  a random 0–2 s, unless it went out since. `-` when Buff your group is
  turned off while still in the group.
- Only a Druid's `BT` counts. Each Druid compares the strengths heard from
  Druids in view (connected, visible, alive) with its own: the strongest
  takes every tank, a tie goes to the first by name, and a Druid whose own
  Thorns hasn't been seen yet leaves the tanks to anyone who shared a number;
  when nobody has, the first by name takes them. A Druid
  out of view drops out, so the next one takes over. Strengths from members
  who left are forgotten.
- A Thorns already on a tank counts, from anyone: no Druid overwrites a
  weaker one.
- A refused `BT` or `BT?` is sent again on `PLAYER_REGEN_ENABLED` or when a
  messaging lockdown lifts.

### Slot rules

- **Fresh assignment** (a raid forming, simultaneous hellos): name sort by
  `GetUnitName(unit, true)`, in slot order K, MW / K, W, M, then reserves.
- **Sticky:** a newcomer takes the first free slot.
- **Split (2 → 3):** the MW holder keeps W, the newcomer takes M.
- **Collision:** a hello or state claiming a slot someone already holds gives
  way; the existing holder keeps it. Only two simultaneous fresh claims are
  settled by name sort. The loser takes the first free slot or becomes a
  reserve, and re-announces.
- **Reserves:** a freed slot goes to the first reserve by name sort. Until
  then a reserve gives no raid blessings (self-buffs and auras only), so its
  button stays out of the way.
- **A Paladin leaving** (leaves the raid, or goes offline: `UNIT_CONNECTION`,
  since `GROUP_ROSTER_UPDATE` doesn't fire for it) frees their slot. Dying doesn't. Being elsewhere (in town, hearthed) doesn't.
- **Shrink (Q29):** a reserve fills the freed slot first, and nothing merges.
  Otherwise:
  - 3 → 2: M leaves → W becomes MW; W leaves → M becomes MW; K leaves → the M
    holder takes K and the W holder becomes MW.
  - 2 → 1: the last Paladin drops coordination.
- **Opting out mid-raid (Q30):** turning group buffing off sends a goodbye,
  which frees the slot as if the Paladin had left. Turning it back on sends a
  hello at `-`, like joining.
- **Handover:** the old owner's blessings stay until due; then the new owner
  casts. Nothing that's up is overwritten, and the new owner doesn't fill in
  with another blessing meanwhile. This covers a BuffBot Paladin's
  blessing from before a slot change and one from a Paladin who has left the
  raid (no `sourceUnit` in the raid).

**How each client applies them:** `BuffBot.NextSlot(me, mySlot, peers,
event)` (`Coordination.lua`) is a pure function that returns the player's own
slot; each client only ever decides its own slot and announces it.
- `{ kind = "settle" }`: the player's own hello window ended. A slot a peer
  holds goes to the peer (the player gives way).
- `{ kind = "claim", name }`: a peer's hello or state changed `peers` while
  the player is settled. A slot both hold goes to the first by name.
- `{ kind = "peerLeft", name, slot }`: a peer left or went offline (already
  removed from `peers`); reserve, then close-up rules.
- In every case the MW holder reads as W from 3 Paladins on, a slot that
  doesn't exist for the count is dropped, and a Paladin without a slot fills
  the free slots by name sort (reserves only move on `peerLeft`, since no
  slot is free otherwise).
- Recording a hello: a peer's hello slot is recorded only if nobody else
  holds it, otherwise the peer is recorded as `-`. So a stale reload never
  frees or contests the holder's slot, and a real reload keeps its own.

**Worked examples:**
- A and B form a raid: both `BB?:v1:-`, settle, name sort → A `BB:v1:K`,
  B `BB:v1:MW`.
- C joins: `C: BB?:v1:-` → A `BB:v1:K`, B `BB:v1:MW` → B `BB:v1:W`,
  C `BB:v1:M`.
- From K/W/M, A (K) leaves: C `BB:v1:K`, B `BB:v1:MW`.
- Stale reload save: `A: BB?:v1:W` → `B: BB:v1:W` (B holds it, A gives way)
  → `A: BB:v1:M` (first free) or `A: BB:v1:-`.

### Reload

Save your slot in `BuffBotCharConfig.SLOT` when it changes. When the
player starts taking part, the hello carries a saved slot (`BB?:v1:W`).
Since the save is cleared on login (`PLAYER_ENTERING_WORLD` with
`isInitialLogin`) and on leaving the raid, a save that's still there means a
reload; `isReloadingUi` isn't needed. On login or relog, start at `-` (going offline
already freed the slot). Clear the save on login and on leaving the raid
(`GROUP_ROSTER_UPDATE` with `IsInRaid()` false). Loading screens don't
restart the add-on. The collision rule handles stale saves.

## Blessing selection

### Per member (`BlessingFor`)

- **Parties, solo:** unchanged from 2.4 (class lists, the dropdown on
  yourself).
- **Raid, the only BuffBot Paladin (or a reserve, or outside coordination):**
  the member's role list; the first free blessing (learned, not on them from
  another Paladin). Your own blessing follows the dropdown.
- **Raid, coordinating:** your slot's blessing (MW → Might or Wisdom by the
  member's role, whichever is higher on their list); nothing when it does
  nothing for them. If your slot's blessing is already on them from someone else
  (an outsider still in the raid), the next useful blessing nobody has given them, down their
  role list, skipping blessings another slot covers. The `PALADIN_BLESSING` dropdown is ignored:
  you're just another member.
- Never cast over another Paladin's blessing, even when it's fading (only
  your own buffs are refreshed early).

### Greater Blessings (raids)

- One Greater per class: the blessing most of the class's members get from
  you (each member's pick from their role list, after other Paladins'
  blessings). That's the majority role's blessing unless outsiders cover
  some members, and then it saves casts. A tie goes to the blessing the
  class's default role ranks higher.
- Your own Greater Blessing on a member doesn't "stand" the way a single
  does: it went on for the class, so the member's own pick decides, and an
  exception gets their single even with the Greater up.
- Members whose own pick differs are **exceptions** and get singles. A
  Greater wipes the same Paladin's singles on that class, so exceptions are
  recast after it.
- **Singles instead of the Greater** when the class has one member; the
  Greater isn't learned, or there's neither Symbol of Kings (21177) nor
  Reagent Economy; or most of the class is out of range.
- **Partly covered class (Q22):** Greater costs 1 + every exception of yours
  in that class it would wipe; singles cost 1 per member missing it. Pick
  fewer; on a tie, Greater, unless it wipes an exception. Drift
  self-corrects: the first member coming due triggers a Greater.

### Cast order (Q23)

1. Your own buffs as today: aura, Righteous Fury if on, your blessing on you.
2. All Greaters, the class with the most members missing your blessing
   first, ties in a fixed class order.
3. All singles: exceptions and stragglers.

Out-of-range members are skipped, not waited on.

## Screens

- **Button:** unchanged; it prompts the next cast. No slot label, no "you now
  cover X" chat line.
- **Suggestion list:** flat, no member counts:
  ```
  Greater Blessing of Wisdom > Priests
  Greater Blessing of Wisdom > Druids
  Blessing of Might > Feralname
  ```
- **Settings:** "Buff the whole raid" removed. "Buff your group" tooltip:
  "Your party, or the whole raid, starting with your own subgroup." The
  self-blessing dropdown's tooltip gains: "In a raid with other BuffBot
  Paladins, blessings follow the raid's assignment."
- **`/bb role <name> <role>`:** sets a role (partial name matched against the
  raid); `/bb role <name>` clears it. Prints what changed.
- **`/bb raid`:** BuffBot Paladins and the slots they last announced
  ("reserve" for `-`, "alone" when no other BuffBot Paladin is there),
  "Not on BuffBot: …" for Paladins with no messages, one line per role
  listing members with their source ("melee: Cat Paw (manual), Tor
  (aura)", "Jaina Frost (default)" for the class default), and "N waiting for Inspect.".
- **`/bb debug`:** also prints every message sent and received.

## Inspect queue

`CanInspect` → `NotifyInspect` → `INSPECT_READY` (match the GUID, then find
the member's unit by it, since the roster may have moved them) → their
talents from `C_Traits` config -1, matched against the signature talents →
`ClearInspectPlayer`. Any range (probe, 2026-11-25), one at a time, ~1 per
1.5 s. With other BuffBot Paladins in the raid, the queue starts 0–3 s
later at random, so one of them usually inspects a newcomer and shares the
result (`BS`) before the others start. Runs only when **all** hold:
- you're a Paladin buffing the group (party or raid, TODO 50), outside PvP;
- in a raid, your slot depends on role (anything but K), or you're the
  raid's only BuffBot Paladin;
- out of combat, and not while a hello settles;
- `InspectFrame` isn't shown, nor someone's talents in `PlayerSpellsFrame`
  (any time it's shown, on a client without `IsInspecting`), and
  `/bb debug talents` isn't inspecting. Closing either window starts the
  queue again;
- the member is a hybrid (or a Warrior with nobody marked main tank) left
  on the class default.

Members `CanInspect` refuses are skipped: the queue stops when nobody it
can inspect is left, and starts again on the next roster change or at the
end of combat. An inspect gets 5 s for its `INSPECT_READY`; a member is
tried at most 3 times, or once when their talents are read and match
nothing, until their seen role expires or their group role changes. A
member inside an instance doesn't answer an inspect from outside it, so
zoning (`PLAYER_ENTERING_WORLD`) gives the tries back to members still
unplaced. In a party, a role found by Inspect picks the member's blessing
from the role lists; one from the class alone keeps the class list.
Answers to other inspects (the player's own, other add-ons') are ignored.
`/bb debug` prints each inspect asked, an answer that didn't come or had no
talents, and why the queue stopped with members waiting.

## Settings

- `RAID_BUFFING` is deleted and cleared from saved settings on load.
  CHANGELOG: "Removed: 'Buff the whole raid'. BuffBot now always covers the
  whole raid."
- `GROUP_BUFFING` ("Buff your group", default on) is the single opt-out for
  every class: party in a party, whole raid in a raid, own subgroup first.
  Off: self-buffs only, and a Paladin sends a goodbye and then no messages
  (counts as an outsider).
- Battlegrounds and arenas: group buffing off regardless (CHANGELOG
  "Changed").

## Outsiders

Paladins without BuffBot v1 never take a slot; conflicts with them are sorted
out in voice. The per-member fallback works around their blessings, decided
per member, so one outsider blessing doesn't block your Greater on the rest
of the class (covered members become exceptions).

## Out of scope

- Parties keep 2.4 behaviour (roles in parties: TODO 31).
- Salvation and Mass Salvation (TODO 30).
- Seeing another member's swap between two damage builds: no event shows it (TODO 32).
- PvP: maybe later, tested on live.
- Combat log parsing (needs a probe; retail restricts it).
- Sharing Inspect results over messages (trust problems, small gain).
- A Greater/reagent flag in messages; splitting a slot by class across extra
  Paladins; a zone-based "away" rule; a settings textbox for roles.

## Test strategy (Q28)

- **Scripted peers:** one client; specs inject `CHAT_MSG_ADDON` from fake
  Paladins (`h:receive("Bob Smith", "BB:v1:K")`) and assert on what it sent
  (`h:sent()`). For collisions, reload, stale saves, odd messages.
- **Multi-client** (`tests/helpers/raid.lua`): N real sandboxes, one shared
  roster and clock, a bus delivering `RAID` messages to everyone including
  the sender on the next tick, 10 messages per client refilling at 1 per
  second (sends past that return `3` and are dropped), `math.random` stubbed per client. For "every client
  agrees" join, leave, split, shrink and reload sequences.

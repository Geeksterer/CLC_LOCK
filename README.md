# CLC Warlock (`CLC_LOCK`)

A predictive spell-weaving priority queue and 12-slot combat tracker built specifically for **World of Warcraft: Wrath of the Lich King (3.3.5a)** Warlocks.

**Version:** `1.0.4` | **Interface:** `30300` (3.3.5a) | **Author:** Copper

![CLC_LOCK Panel](https://i.imgur.com/0b9KSYy.png)
---

## Overview

Playing a Warlock in 3.3.5a means constantly juggling cast times, DoT clipping, projectile travel times, reactive procs, raid debuffs, boss casts, pet uptime, and mana management. **CLC Warlock** gives you a wide, at-a-glance 3-zone HUD that pairs a **3-button predictive priority queue** with **12 fully configurable tracker slots per spec**, a live **Mana Bar**, a phase-aware **Execute Indicator**, a **Heroism/Bloodlust-adjusted Time-To-Die (TTD) readout**, and an auto-hiding **Target Cast Bar** with a live cast-target pill.

- **Warlock-Only:** Automatically activates on Warlock characters and stays completely dormant on all other classes.
- **Automatic Dual Spec Switching:** Detects your active spec (**Demonology**, **Affliction**, or **Destruction**) and automatically swaps both the priority engine and all 12 tracker slots when you change specs.

```text
  +-------------------------------------------------+ +-------------------+
  | [Icon] Defile                              1.4s | |    >> YOU <<      |  <- Auto-hiding Target Cast Bar
  +-------------------------------------------------+ +-------------------+
+-------------------------------------------------------------------------+
|  [DOT 1] [DOT 2] [DOT 3]   | [  NOW   ] [  2  ] |  [CD 1] [CD 2] [CD 3] |
|  [DOT 4] [DOT 5] [DOT 6]   | [  CAST  ] [  3  ] |  [CD 4] [CD 5] [CD 6] |
|----------------------------+--------------------+-----------------------|
|  [====== MANA BAR (68% - 19,420) ======|==]       [     DECIM 28%     ] |
+-------------------------------------------------------------------------+
  +---------------------------------------------+   +-------------------+
  |         NO PET - SUMMON FELGUARD            |   |     TTD 2:14      |  <- Auto-hiding Sub-Row Badges
  +---------------------------------------------+   +-------------------+
```

---

## Features

### Predictive Spell-Weaving Priority Queue
- **3-Button Lookahead (`NOW` / `2` / `3`):** Displays your immediate cast alongside the next two upcoming casts so you always know which instant spell (`Corruption`, `Curse`, `Life Tap`, etc.) to weave behind a hard cast (`Shadow Bolt`, `Haunt`, `Immolate`).
- **Mid-Cast Projection & Exact Hasted GCD:** The moment your cast bar begins, the queue projects forward to the end of your cast using your true hasted GCD (measured via `Fear` so `Shadow Trance`, `Backdraft`, `Molten Core`, `Decimation`, or non-Bane builds never skew lookahead timing).
- **Per-Target In-Flight Projectile Protection:** Tracks newly launched `Shadow Bolt` and `Haunt` projectiles per target GUID to prevent duplicate cast suggestions before debuffs land—even if you briefly swap targets and back.
- **No-Clip DoT Lead Times:** Dynamically accounts for your haste-adjusted cast times on `Immolate` and `Unstable Affliction` so refreshes land right after the final tick.
- **Clear `LT` vs. `MANA` Prompts:** Separates Glyph of Life Tap buff refreshes (`LT`) from low-mana recovery (`MANA`) so you always know why Life Tap is recommended.
- **Color-Coded Flash Cues:**
  - **Gold Pulse:** Ready to queue (highlights inside the final `0.5s` of your cast bar or when idle in combat).
  - **Orange Pulse:** Reactive procs (`Molten Core`, `Decimation`, `Shadow Trance / Nightfall`, `Backdraft`, `Eradication`, `Hyperspeed Acceleration`).
  - **Red Pulse:** Urgent upkeep (`NO PET` recovery, `>> YOU <<` cast-target alerts, `Haunt <= 3s`, `Shadow Mastery < 10s` on bosses/adds, `Corruption` rescue, emergency mana `<= 10%`, and execute burn phases).

### Spec-Specific Rotation Intelligence
- **Demonology**
  - Tracks **Shadow Mastery** (`< 10s` on bosses and encounter adds when `Improved Shadow Bolt` is talented), Curse, `Immolate`, and `Corruption` (feeding `Molten Core`).
  - **Accurate Decimation Proc Handling:** Under `<= 35%` HP, waits for the real `Decimation` buff (Ranks 1 & 2) to land before recommending `Soul Fire`—prompting `Shadow Bolt` (or `Incinerate` with Molten Core) first to trigger the proc, then prioritizing `Soul Fire` filler on both adds and bosses until `Decimation` expires.
  - **Off-GCD Demonic Empowerment:** Automatically prompts `Demonic Empowerment` (`DE`) in combat without shifting your GCD queue whenever it is talented, off cooldown, and your pet is alive. Can be disabled in the Demonology config tab.
  - **Under-20% Burn Phase (Configurable):** Automatically suppresses `Immolate`, `Corruption`, and damage curses below 20% target HP to spam `Soul Fire`, while still weaving `Curse of the Elements` (if preferred and missing), `Shadow Bolt` (to maintain `Shadow Mastery` or proc `Decimation`), low-mana `Life Tap`, and TTD-gated `Glyph of Life Tap` refreshes (kept up whenever at least `15s` remain on the target, skipped right before a kill).
- **Affliction**
  - **Shadow Mastery Upkeep:** Automatically tracks **Shadow Mastery** (`< 10s` on bosses and encounter adds when `Improved Shadow Bolt` is talented), opening with `Shadow Bolt` before `Corruption` when missing and weaving refreshes throughout the fight (including execute).
  - **Corruption Failsafe:** Protects your Corruption snapshot by triggering urgent refresh alerts (`<= 4s`) via `Haunt`, `Drain Soul`, or `Shadow Bolt`.
  - **Haunt 3-Second Rule:** Prompts `Haunt` at `<= 3s` remaining (configurable) to cover cast and travel time so `Haunt` and `Shadow Embrace` never drop.
  - **Execute Indicators:** Highlights Death's Embrace at `<= 35%` HP and switches filler to `Drain Soul` at `<= 25%` HP while continuing to alert for `Haunt`, `UA`, `Curse`, and `Shadow Mastery` weaves without breaking channel tracking.
- **Destruction**
  - Tracks **Shadow Mastery** (`< 10s` on bosses and encounter adds whenever `Improved Shadow Bolt` is talented; skipped automatically if untalented), `Immolate` (no-clip), `Conflagrate` on CD, `Chaos Bolt` on CD, `Backdraft` stacks, Curse, `Life Tap`, and `Incinerate` filler.

### Reactive AoE Mode
- **Automatic Activation:** Casting **Seed of Corruption**, **Hellfire**, or **Rain of Fire** automatically switches the HUD into **AoE Mode** for a rolling `4.5s` grace window. Tab-targeting between mobs and weaving cooldowns or `Life Tap` keeps AoE Mode active; casting any single-target rotational spell breaks out immediately.
- **Calm Standby with Critical Overrides:** Suspends single-target DoTs, curses, and fillers—showing a calm `AOE` icon in Slot 1 and `AOE <HP%>` on the Execute badge—while still surfacing critical alerts:
  1. **Missing Pet** recovery (`Fel Domination` → spec pet).
  2. **Emergency / Low Mana** `Life Tap` and **Life Tap Glyph Buff** refreshes.
  3. **Demonic Empowerment** (Demonology, off-GCD, when talented & enabled).
  4. **Boss-Only Shadow Mastery (`< 10s`):** Across all three specs (when `Improved Shadow Bolt` is talented), reminds you to weave `Shadow Bolt` on bosses (ignored on adds/trash during AoE); refreshing boss `Shadow Mastery` keeps AoE Mode active.

### Unified Curse Logic & Heroism-Adjusted Time-To-Die (TTD)
- **Manual Curse Protection:** If **you** already have any Warlock curse on the target (`Doom`, `Agony`, `Elements`, `Tongues`, `Weakness`, or `Exhaustion`), the addon suppresses all curse prompts so manual mid-fight curse swaps are never overwritten.
- **Strict CoE & Automatic DPS Fallback:** `Curse of the Elements` tracking checks strictly for `Curse of the Elements` (ignoring `Ebon Plague` and `Earth and Moon` so CoE still gets applied reliably for encounters like Lich King transitions). If your preferred curse is `Elements`, you have no curse up, and another Warlock already has `CoE` applied, the addon automatically falls back to **`Curse of Doom`** (Demonology/Destruction, on eligible bosses) or **`Curse of Agony`** (Affliction).
- **TTD-Driven Curse of Doom (`>= 65s`):** Replaces static HP% cutoffs with a live **65-second Time-To-Die** check on bosses, skipping `CoD` when a fast boss will die before it ticks while allowing `CoD` below 35% HP on long fights. If `CoD` is on cooldown (for example, after a miss) or ineligible, Demonology and Destruction suggest no curse rather than `Agony`.
- **Heroism / Bloodlust-Aware TTD Engine:** Samples both `target` and `boss1`–`boss4` (preserving boss history during add swaps) and normalizes DPS against **Heroism (`32182`)** and **Bloodlust (`2825`)** with a two-stage projection to anticipate the post-Lust DPS ramp-down. Includes a **10% HP floor** for **The Lich King (`36597`)** and works on any hostile target (bosses, encounter adds such as Raging Spirits, and trash).
- **Certainty-Gated TTD Badge:** Docked cleanly beneath the Execute/HP% box and stays completely hidden during pulls, intermissions/air phases, boss heals, or Training Dummy tests until the estimate is reliable. Color-coded for CoD readiness (`>= 65s` green, `35–64s` amber, `< 35s` red).

### Target Cast Bar & Defile Target-of-Target Pill
- **Auto-Hiding Top Cast Bar:** Appears flush above the HUD only while your target is casting or channeling, showing the spell icon, spell name, remaining time, and interruptible (gold) vs. channel (cyan) vs. uninterruptible (crimson) styling.
- **Live Cast Target Pill:** Positioned right beside the cast bar, showing the boss's current target in class color (`RAID_CLASS_COLORS`) and polling on `UNIT_TARGET` and per-frame ticks to catch instant target snaps such as Lich King's **Defile**.
- **Self-Target Alert:** Flashes bright red **`>> YOU <<`** whenever your target is casting at you.

### High-Priority Living Pet Tracking
- **Slot 1 Urgent Override:** Takes top priority over both single-target and AoE Mode whenever you lack a living pet—prompting **Fel Domination** first (if talented and off cooldown in combat) followed by your spec's summon spell (**Felguard** for Demo, **Felhunter** for Affliction, **Imp** for Destruction).
- **Out-of-Combat & In-Combat Banner:** Displays a flashing **`NO PET - SUMMON <PET>`** banner beneath the Mana Bar so you never pull without your pet active. Automatically suppressed while mounted, dead/ghost, on a taxi, or inside a vehicle.

### Smart Boss & Encounter-Add Detection
- **Boss & Encounter-Add Awareness:** Recognizes WotLK raid bosses (ICC, Ruby Sanctum, ToC/ToGC, Ulduar, Naxxramas, OS, EoE, Onyxia, VoA, plus Heroic Training Dummies) and encounter adds (Bone Spikes, Blood Beasts, Oozes, Val'kyrs, Raging Spirits, Living Embers, etc.).
- **All-Spec, Raid-Wide Shadow Mastery Tracking:** Tracks `Shadow Mastery` across **Demonology, Affliction, and Destruction** whenever `Improved Shadow Bolt` is talented (and skips prompts automatically if untalented). Combines pooled, zero-churn unbounded aura scans with a combat-log companion tracker so other Warlocks' `Shadow Mastery` (and optional Fire/Frost Mage `Improved Scorch` / `Winter's Chill`) is tracked reliably even past the 40-debuff client cap or when server timers are omitted.

### 12 Configurable Tracker Slots per Spec
- **Left Grid (Slots 1–6):** Target debuffs (`Corruption`, `Immolate`, `Unstable Affliction`, `Haunt`, Auto/Specific Curses, `Shadow Mastery`, `Shadow Embrace`).
- **Right Grid (Slots 7–12):** Self buffs, procs, and cooldowns (`Life Tap` Glyph buff, `Decimation`, `Molten Core`, `Eradication`, `Shadow Trance`, `Backdraft`, `Fel Armor`, `Living Pet Status`, `Metamorphosis`, `Immolation Aura`, `Demonic Empowerment`, `Conflagrate`, `Chaos Bolt`).
- **Consumables & Gear Built In:**
  - **Conditional Engineering Gloves (Slot 10):** Automatically verifies Engineering (`>= 400`) and the `Hyperspeed Accelerators` glove tinker on your equipped hands slot; tracks active duration and 60-second cooldown when present and hides cleanly when not equipped or on non-Engineers.
  - **Combat Potions:** Tracks `Potion of Wild Magic` or `Potion of Speed` with live bag count, active buff timer, cooldown spiral, and 1-potion-per-combat dimming regardless of which potion you drank during the fight.
  - **Trinkets & Racials:** Native slots for Trinket 1, Trinket 2, and DPS racials (`Blood Fury`, `Berserking`, `Arcane Torrent`).

### Easy Configuration & Minimap Button
- **Metamorphosis Minimap Button:**
  - **Left-Click:** Open or close the configuration window.
  - **Right-Click:** Lock or unlock the HUD frame.
  - **Drag:** Move around the minimap (position is saved automatically).
- **4-Tab Configuration Window:** Customize general settings (`General`, including toggles for the Target Cast Bar and TTD badge) and all 12 tracker slots + rotation thresholds independently for `Demonology` (including the `Demonic Empowerment` toggle), `Affliction`, and `Destruction`, with live HUD preview as you make changes.
- **Built-In Test Mode:** Preview icons, timers, stack counts, execute badges, Target Cast Bar (`Defile` → `>> YOU <<`), TTD badge, `NO PET` banner, and flash glows out of combat while positioning or scaling your HUD.

---

## Installation

Choose either method below to download **CLC Warlock**:

### Option 1: Download the Latest Release ZIP (Recommended)
1. Click **Releases** on the right side of this GitHub repository page.
2. Under the latest release (**v1.0.4**), download the `.zip` file (for example, `CLC_LOCK-v1.0.4.zip`).
3. Extract the `.zip` archive.
4. Move the extracted `CLC_LOCK` folder into your WoW 3.3.5a AddOns directory:
   ```text
   <WoW 3.3.5a Folder>\Interface\AddOns\CLC_LOCK\
   ```

### Option 2: Download ZIP from the Green `<> Code` Button
1. Click the green **`<> Code`** button near the top-right of this GitHub repository page.
2. Click **Download ZIP**.
3. Extract the downloaded `.zip` archive.
4. You want the folder inside `CLC_LOCK-main` titled `CLC_LOCK`.
5. Move the `CLC_LOCK` folder into your WoW 3.3.5a AddOns directory:
   ```text
   <WoW 3.3.5a Folder>\Interface\AddOns\CLC_LOCK\
   ```

### Verify Your Folder Path
Make sure the `.toc` file sits directly inside `CLC_LOCK` (not inside a double-nested folder):
```text
Interface\
└── AddOns\
    └── CLC_LOCK\
        ├── CLC_LOCK.toc
        ├── Core.lua
        ├── UI.lua
        ├── BossDetect.lua
        ├── Trackers.lua
        ├── Rotation.lua
        ├── Rot_Demo.lua
        ├── Rot_Affli.lua
        ├── Rot_Destro.lua
        └── Options.lua
```
Launch World of Warcraft (or type `/reload` if already logged in), make sure **CLC Warlock** is enabled on your character select AddOns list, and log in on your Warlock.

---

## Getting Started

1. **Position Your HUD:** When you first log in, the frame is unlocked. Type `/clclock test` to light up all icons, timers, the top Target Cast Bar, TTD badge, `NO PET` banner, and flash animations, then drag the bar wherever you like.
2. **Resize & Lock:** Adjust the frame scale in the config window (or with `/clclock scale 1.1`), turn off test mode with `/clclock test`, and **Right-Click the Metamorphosis minimap button** (or type `/clclock lock`) to lock the HUD and make it click-through.
3. **Customize Each Spec:** **Left-Click the Metamorphosis minimap button** (or type `/clclock config`) to toggle HUD widgets, pick your preferred Curse, potion (`Wild Magic` / `Speed`), Life Tap thresholds, Demo burn cutoff / Demonic Empowerment tracking, Affliction Haunt/Corruption timers, and all 12 tracker slots for each spec.
4. **Test on a Heroic Training Dummy:** Target a skull-level Heroic Training Dummy to test boss-level `Shadow Mastery` alerts, `Curse of Doom` rules, AoE Mode transitions, and live spell-weaving before heading into raid.

---

## Slash Commands

Use `/clclock` or `/clcl`:

| Command | Description |
| :--- | :--- |
| `/clclock config` | Open the configuration window (optional tab: `general`, `demo`, `affli`, `destro`) |
| `/clclock test` | Toggle Test Mode preview (icons, timers, cast bar, TTD, pet alert, and flashing) |
| `/clclock lock` / `/clclock unlock` | Lock (click-through) or unlock the HUD for dragging |
| `/clclock scale <0.5-2.0>` | Scale the HUD frame size (default: `1.0`) |
| `/clclock vis <always\|combat\|target>` | Set when the HUD is visible |
| `/clclock minimap` (or `/clcl mm`) | Show or hide the Metamorphosis minimap button |
| `/clclock lt <1-20>` | Set Life Tap Glyph buff refresh threshold in seconds (default: `5`) |
| `/clclock mana <5-80>` | Set Life Tap mana percentage threshold (default: `25`) |
| `/clclock spec` | Display currently detected spec and talent point split |
| `/clclock debug` | Print live spec, mana, TTD, Heroism/Bloodlust, AoE Mode, pet, Eng. Gloves, Life Tap, and queue diagnostics |
| `/clclock reset` | Reset HUD position and scale to defaults |

You can also open the configuration launcher from **Esc → Interface → AddOns → CLC Warlock**.

---

## Default Tracker Layout by Spec

| Slot | Demonology | Affliction | Destruction |
| :--- | :--- | :--- | :--- |
| **1–6 (Left / Debuffs)** | Corruption, Immolate, Curse, Shadow Mastery, *(Empty)*, *(Empty)* | Haunt, Unstable Affliction, Corruption, Curse, Shadow Embrace, Shadow Mastery | Immolate, Curse, Corruption, Shadow Mastery, *(Empty)*, *(Empty)* |
| **7–12 (Right / Buffs & CDs)** | Life Tap, Decimation, Molten Core, Metamorphosis, Eng. Gloves, Potion | Life Tap, Eradication, Shadow Trance, Trinket 1, Eng. Gloves, Potion | Life Tap, Backdraft, Conflagrate, Chaos Bolt, Eng. Gloves, Potion |

Every slot can be customized or set to `(Empty / Hidden)` per spec inside `/clclock config`.

---

## Changelog

### v1.0.4
- **25-Man Raid Performance & Memory Optimization (`Trackers.lua`):** Replaced per-tick aura table allocations inside `RefreshState()` with reusable entry pools (`buffPool` / `debuffPool`). **What this means for players:** Eliminates thousands of short-lived table allocations per second in 25-man raids, delivering smoother frame times and reducing Lua garbage-collection micro-stutters on debuff-heavy bosses.
- **Exact Hasted GCD Tracking (`Rotation.lua`):** Switched `GetGCD()` from `Shadow Bolt` to `Fear` (`5782`, an unmodified `1.5s` base cast unaffected by Bane, Nightfall/Shadow Trance, Molten Core, Decimation, or Backdraft). **What this means for players:** Your 3-button lookahead stays accurately timed during instant `Shadow Trance` procs and on talent builds without 5/5 Bane instead of falling back to an estimated GCD.
- **Demonology `<20%` Burn Phase Life Tap Upkeep (`Rot_Demo.lua`):** Added TTD-gated `Glyph of Life Tap` refreshes (kept up whenever projected TTD is `>= 15s`) and an unconditional low-mana `Life Tap` fallback inside the `<20%` execute burn phase. **What this means for players:** You keep your bonus spell power active throughout long execute burns (such as Heroic Lich King or Sindragosa) and still get low-mana recovery prompts while moving or after instants, without wasting a GCD refreshing the buff right before a boss dies.
- **Universal Combat Potion Lockout Detection (`Trackers.lua`):** Updated the `POTION` tracker to check the `enable` flag from `GetItemCooldown`. **What this means for players:** Drinking *any* potion in combat—including Runic Mana, Runic Healing, or Indestructible potions, not just Wild Magic or Speed—now accurately dims your combat potion slot for the rest of the encounter.
- **Per-Target In-Flight Projectile Tracking (`Rotation.lua`):** Keyed in-flight `Shadow Bolt` and `Haunt` expiry timers by target GUID rather than a single shared target variable, pruning expired entries automatically. **What this means for players:** Quickly tabbing to an add and flicking back to a boss no longer clears mid-air projectile protection or triggers duplicate cast recommendations.
- **Pure ASCII HUD & Config Text (`UI.lua`, `Options.lua`):** Replaced non-ASCII dashes and chevrons (`—`, `–`, `»`, `«`) with pure ASCII (`-` and `>> YOU <<`) across the `NO PET` banner, Target-of-Target pill, Test Mode previews, and Config section headers. **What this means for players:** Crisp, readable alerts and labels on every 3.3.5a client font with zero garbled characters or missing-glyph boxes.
- **Clean Target Cast Bar Teardown (`UI.lua`):** Consolidated all cast-bar hide paths (including cast completion when `rem <= 0` and Test Mode cleanup) into a shared `UI:HideTargetCastBar()` helper. **What this means for players:** Prevents lingering red glow flashes on the cast-target pill and keeps the unlocked drag banner anchored cleanly the moment a cast ends.

### v1.0.3
- **Demonology Decimation Proc Fix:** Removed speculative Decimation timers on active casts and in-flight projectiles so `Soul Fire` is never recommended before `Decimation` actually procs. Under `<= 35%` HP, prompts `Shadow Bolt` (or `Incinerate` with Molten Core) first to trigger `Decimation`, then prioritizes `Soul Fire` filler on adds and bosses until `Decimation` fades. Added a `UNIT_AURA` listener and Rank 1 (`63165`) / Rank 2 (`63167`) buff detection for instant queue updates.
- **Unified Curse Protection & CoE Fallback:** Suppressed curse suggestions across all specs whenever you already have any of the 6 Warlock curses (`Doom`, `Agony`, `Elements`, `Tongues`, `Weakness`, `Exhaustion`) active on the target. Removed `Ebon Plague` and `Earth and Moon` from `Curse of the Elements` coverage for reliable Lich King transitions. When `Elements` is preferred and another Warlock already covers `CoE`, automatically falls back to `Curse of Doom` (Demonology/Destruction) or `Curse of Agony` (Affliction).
- **Heroism / Bloodlust-Aware Time-To-Die (TTD) Engine:** Added a rolling-window TTD estimator for all hostile targets (sampling `target` and `boss1`–`boss4`), normalizing DPS against Heroism (`32182`) and Bloodlust (`2825`) with a two-stage ramp-down projection and a 10% HP floor for The Lich King (`36597`). Replaced the old `> 35%` HP rule on `Curse of Doom` with **`TTD >= 65s`**.
- **Docked TTD Badge:** Added an auto-hiding TTD readout beneath the Execute/HP% box (hidden whenever uncertain, color-coded for CoD readiness, toggleable in General options).
- **Top Target Cast Bar & Defile Target Pill:** Added an auto-hiding cast bar above the HUD paired with a class-colored target-of-target pill that polls `UNIT_TARGET` and per-frame ticks to catch boss target snaps immediately, flashing red **`>> YOU <<`** when targeting you (toggleable in General options).
- **Reactive AoE Mode:** Casting `Seed of Corruption`, `Hellfire`, or `Rain of Fire` enters AoE Mode (`AOE <HP%>` badge and calm Slot 1 standby), suspending single-target spells while continuing to prompt critical overrides (`NO PET`, `Life Tap`, `Demonic Empowerment`, and Boss-only `Shadow Mastery < 10s` across all specs when `Improved Shadow Bolt` is talented).
- **High-Priority Living Pet Tracking:** Added a top-priority Slot 1 recovery prompt (`Fel Domination` → Felguard / Felhunter / Imp), an auto-hiding `NO PET` HUD banner below the Mana Bar (active out of combat and in combat, suppressed when mounted, dead, on a taxi, or in a vehicle), and a `Living Pet Status` tracker option.
- **Demonology Demonic Empowerment:** Added off-GCD `Demonic Empowerment` priority prompts and conditional tracker visibility when talented with a living pet, plus a toggle checkbox in the Demonology config tab.
- **Conditional Engineering Gloves Tracker:** `ENG_GLOVES` now checks for Engineering (`>= 400`) and `Hyperspeed Accelerators` on equipped gloves (slot 10), automatically hiding when not applicable.
- **Diagnostics & Test Mode:** Expanded `/clclock debug` with live TTD, Lust, AoE Mode, Pet, and Eng. Gloves status, and updated `/clclock test` to preview the Target Cast Bar, TTD badge, and `NO PET` banner.

### v1.0.1
- Added unbounded aura scanning and a `COMBAT_LOG_EVENT_UNFILTERED` companion tracker for raid-wide +5% spell crit debuffs (`Shadow Mastery`, `Improved Scorch`, `Winter's Chill`) to handle 25-man raids exceeding the 40-debuff cap and omitted server timers.
- Improved `Glyph of Life Tap` buff detection via Spell ID `63321` alongside localized spell name lookup.
- Centralized addon version lookups dynamically from `CLC_LOCK.toc` via `GetAddOnMetadata`.

### v1.0.0
- Initial release with 3-button predictive spell-weaving priority queue, automatic Dual Spec switching, 12 configurable tracker slots per spec, Mana Bar with Life Tap threshold tick, Execute/phase badge, Metamorphosis minimap button, and 4-tab configuration window.

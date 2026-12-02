# CLC Warlock (`CLC_LOCK`)

A predictive spell-weaving priority queue and 12-slot combat tracker built specifically for **World of Warcraft: Wrath of the Lich King (3.3.5a)** Warlocks.

**Version:** `1.0.0` | **Interface:** `30300` (3.3.5a) | **Author:** Copper

![CLC_LOCK Panel](https://i.imgur.com/0b9KSYy.png)
---

## Overview

Playing a Warlock in 3.3.5a means constantly juggling cast times, DoT clipping, projectile travel times, reactive procs, raid debuffs, and mana management. **CLC Warlock** gives you a wide, at-a-glance 3-zone HUD that pairs a **3-button predictive priority queue** with **12 fully configurable tracker slots per spec**, a live **Mana Bar**, and a phase-aware **Execute Indicator**.

* **Warlock-Only:** Automatically activates on Warlock characters and stays completely dormant on all other classes.
* **Automatic Dual Spec Switching:** Detects your active spec (**Demonology**, **Affliction**, or **Destruction**) and automatically swaps both the priority engine and all 12 tracker slots when you change specs.

```text
+-----------------------------------------------------------------------+
|  [DOT 1] [DOT 2] [DOT 3]   | [  NOW   ] [  2  ] |  [CD 1] [CD 2] [CD 3] |
|  [DOT 4] [DOT 5] [DOT 6]   | [  CAST  ] [  3  ] |  [CD 4] [CD 5] [CD 6] |
|----------------------------+--------------------+-----------------------|
|  [====== MANA BAR (68% - 19,420) ======|==]     [     DECIM 28%     ]   |
+-----------------------------------------------------------------------+
```

---

## Features

### Predictive Spell-Weaving Priority Queue
* **3-Button Lookahead (`NOW` / `2` / `3`):** Displays your immediate cast alongside the next two upcoming casts so you always know which instant spell (`Corruption`, `Curse`, `Life Tap`, etc.) to weave behind a hard cast (`Shadow Bolt`, `Haunt`, `Immolate`).
* **Mid-Cast Projection:** The moment your cast bar begins, the queue projects forward to the end of your cast so Slot 1 shows the exact spell to press as your cast finishes.
* **In-Flight Projectile Protection:** Tracks newly launched `Shadow Bolt`, `Haunt`, `Soul Fire`, and `Incinerate` projectiles to prevent duplicate cast suggestions before debuffs land.
* **No-Clip DoT Lead Times:** Dynamically accounts for your haste-adjusted cast times on `Immolate` and `Unstable Affliction` so refreshes land right after the final tick.
* **Clear `LT` vs. `MANA` Prompts:** Separates Glyph of Life Tap buff refreshes (`LT`) from low-mana recovery (`MANA`) so you always know why Life Tap is recommended.
* **Color-Coded Flash Cues:**
  * **Gold Pulse:** Ready to queue (highlights inside the final `0.5s` of your cast bar or when idle in combat).
  * **Orange Pulse:** Reactive procs (`Molten Core`, `Decimation`, `Shadow Trance / Nightfall`, `Backdraft`, `Eradication`, `Hyperspeed Acceleration`).
  * **Red Pulse:** Urgent upkeep (`Haunt <= 3s`, `Shadow Mastery < 10s` on bosses/adds, `Corruption` rescue, emergency mana `<= 10%`, and execute burn phases).

### Spec-Specific Rotation Intelligence
* **Demonology**
  * Tracks **Shadow Mastery** (`< 10s` on bosses and encounter adds), Curse, `Immolate`, and `Corruption` (feeding `Molten Core`).
  * Automatically shifts filler to `Incinerate` on **Molten Core** (`> 35%` HP) and `Soul Fire` on **Decimation** (`<= 35%` HP).
  * **Under-20% Burn Phase (Configurable):** Automatically suppresses `Immolate`, `Corruption`, and damage curses below 20% target HP to spam `Soul Fire`, only weaving `Shadow Bolt` to maintain `Shadow Mastery` or trigger `Decimation` on a fresh target swap.
* **Affliction**
  * **Corruption Failsafe:** Protects your Corruption snapshot by triggering urgent refresh alerts (`<= 4s`) via `Haunt`, `Drain Soul`, or `Shadow Bolt`.
  * **Haunt 3-Second Rule:** Prompts `Haunt` at `<= 3s` remaining (configurable) to cover cast and travel time so `Haunt` and `Shadow Embrace` never drop.
  * **Execute Indicators:** Highlights Death's Embrace at `<= 35%` HP and switches filler to `Drain Soul` at `<= 25%` HP while continuing to alert for `Haunt`, `UA`, `Curse`, and `Shadow Mastery` weaves without breaking channel tracking.
* **Destruction**
  * Tracks `Immolate` (no-clip), `Conflagrate` on CD, `Chaos Bolt` on CD, `Backdraft` stacks, Curse, `Life Tap`, `Shadow Mastery` (when Improved Shadow Bolt is talented), and `Incinerate` filler.

### Smart Boss, Encounter-Add & Curse Detection
* **Boss & Encounter-Add Awareness:** Recognizes WotLK raid bosses (ICC, Ruby Sanctum, ToC/ToGC, Ulduar, Naxxramas, OS, EoE, Onyxia, VoA, plus Heroic Training Dummies) and encounter adds (Bone Spikes, Blood Beasts, Oozes, Val'kyrs, Living Embers, etc.).
* **No Wasted Debuffs on Trash:** Enforces `Shadow Mastery` on bosses and encounter adds while keeping it silent on normal trash. Includes an option to respect Fire/Frost Mage `Improved Scorch` and `Winter's Chill`.
* **Smart Curse of Doom Logic:** Never recommends `Curse of Doom` on adds or trash, only prompts it on bosses **strictly above 35% HP**, and tracks its 60-second cooldown across target swaps.

### 12 Configurable Tracker Slots per Spec
* **Left Grid (Slots 1–6):** Target debuffs (`Corruption`, `Immolate`, `Unstable Affliction`, `Haunt`, Auto/Specific Curses, `Shadow Mastery`, `Shadow Embrace`).
* **Right Grid (Slots 7–12):** Self buffs, procs, and cooldowns (`Life Tap` Glyph buff, `Decimation`, `Molten Core`, `Eradication`, `Shadow Trance`, `Backdraft`, `Fel Armor`, `Metamorphosis`, `Immolation Aura`, `Demonic Empowerment`, `Conflagrate`, `Chaos Bolt`).
* **Consumables & Gear Built In:**
  * **Engineering Gloves (Slot 10):** Automatically tracks `Hyperspeed Accelerators` active buff duration and 60-second cooldown regardless of which gloves you equip.
  * **Combat Potions:** Tracks `Potion of Wild Magic` or `Potion of Speed` with live bag count, active buff timer, cooldown spiral, and 1-potion-per-combat dimming.
  * **Trinkets & Racials:** Native slots for Trinket 1, Trinket 2, and DPS racials (`Blood Fury`, `Berserking`, `Arcane Torrent`).

### Easy Configuration & Minimap Button
* **Metamorphosis Minimap Button:**
  * **Left-Click:** Open or close the configuration window.
  * **Right-Click:** Lock or unlock the HUD frame.
  * **Drag:** Move around the minimap (position is saved automatically).
* **4-Tab Configuration Window:** Customize general settings (`General`) and all 12 tracker slots + rotation thresholds independently for `Demonology`, `Affliction`, and `Destruction`, with live HUD preview as you make changes.
* **Built-In Test Mode:** Preview icons, timers, stack counts, execute badges, and flash glows out of combat while positioning or scaling your HUD.

---

## Installation

Choose either method below to download **CLC Warlock**:

### Option 1: Download the Latest Release ZIP (Recommended)
1. Click **Releases** on the right side of this GitHub repository page.
2. Under the latest release (**v1.0.0**), download the `.zip` file (for example, `CLC_LOCK-v1.0.0.zip`).
3. Extract the `.zip` archive.
4. Move the extracted `CLC_LOCK` folder into your WoW 3.3.5a AddOns directory:
   ```text
   <WoW 3.3.5a Folder>\Interface\AddOns\CLC_LOCK\
   ```

### Option 2: Download ZIP from the Green `<> Code` Button
1. Click the green **`<> Code`** button near the top-right of this GitHub repository page.
2. Click **Download ZIP**.
3. Extract the downloaded `.zip` archive.
4. Rename the extracted folder from `CLC_LOCK-main` (or `CLC_LOCK-master`) to **`CLC_LOCK`**.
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

1. **Position Your HUD:** When you first log in, the frame is unlocked. Type `/clclock test` to light up all icons, timers, and flash animations, then drag the bar wherever you like.
2. **Resize & Lock:** Adjust the frame scale in the config window (or with `/clclock scale 1.1`), turn off test mode with `/clclock test`, and **Right-Click the Metamorphosis minimap button** (or type `/clclock lock`) to lock the HUD and make it click-through.
3. **Customize Each Spec:** **Left-Click the Metamorphosis minimap button** (or type `/clclock config`) to pick your preferred Curse, potion (`Wild Magic` / `Speed`), Life Tap thresholds, Demo burn cutoff, Affliction Haunt/Corruption timers, and all 12 tracker slots for each spec.
4. **Test on a Heroic Training Dummy:** Target a skull-level Heroic Training Dummy to test boss-level `Shadow Mastery` alerts, `Curse of Doom` rules, and live spell-weaving before heading into raid.

---

## Slash Commands

Use `/clclock` or `/clcl`:

| Command | Description |
| :--- | :--- |
| `/clclock config` | Open the configuration window (optional tab: `general`, `demo`, `affli`, `destro`) |
| `/clclock test` | Toggle Test Mode preview (icons, timers, procs, and flashing) |
| `/clclock lock` / `/clclock unlock` | Lock (click-through) or unlock the HUD for dragging |
| `/clclock scale <0.5-2.0>` | Scale the HUD frame size (default: `1.0`) |
| `/clclock vis <always\|combat\|target>` | Set when the HUD is visible |
| `/clclock minimap` (or `/clcl mm`) | Show or hide the Metamorphosis minimap button |
| `/clclock lt <1-20>` | Set Life Tap Glyph buff refresh threshold in seconds (default: `5`) |
| `/clclock mana <5-80>` | Set Life Tap mana percentage threshold (default: `25`) |
| `/clclock spec` | Display currently detected spec and talent point split |
| `/clclock debug` | Print live Life Tap buff, mana, and queue diagnostic readout |
| `/clclock reset` | Reset HUD position and scale to defaults |

You can also open the configuration launcher from **Esc → Interface → AddOns → CLC Warlock**.

---

## Default Tracker Layout by Spec

| Slot | Demonology | Affliction | Destruction |
| :--- | :--- | :--- | :--- |
| **1–6 (Left / Debuffs)** | Corruption, Immolate, Curse, Shadow Mastery, *(Empty)*, *(Empty)* | Haunt, Unstable Affliction, Corruption, Curse, Shadow Embrace, Shadow Mastery | Immolate, Curse, Corruption, Shadow Mastery, *(Empty)*, *(Empty)* |
| **7–12 (Right / Buffs & CDs)** | Life Tap, Decimation, Molten Core, Metamorphosis, Eng. Gloves, Potion | Life Tap, Eradication, Shadow Trance, Trinket 1, Eng. Gloves, Potion | Life Tap, Backdraft, Conflagrate, Chaos Bolt, Eng. Gloves, Potion |

Every slot can be customized or set to `(Empty / Hidden)` per spec inside `/clclock config`.

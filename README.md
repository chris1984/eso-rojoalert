# RojoAlert
<p align="center">
  <img src="https://github.com/user-attachments/assets/e6d8794e-cd83-4e65-ad81-7c912291e1d2" width="250" />
</p>

An Elder Scrolls Online addon that tracks your **Roaring Opportunist** set's internal cooldown and alerts you when it's ready to proc again.

## What It Does

Roaring Opportunist grants **Major Slayer** to you and up to 5 group members after completing a fully-charged Heavy Attack. The buff duration scales with your Spell Damage / Magicka (max 12 seconds), and the set has a 22-second internal cooldown per target.

RojoAlert tracks this cycle and shows you exactly where you are:

| State | Display | Color |
|-------|---------|-------|
| Buff active | `RO ACTIVE: 8.2s \| CD: 18.2s` | Green |
| Cooldown | `RO CD: 5.1s` | Yellow |
| Almost ready | `RO CD: 2.5s` (pulsing) | Orange |
| Ready to proc | `RO: READY!` | Cyan |

## Features

- **Set detection** — Only activates when you have 5+ pieces of Roaring Opportunist equipped. Automatically re-checks when you swap gear.
- **Dual timer** — Shows both buff remaining and cooldown remaining while the buff is active.
- **Progress bar** — Optional colored bar beneath the text that drains as the timer counts down.
- **Sound alerts** — Plays a configurable sound when the cooldown is about to expire and when it's ready. Choose from 6 different sounds.
- **Pulsing animation** — The indicator pulses when the cooldown enters the alert threshold.
- **Combat-only mode** — Optionally hide the indicator outside of combat.
- **Auto-hide when solo** — Hides when you're not in a group, since RO is a group set.
- **Custom colors** — Color pickers for all 4 indicator states (Active, Cooldown, Alert, Ready).
- **Movable & scalable** — Drag the indicator anywhere on screen. Adjust scale from 50% to 200%.
- **Test mode** — `/ra test` simulates a full proc cycle so you can preview and configure without being in a trial.
- **First-run welcome** — New users get a brief chat message explaining how to get started.

## Requirements

- [LibAddonMenu-2.0](https://www.esoui.com/downloads/info7-LibAddonMenu.html)

## Installation

1. Install **LibAddonMenu-2.0** if you don't have it already.
2. Extract the `RojoAlert` folder into your ESO addons directory:
   - **Windows:** `Documents\Elder Scrolls Online\live\AddOns\`
   - **Mac:** `~/Documents/Elder Scrolls Online/live/AddOns/`
3. Enable RojoAlert in the in-game addon manager.
4. `/reloadui` if needed.

## Slash Commands

| Command | Description |
|---------|-------------|
| `/ra` | Show available commands |
| `/ra test` | Simulate a proc cycle for preview |
| `/ra unlock` | Unlock the indicator for dragging |
| `/ra lock` | Lock the indicator in place |

## Settings

All settings are available in **Settings > Addons > RojoAlert**:

- **Sound Alert** — Toggle sound on/off
- **Alert Sound** — Choose from 6 different alert sounds (with preview)
- **Visual Alert** — Toggle the on-screen indicator
- **Show Progress Bar** — Toggle the draining progress bar
- **Hide When Solo** — Hide when not in a group (default: on)
- **Combat Only** — Hide outside of combat (default: off)
- **Alert Threshold** — How many seconds before cooldown expiry to trigger the alert (1–10s, default: 3)
- **Display Scale** — Scale the indicator (50%–200%)
- **Colors** — Custom color pickers for Active, Cooldown, Alert, and Ready states
- **Lock/Reset Position** — Lock the indicator or reset to default position

## Author

Chris Roberts

# Changelog

## 1.8 — 2026-12-07

### Added

- Added available grenade types to the middle-mouse weapon attachment wheel after the stock weapon commands. The wheel updates after inventory changes and compacts entries when a type is depleted. Explosive types share a submenu when space is limited.
- Added a saved **Add grenades to weapon wheel** On/Off switch beneath the after-throw setting.
- Added the saved **After throwing a grenade** setting at the bottom of **Immersion Settings**, using the same switcher as the stamina and health display. Choose **Next grenade** or **Previous equipment**.
- Added English and German setting labels, with English as the fallback.

### Fixed

- Populate the weapon wheel even when it opens without native attachment entries or a populated-items callback.
- Keep the original weapon commands available in both the main wheel and grenade submenus.
- Show each grenade type directly on resizable wheels. Group entries only when the wheel has a fixed limit and would overflow.
- Show the grenade name and inventory icon in each entry, with a stock grenade pictogram when the inventory icon is unavailable.
- Returning to previous equipment after throwing restores the last equipped non-grenade item even after cycling through grenade types.

## 1.6

- Cycle grenade types using the mouse wheel or your current grenade key.
- Draw the next available grenade after a throw, without raising and lowering empty hands between grenades.

# Changelog

## 1.12.3 — 2027-01-02

- The PAK file is now directly in `Test_C/Content/Paks/` in both packages, because it did not load from the `~mods` subfolder for some players.
- When updating, delete the old `GrenadeWheel_AdaptiveAmber_P.pak` from `Test_C/Content/Paks/~mods/`, so that only one copy remains.

## 1.12.2 — 2026-12-29

- The **Bounciness** and **Sliding** sliders now use the same colour as the game's own sliders instead of green.

## 1.12.1 — 2026-12-27

- With night vision active, the throw preview uses a muted orange line with a subtle contrast edge.
- **Bounciness** and **Sliding** now affect only grenades you throw. Grenades thrown by others keep their original behaviour.
- Opening the inventory or another menu while switching grenades no longer leaves you empty-handed. The switch completes once the menu closes.
- The throw preview recovers from a temporary error after a respawn or map change.
- Settings no longer risk returning to an earlier choice when the game rebuilds the menu.
- Game assets are checked and refreshed after map changes to reduce the risk of crashes.

## 1.12 — 2026-12-16

- The weapon wheel uses a stronger amber background for the selected tile. The extra outline around selected grenades has been removed.
- Updated upgrade instructions to remove old GrenadeWheel files and preserve settings.ini.

## 1.11.1 — 2026-12-15

- With **Amber weapon wheel highlight** enabled, the selected grenade now has a subtle amber outline around its existing highlight. Other wheel actions are unchanged.
- Choose between a full download with UE4SS and a mod-only download for existing UE4SS installations.

## 1.11 — 2026-12-13

### Throw preview

- The arc now adapts to the background, switching smoothly between amber in shadow and orange against bright skies.
- A softer, tapered line reduces flicker and ends at a smaller first-impact marker. Short previews no longer kink at the tip.

### Experimental settings

- Try **Bounciness** (default 85%) and **Sliding** (default 60%) under **Settings → Gameplay → Grenade Settings**. Lower values reduce bouncing or sliding. Changes are saved and apply to the next throw.
- **100% restores the original game value for each slider.** Set both to 100% for the original behaviour.

### Updating

Extract the full installation ZIP into your game folder, including both Binaries and Content under Test_C. Existing preferences are preserved.

## 1.10 — 2026-12-12

### Added

- Show a plain quantity in the bottom-right corner of each grenade type’s weapon-wheel entry when two or more are available. The count updates after throws and inventory transfers.

### Documentation

- Updated the weapon-wheel screenshot to show the quantity indicator alongside the original weapon actions.

## 1.9 — 2026-12-11

### Added

- Added **Grenade trajectory preview**, off by default. A soft amber line shows the predicted path up to first impact or fuse expiry. The visible line starts one third of the way along the path or after 1.5 metres, whichever comes first. A brighter glow marks the first impact.
- Added **Amber weapon wheel highlight**, on by default. It gives the highlighted grenade or weapon action a warmer background. Turning it off restores the game's original colors.

### Changed

- Moved the mod's options into a dedicated **Grenade Settings** section below **Immersion Settings**.
- **Next grenade** now draws the thrown type while it is available, then cycles to another available type.

### Technical notes

- The trajectory uses separate release offsets for overarm and underarm throws and reads the held grenade's prediction settings and fuse. The preview reuses one mesh for the tapered line and surface-aligned marker. It refreshes as aim changes and limits repeated sweeps while stationary.
- The trajectory line has a base starting width of 6 cm including its glow. The first-impact marker has a 25 cm base diameter. Both scale with camera distance.
- Gameplay updates are skipped in the main menu.

### Documentation

- Updated the in-game guide with screenshots of the tactical rig, weapon wheel, throw preview, and settings.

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

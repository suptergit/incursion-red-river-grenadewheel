![GrenadeWheel banner](docs/images/GrenadeWheel-Header.png)

# GrenadeWheel for Incursion Red River

Select grenades from the weapon attachment wheel, cycle them with the mouse wheel, and preview their flight while aiming.

## Tested game version

GrenadeWheel 1.12.3 targets **Incursion Red River 1.4.1.1** with UE4SS 4.0.0. The test environment is Linux with Steam Proton.

## Install on Windows or Linux

1. Choose one package from [Releases](https://github.com/suptergit/incursion-red-river-grenadewheel/releases/latest). Choose **with UE4SS** for a fresh installation or **without UE4SS** if you already have UE4SS 4.0.0 installed.
2. In Steam, right-click **Incursion Red River** and choose **Manage → Browse local files**.
3. Extract the ZIP into the folder that opens (`PROJECT QUARANTINE`). Merge the `Test_C` folders if prompted. For upgrades, follow the cleanup steps below before extracting.
4. **Windows:** Launch the game normally.  
   **Linux (Steam Proton):** Open **Properties → Launch Options** and enter:

   ```text
   WINEDLLOVERRIDES="dwmapi=n,b" %command%
   ```

   If you already have launch options, put only `WINEDLLOVERRIDES="dwmapi=n,b"` before the existing command and keep your existing `%command%`.

### Updating from an earlier version

1. Close the game and back up `settings.ini` from `Test_C/Binaries/Win64/ue4ss/Mods/GrenadeWheel/` if present.
2. Delete the old `GrenadeWheel` mod folder and any old `GrenadeWheel_AdaptiveAmber_P.pak` in `Test_C/Content/Paks/~mods/` or directly in `Test_C/Content/Paks/`. Keep other mods and game PAKs in place.
3. Extract one 1.12.3 ZIP into the game folder, merge `Test_C`, and restore `settings.ini` in the new `GrenadeWheel` folder.

## Using GrenadeWheel in game

### Choose and switch grenade types

Open the **weapon attachment wheel** with the middle mouse button and select a grenade to draw it. Each available type gets one entry after the weapon functions. If you have two or more of that type available, the count appears in the bottom-right corner and updates after throws and inventory transfers. If space is limited, grouped entries such as **Explosive grenades** open a submenu. With **Amber weapon wheel highlight** enabled, the selected tile gets a stronger amber background.

![Weapon wheel in daylight with two RGO grenades available](docs/images/wheel-day.png)

<img src="docs/images/weapon-attachment-wheel.png" alt="Weapon attachment wheel with counts for gas and smoke grenades alongside the original weapon actions" width="850">

- **Mouse wheel** — while holding a grenade, scroll up for the previous type or down for the next type. The mouse wheel works normally outside grenade handling, including in the inventory.
- **Grenade key** — press your bound grenade key (default **G**) to draw a grenade. Press it again while holding one to switch to the next type.

### Preview the throw and choose what happens next

Enable **Grenade trajectory preview** to see the arc while aiming. It shifts from warm amber in shadows to vivid orange against bright backgrounds. With night vision active, it uses a muted orange with a subtle contrast edge. The small glow marks the predicted first contact. The preview ends there, before any bounce or slide.

| Daylight | Darkness |
| --- | --- |
| ![Orange arc against a bright sky](docs/images/grenade-trajectory-preview.png) | ![Amber arc at night](docs/images/grenade-trajectory-night.png) |

![Daylight preview over a truck](docs/images/arc-truck.png)

With **Next grenade** selected, throwing automatically draws another grenade of the same type while one is available. If that type runs out, the mod draws the next available type. Choose **Previous equipment** to return to the last item you held before the grenade. You also return to that item when no grenades are available.

### Configure the mod

Open **Settings → Gameplay → Grenade Settings**, directly below **Immersion Settings**. The mod saves these options.

- **After throwing a grenade** — **Next grenade** (default) or **Previous equipment**.
- **Add grenades to weapon wheel** — **On** (default) shows available grenade types. **Off** hides the grenade entries.
- **Amber weapon wheel highlight** — **On** (default) uses the amber background for highlighted grenade and weapon entries. **Off** restores the game's original highlight.
- **Grenade trajectory preview** — **On** shows the arc while aiming. The preview is **Off** by default.

### Experimental sliders

Both sliders are **experimental**. They affect only grenades you throw. Changes apply to the next throw and are saved between sessions.

| Setting | Default | Lower values |
| --- | ---: | --- |
| Bounciness | 85% | Reduce the bounce after impact |
| Sliding | 60% | Reduce sliding after impact |

**100% restores the original game value for each slider.** Set both to 100% to keep the original behaviour while using the wheel and preview.

<img src="docs/images/grenade-settings.png" alt="Grenade Settings in the Gameplay tab showing the preview enabled and both experimental sliders" width="740">

## Project information

See the [changelog](CHANGELOG.md) for version history and the [contribution guide](CONTRIBUTING.md) for development and release practices.

## Credits

- **Codex** — contributor to mod development and documentation.
- **UE4SS contributors** — the bundled ZIP includes UE4SS 4.0.0 and its license. [UE4SS 4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v4.0.0)

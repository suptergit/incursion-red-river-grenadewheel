# GrenadeWheel for Incursion Red River

Use the mouse wheel to cycle through grenades in your vest and belt while holding a grenade. Your grenade key can also select the next type.

## Tested game version

GrenadeWheel 1.8 was tested in the Hideout on **Incursion Red River 1.4.0.5**, using UE4SS 4.0.0 on Linux with Steam Proton.

## Install on Windows or Linux

1. Download the `Incursion-Red-River-GrenadeWheel-*-with-UE4SS.zip` asset from the [latest release](https://github.com/suptergit/incursion-red-river-grenadewheel/releases/latest). The ZIP includes UE4SS 4.0.0.
2. In Steam, right-click **Incursion Red River** and choose **Manage → Browse local files**.
3. Extract the ZIP into the folder that opens (`PROJECT QUARANTINE`). Merge the `Test_C` folders if prompted. When updating GrenadeWheel, replace its existing files.
4. **Windows:** Launch the game normally.  
   **Linux (Steam Proton):** Open **Properties → Launch Options** and enter:

   ```text
   WINEDLLOVERRIDES="dwmapi=n,b" %command%
   ```

   If you already have launch options, put only `WINEDLLOVERRIDES="dwmapi=n,b"` before the existing command and keep your existing `%command%`.

## In-game controls

- **Mouse wheel** — while holding a grenade, scroll up for the previous type or down for the next type. The wheel retains its normal behavior outside grenade handling, including in the inventory.
- **Grenade key** — press your bound grenade key (default **G**) to draw a grenade. Press it again while holding one to select the next type.
- **Weapon attachment wheel** — open the wheel with the middle mouse button and select a grenade to draw it. Grenades from your vest and belt appear after the weapon attachments, with one entry per available type. When the wheel has a fixed limit and runs out of space, select **Explosive grenades** to open a submenu for the individual types. Weapon attachment commands stay at the front of the wheel, including in the submenu. Use **Gameplay → Immersion Settings → Add grenades to weapon wheel** to turn this on or off.
- Move grenades into your **vest or belt** to make them available. The next selection uses your updated inventory, including changes you make while holding a grenade.
![Weapon attachment wheel showing grenade icons next to the original flashlight and laser controls](docs/images/weapon-attachment-wheel.png)

## Grenade settings

Open **Settings → Gameplay → Immersion Settings**. Both choices are saved.

- **After throwing a grenade** — choose **Next grenade** to automatically draw another grenade when available, or **Previous equipment** to return to the last item you held before the grenade. When no grenade is available, both options return to your previous equipment.
- **Add grenades to weapon wheel** — set to **On** to show available grenade types in the weapon attachment wheel. Set to **Off** to hide the grenade entries.

![Immersion Settings showing After throwing a grenade and Add grenades to weapon wheel](docs/images/immersion-settings.png)

## Project information

See the [changelog](CHANGELOG.md) for version history and the [contribution guide](CONTRIBUTING.md) for development and release practices.

## Credits

- **Codex** — contributor to mod development and documentation.
- **UE4SS contributors** — the release ZIP includes UE4SS 4.0.0 and its license. [UE4SS 4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v4.0.0)

# GrenadeWheel for Incursion Red River

Cycle through the grenades in your vest and belt with the mouse wheel or your grenade key. After a throw, GrenadeWheel draws the next available grenade.

## Install on Windows or Linux

1. Download `Incursion-Red-River-GrenadeWheel-1.6-with-UE4SS.zip` from the [latest release](https://github.com/suptergit/incursion-red-river-grenadewheel/releases/latest). The ZIP includes UE4SS 4.0.0.
2. In Steam, right-click **Incursion Red River** and choose **Manage → Browse local files**.
3. Extract the ZIP into the folder that opens (`PROJECT QUARANTINE`). Merge the `Test_C` folders if prompted. When updating GrenadeWheel, replace its existing files.
4. **Windows:** Launch the game normally.  
   **Linux (Steam Proton):** Open **Properties → Launch Options** and enter:

   ```text
   WINEDLLOVERRIDES="dwmapi=n,b" %command%
   ```

   If you already have launch options, put only `WINEDLLOVERRIDES="dwmapi=n,b"` before the existing command and keep your existing `%command%`.

## In-game controls

- Press your **grenade key** (default **G**) to draw a grenade. Press it again while holding a grenade to select the next type.
- While holding a grenade, scroll **up** for the previous type or **down** for the next type. The mouse wheel keeps its normal behavior when your hands are free or the inventory is open.
- Move grenades into your **vest or belt** to make them available. You can move them while holding a grenade. The next selection uses the updated inventory. Grenades in your backpack stay there.
- Throw a grenade to draw the next available one automatically. If your vest and belt are empty, the game returns to your previous equipment.

## Credits

The release ZIP includes UE4SS 4.0.0 and its license. [UE4SS 4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v4.0.0)

# Generated Combat and UI Assets

This folder contains generated transparent PNG assets used by the current prototype.

- `fx_*.png` are combat feedback sprites for hit, crit, parry, perfect dodge, red danger, and execution effects.
- `icon_*.png` are HUD, resource, room, and reward icons.
- `Scripts/Tools/BuildCombatUiAssets.py` regenerates the full set deterministically.

Runtime scripts load these images directly with `ImageTexture`, so they work even before Godot import metadata exists.

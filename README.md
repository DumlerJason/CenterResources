# CenterResources
WoW Forever AddOn To Center Player Frames

This is a nearly 100% AI Written addon.
It has custom Player, Target, Target of Target, Pet and Focus frames where the portrait is centered between the health and resource bars.

Version 2.10.0
- Other nameplates: every other unit's nameplate becomes a minimal plate - name, small level pip, thin health bar in the target frame's colours. `/cr otherplates` for diagnostics.
- Target nameplate: replaces the look of your target's nameplate with a custom, mirrored plate (portrait on the right, level pip, health/power bars, name, debuff row above, buff row below). Options > Nameplate Settings; `/cr targetplate` for diagnostics.
- Target of Target nameplate: a small plate (level pip, health bar, power bar, aura row) to the left of your target's nameplate. Offset, scale and on/off under Options > Nameplate Settings; `/cr totplate` for diagnostics.
- Nameplate list panel (Options > Nameplate Settings > Show nameplate list panel, or /cr plates on|off): every available nameplate as name + level pip in three columns (mobs and enemies, players, others). Locks/unlocks with the other frames. Experimental.

Version 2.8.0
- Code reorganised into API/, Logic/ and Frames/ folders (no behaviour change) in preparation for nameplates. See PROJECT_NOTES.txt.

Earlier (2.5.2):
- Player, Target, Target of Target, Pet and Focus frames exist and can be positioned.
- Portraits are clickable and default menus for frames display.
- WoW client Player, Target, Target of Target, Pet and Focus frames can be hidden.
- Custom frames are configurable through UI menu.
- Pet frame displays pet happiness.
- Native Forever client Aura manager displays auras in and out of combat as expected.

I can't stress enough that this was written by AI and you can tell.  The AddOn is pretty functional, but the fonts on the aura buttons can't be updated without reloading the addon.  Using up nearly 100% of the tokens available to a free plan didn't fix it.  Those options may get reverted and removed in a future update; not by AI but by me.

# Screenshots
![Player and target frames](Screenshots/Player_and_Target.png)

![Player and target frames](Screenshots/Player_and_Pet.png)
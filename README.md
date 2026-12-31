# ErroUI

A Factorio mod that improves parts of the interface that get crowded in big, heavily modded games. It currently does three things: groups the surface list in remote view, shows a short info card for whatever you point at, and trims planet tooltips.

Requires Factorio 2.1 and Space Age. This is an early version, and some of the grouping rules can't be changed in game yet.

## Grouped surface list

Replaces the vanilla surface list in remote view with one you can search, group and collapse.

- **By planet:** each planet is listed with its platforms. A platform belongs to every planet whose icon or full name is in the platform's name. Platforms that name no planet are counted at the bottom of the list.
- **By type:** planets, stations and shuttles. A platform is a station if its name starts with "Station"; every other platform is a shuttle.
- **Your own types:** in the "By type" view, create, rename and delete types. Right-click rows to pick them up, then click a type to move them there.
- **Search** by surface name or planet.
- **Planet tooltips:** point at a planet to see what is unusual about it.
- **Platform status:** see where each platform is or where it's heading, and whether it's paused.
- **Remembers your view:** going back to a surface returns you to the position and zoom you left it at.
- **Factorissimo support:** optionally show factory floors under their planets.

The vanilla list is still needed for the space map and for deleting platforms. Close the panel to switch to it, and use the "Grouped list" button to come back.

## Info card

A compact alternative to the vanilla entity tooltip, shown in the bottom right corner. It only includes the lines that apply:

- Name and quality
- Status, such as "Target full" or "No power"
- Power satisfaction and maximum consumption
- Health, only when damaged
- Speed, productivity and quality bonuses
- **Mining drills:** output per second, resource drain, and ore left in the ground or fluid yield
- **Assemblers and furnaces:** output per second for the current recipe
- **Ore patches and accumulators:** amount left, and charge

Output rates are what the machine makes when running at full speed, not a measurement of what it's doing now.

### Recommended settings

The card works best with the full vanilla tooltip out of the way but still a key press away. In **Settings > Interface**:

1. Turn off **Entity tooltip on the side**.
2. Set **Entity tooltip delay** to **Never**.

Then hold the "Activate tooltip" key (Left Shift by default) to see the full tooltip at your cursor.

## Planet tooltips

Planet mods add a line to the tooltip of every planet, even when it only matters on one. With ErroUI, a planet only gets a line for what is unusual about it:

- **Freezing**, if buildings need heat
- **Gravity and temperature**, only at the extremes
- **Robot energy usage**, unless it is ×1
- **Properties added by other mods**, only on planets where they differ from the default

Solar power, day length, evolution factor and contents are always shown. Pressure and magnetic field are left out. Factoriopedia still lists every property, and recipes and buildings still show which surface conditions they need.

## Controls

| Default key | Action |
|---|---|
| Ctrl + Shift + M | Switch between the grouped and vanilla surface lists |
| Ctrl + Shift + I | Turn the info card on or off |

Both can be changed in Factorio's control settings.

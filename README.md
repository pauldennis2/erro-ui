# ErroUI

A Factorio mod that improves parts of the interface that get crowded in big, heavily modded games. It currently does four things: groups the surface list in remote view, shows a short info card for whatever you point at, trims planet tooltips, and adds a planet report.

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

A compact alternative to the vanilla entity tooltip, shown in the bottom right corner or under your pins. It only includes the lines that apply:

- Name and quality
- Status, such as "Target full" or "No power"
- Power satisfaction, maximum consumption, and how much modules and beacons change it
- Health, only when damaged
- Speed, productivity and quality bonuses
- **Mining drills:** output per second, resource drain, and each expected resource with the amount left or its yield
- **Assemblers and furnaces:** output per second for the current recipe, and crafting speed
- **Labs:** research speed, and the science packs inside
- **Combinators:** the signals coming in on each wire, and the signals going out
- **Ore patches and accumulators:** amount left, and charge
- **Containers and vehicles:** slots used, and contents with the most first
- **Vehicles:** current and top speed, acceleration, fuel consumption and how long the fuel lasts, and shields and ammo for those that have them
- **Locomotives:** everything the train is carrying
- **Anything holding science packs:** what the packs are worth, counting better quality for more, in total and for each kind. It uses the game's real values, so changes by other mods are included. It is left out when every pack is worth 1, as it would only repeat the item counts. Partly used packs in labs count as full.
- **Spidertrons:** their name, if you gave them one
- **Tanks, pipes and pumps:** which fluid is inside, and how much
- **Belts:** status, speed and contents
- **Roboports:** available and total robots in the network, and the robots and repair packs inside
- **Power poles, switches, accumulators, solar panels and generators:** the network's satisfaction, production and accumulator charge. Steam engines and turbines also show their own output.
- **Beacons:** how many of each kind affect a machine
- **Stats added by other mods**, such as Rigor
- **Items on the ground:** which item it is, and how many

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

## Planet report

An early prototype. One row per planet, with the ones that need attention at the top:

- **Science:** whether each pack is being made, full or stalled, and how many are in stock where they are needed.
  - Packs are expected to be shipped to a planet you choose (Nauvis by default). A pack that is full here but under 10,000 there is marked as not being shipped.
  - Packs used on the planet that makes them are judged by the stock there. That covers packs that a lab on the planet holds, that a recipe on the planet uses up, or that only go into a special lab found there.
  - The base game's own packs (automation, logistic and so on) are expected to stay on the planet that makes them. If you do ship them, turn on "Base game science is shipped" in the mod settings, under Per player.
- **Rocket silos:** how many are ready, and which rocket parts are missing. A part is missing if the silo lacks it and the planet's robot networks hold 5 or fewer.
- **Threat:** buildings destroyed in the last hour, and whether anything is under attack now.

Click a planet for its least filled landing pad requests, best modules, what was destroyed, factory size and evolution.

Stock counts what is in robot networks and landing pads, not on belts or in ordinary chests. Factorissimo floors count towards their planet.

The report is read once when you open or refresh it, one surface per tick. It costs nothing while closed.

## Settings

In **Settings > Mod settings**:

| Setting | Tab | What it does |
|---|---|---|
| Concise in-game tooltips (info card) | Per player | The info card |
| Info card: position | Per player | Bottom right corner (default), or under your pins. In remote view, or with little room below the pins, it always uses the corner. |
| Info card: move down by | Per player | Fine-tunes the position under your pins. Mods can't see exactly where the pin list ends. |
| Info card: delay (seconds) | Per player | How long to point at something before the card appears. 0 by default. |
| Grouped surface list | Per player | The grouped list in remote view |
| Base game science is shipped | Per player | See [Planet report](#planet-report) |
| Concise planet tooltips | Startup | The shorter planet tooltips. Needs a restart. |

## Controls

| Default key | Action |
|---|---|
| Ctrl + Shift + M | Switch between the grouped and vanilla surface lists |
| Ctrl + Shift + I | Turn the info card on or off |
| Alt + P | Open or close the planet report |

These can be changed in Factorio's control settings.

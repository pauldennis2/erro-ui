-- Naming and grouping rules. These are the things most likely to become mod settings later.
return {
  -- Platforms whose name starts with this word are stations; all others are shuttles.
  station_prefix = "station",
  -- Listed first.
  hub_planet = "nauvis",
  -- Factorissimo's surfaces. What comes before the match is the name of the surface the factories are on.
  factory_pattern = "%-factory%-floor$",
  -- Surfaces whose name matches any of these Lua patterns are never listed.
  hidden_surface_patterns = { "^factory%-travel%-surface$" },
  -- Lua pattern -> planet, for surfaces whose names do not start with their planet's name.
  surface_parents = { ["^linox%-surface"] = "linox-planet_linox" },
  -- Closely linked planets that share one group in the "By planet" view.
  systems = { { "apia", "carnova" } },
  -- How often an open panel checks for changes, in ticks.
  refresh_ticks = 60,
  -- How often the info card updates its numbers while you point at something, in ticks.
  card_refresh_ticks = 15,
  report = {
    -- A science pack is well stocked from this many on the planet it is compared with.
    enough_science = 10000,
    -- The same, for packs that are used somewhere else, such as on the planet that makes them.
    enough_local = 1000,
    -- A rocket part counts as missing if the robot network has this many or fewer.
    part_available = 5,
    -- Buildings lost in the last hour.
    threat_medium = 20,
    threat_high = 100,
    -- How much each cell shows before the details are opened.
    science_lines = 3,
    request_lines = 3,
  },
}

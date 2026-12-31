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
}

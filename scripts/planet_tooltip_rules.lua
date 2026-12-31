-- What counts as unusual in a planet's tooltip. Used by planet_tooltips.lua.

local rules = {}

-- Position among all tooltip lines: 0 is the top, vanilla and other mods' lines default to 100.
rules.alert_order = 1
rules.reference_order = 2

-- A property that isn't listed here gets a line on planets where it differs from its default.
--   "vanilla":   leave the property alone.
--   "reference": never a line in the tooltip, only in Factoriopedia.
--   a list:      the first step that matches gives the line's label (see [erro-ui-planet]).
rules.properties = {
  ["solar-power"] = "vanilla",
  ["day-night-cycle"] = "vanilla",
  -- Planet Rabbasca's internal flag. Its name is blank, so a line for it would be blank too.
  ["rabbasca-or-space"] = "vanilla",

  ["pressure"] = "reference",
  ["magnetic-field"] = "reference",
  -- PlanetsLib. The freezing line comes from the planet itself, so it works without PlanetsLib.
  ["is-freezing"] = "reference",

  ["gravity"] = {
    {at_least = 100, label = "very-high-gravity"},
    {at_least = 40, label = "high-gravity"},
    {at_most = 2.5, label = "very-low-gravity"},
  },
  -- PlanetsLib, in kelvin. The default is 288.
  ["temperature"] = {
    {at_least = 328, label = "hot"},
    {at_most = 248, label = "very-cold"},
  },
}

return rules

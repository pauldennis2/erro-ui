-- Data stage. Shortens the vanilla planet tooltip: surface properties are hidden, and each planet
-- gets a line only for what is unusual about it. Factoriopedia still lists every property.
--
-- Hiding a property does not hide it from the surface conditions of recipes and buildings.

local rules = require("scripts.planet_tooltip_rules")

local properties = data.raw["surface-property"]

local function format_number(value)
  local text = string.format("%.2f", value):gsub("0+$", ""):gsub("%.$", "")
  return text
end

local function format_value(property, value)
  if property.is_time then
    local seconds = value / 60
    if seconds < 60 then return {"erro-ui-planet.seconds", format_number(seconds)} end
    return {"erro-ui-planet.minutes", format_number(seconds / 60)}
  end
  local text = format_number(value)
  local unit_key = property.localised_unit_key or ("surface-property-unit." .. property.name)
  return {"?", {unit_key, text}, text}
end

local function property_name(property)
  return property.localised_name or {"surface-property-name." .. property.name}
end

-- The alert's label if this value is unusual, otherwise nil.
local function alert_name(property, value)
  local rule = rules.properties[property.name]
  if rule == "reference" then return nil end
  if not rule then
    if value ~= property.default_value then return property_name(property) end
    return nil
  end
  for _, step in ipairs(rule) do
    if (step.at_least and value >= step.at_least) or (step.at_most and value <= step.at_most) then
      return {"erro-ui-planet." .. step.label}
    end
  end
  return nil
end

-- Properties this file takes over from the vanilla tooltip, in a fixed order.
local handled = {}
for name, property in pairs(properties) do
  if not property.hidden and rules.properties[name] ~= "vanilla" then
    handled[#handled + 1] = property
  end
end
table.sort(handled, function(a, b)
  local order_a, order_b = a.order or "", b.order or ""
  if order_a ~= order_b then return order_a < order_b end
  return a.name < b.name
end)

local function add_lines(planet)
  local values = planet.surface_properties or {}
  local fields = {}
  local function add_alert(name, value)
    fields[#fields + 1] = {
      name = {"erro-ui-planet.alert", name},
      value = value,
      order = rules.alert_order,
      show_in_factoriopedia = false,
    }
  end

  if planet.entities_require_heating then
    add_alert({"erro-ui-planet.freezing"}, {"erro-ui-planet.needs-heating"})
  end
  for _, property in ipairs(handled) do
    local value = values[property.name] or property.default_value
    local text = format_value(property, value)
    local alert = alert_name(property, value)
    if alert then add_alert(alert, text) end
    fields[#fields + 1] = {
      name = property_name(property),
      value = text,
      order = rules.reference_order,
      show_in_tooltip = false,
    }
  end

  -- Lines from other mods stay. A new table, because copied planets can share the old one.
  for _, field in ipairs(planet.custom_tooltip_fields or {}) do
    fields[#fields + 1] = field
  end
  planet.custom_tooltip_fields = fields
end

-- Not data.raw.surface: the game ignores "hidden" on those pages and still lists everything.
for _, planet in pairs(data.raw["planet"]) do
  add_lines(planet)
end

for _, property in ipairs(handled) do
  property.hidden = true
end

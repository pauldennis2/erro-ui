-- Works out what the info card says about an entity. Blocks are chosen by what an entity can do, not by
-- its name, so modded entities work too. Only the "main numbers" at the bottom depend on the entity type.
local M = {}

local GREEN, YELLOW, RED = "status_working", "status_yellow", "status_not_working"

-- Any status in neither list is shown in red.
local status_icons = {}
for icon, names in pairs({
  [GREEN] = {
    "working", "normal", "charging", "discharging", "fully_charged", "networks_connected", "armed", "on_the_way",
    "launching_rocket", "preparing_rocket_for_launch", "waiting_to_launch_rocket", "opened_by_circuit_network",
    "thrust_not_required", "waiting_in_orbit", "waiting_at_stop", "computing_navigation",
  },
  [YELLOW] = {
    "ghost", "low_power", "low_temperature", "low_input_fluid", "recharging_after_power_outage", "waiting_for_train",
    "waiting_for_source_items", "waiting_for_more_items", "waiting_for_plants_to_grow", "waiting_for_target_to_be_built",
    "waiting_for_rockets_to_arrive", "waiting_for_upgrade", "turned_off_during_daytime", "not_enough_thrust",
  },
}) do
  for _, name in pairs(names) do
    local status = defines.entity_status[name]
    if status then status_icons[status] = icon end
  end
end

local status_keys = {}
for name, status in pairs(defines.entity_status) do status_keys[status] = "entity-status." .. name:gsub("_", "-") end
-- The only one whose text is not named after it.
if defines.entity_status.waiting_for_rockets_to_arrive then
  status_keys[defines.entity_status.waiting_for_rockets_to_arrive] = "entity-status.waiting-for-rocket-to-arrive"
end

local diode_icons = {
  [defines.entity_status_diode.green] = GREEN,
  [defines.entity_status_diode.yellow] = YELLOW,
  [defines.entity_status_diode.red] = RED,
}

--- Three significant digits with a suffix: 7.5, 761, 76.1k
local function number(value)
  local suffix = ""
  for _, step in ipairs({ { 1e12, "T" }, { 1e9, "G" }, { 1e6, "M" }, { 1e3, "k" } }) do
    if value >= step[1] then
      value, suffix = value / step[1], step[2]
      break
    end
  end
  return string.format(value >= 100 and "%.0f" or "%.3g", value) .. suffix
end

local function percent(ratio)
  return string.format("%.0f%%", ratio * 100)
end

local function bonus_percent(ratio)
  return string.format("%+.4g%%", math.floor(ratio * 1000 + 0.5) / 10)
end

local function status_line(entity, prototype)
  local custom = entity.custom_status
  if custom then return { "", "[img=utility/" .. (diode_icons[custom.diode] or RED) .. "] ", custom.label } end
  local status = entity.status
  if not status or status == defines.entity_status.normal then return end
  -- Walls, tanks and belts always count as working, which says nothing.
  if status == defines.entity_status.working and (prototype.get_max_energy_usage(entity.quality) or 0) <= 0 then
    return
  end
  return { "", "[img=utility/" .. (status_icons[status] or RED) .. "] ", { status_keys[status] } }
end

--- Satisfaction and maximum draw of anything that uses electricity.
local function power_line(entity, prototype)
  local buffer = entity.electric_buffer_size
  if not (buffer and buffer > 0) or entity.type == "accumulator" then return end
  local usage = prototype.get_max_energy_usage(entity.quality) or 0
  if usage <= 0 then return end -- generators and the like
  local watts = 60 * (usage * math.max(0.2, 1 + entity.consumption_bonus) + (entity.electric_drain or 0))
  local satisfaction = math.min(1, entity.energy / buffer)
  -- The game's "Consumes electricity" bolt, or its red power alert when there is not enough.
  local icon = satisfaction < 0.995 and "utility/electricity_icon" or "tooltip-category-electricity"
  return { "", "[img=" .. icon .. "] ", percent(satisfaction), " · ", number(watts) .. "W" }
end

local function health_line(entity)
  local ratio = entity.is_entity_with_health and entity.get_health_ratio()
  if not ratio or ratio >= 1 then return end
  return { "erro-ui.card-health", number(entity.health), number(entity.max_health) }
end

local function bonus_line(speed, productivity, quality)
  local line = { "" }
  local function add(key, value)
    if not value or math.abs(value) < 0.0005 then return end
    if #line > 1 then line[#line + 1] = " · " end
    line[#line + 1] = { "erro-ui.card-" .. key, bonus_percent(value) }
  end
  add("speed", speed)
  add("productivity", productivity)
  add("quality", quality)
  return #line > 1 and line or nil
end

--- Average amount of a product per operation, with productivity.
local function expected(product, productivity)
  local low = product.amount or product.amount_min or 0
  local high = product.amount or product.amount_max or low
  local ignored = math.min(product.ignored_by_productivity or 0, low)
  local extra = product.extra_count_fraction or 0
  local chance = product.independent_probability or 1
  local shared = product.shared_probability
  if shared then chance = chance * (shared.max - shared.min) end
  local average = (low + high) / 2 + extra
  return chance * (average + (average - ignored) * productivity)
end

--- Adds each product to rates["[item=x]"], keeping the order they were first seen in.
local function add_products(rates, products, per_second, productivity)
  for _, product in pairs(products or {}) do
    local tag = "[" .. product.type .. "=" .. product.name .. "]"
    if not rates[tag] then
      rates[tag] = 0
      rates[#rates + 1] = tag
    end
    rates[tag] = rates[tag] + per_second * expected(product, productivity)
  end
end

local function rates_text(rates)
  local parts = {}
  for _, tag in ipairs(rates) do parts[#parts + 1] = tag .. " " .. number(rates[tag]) .. "/s" end
  return #parts > 0 and table.concat(parts, "  ") or nil
end

local function math_line(key, per_second, productivity)
  local text = number(per_second) .. "/s"
  if productivity > 0 then text = text .. " × " .. string.format("%.4g", 1 + productivity) end
  return { key, text }
end

--- What is in a drill's area. The expensive part, so it is done once per hover.
local function scan_resources(entity, prototype)
  local listed, whitelist = {}, entity.mining_drill_filter_mode == "whitelist"
  for i = 1, entity.filter_slot_count do
    local filter = entity.get_filter(i)
    if filter then listed[type(filter) == "table" and filter.name or filter] = true end
  end
  local filtered = next(listed) ~= nil
  local scan = { kinds = {}, amount = 0, yield = 0, time = 0 }
  local categories = prototype.resource_categories or {}
  for _, resource in pairs(entity.surface.find_entities_filtered({ area = entity.mining_area, type = "resource" })) do
    local name, resource_prototype = resource.name, resource.prototype
    if categories[resource_prototype.resource_category]
      and (not filtered or (listed[name] == true) == whitelist) then
      local yield = 1
      if resource_prototype.infinite_resource then
        yield = resource.amount / resource_prototype.normal_resource_amount
        scan.yield = scan.yield + yield
      else
        scan.amount = scan.amount + resource.amount
      end
      -- Tiles take turns, so each one gets the same number of mining operations.
      scan.kinds[name] = (scan.kinds[name] or 0) + yield
      scan.time = scan.time + resource_prototype.mineable_properties.mining_time
      scan.tiles = (scan.tiles or 0) + 1
    end
  end
  return scan
end

local main = {}

main["mining-drill"] = function(entity, prototype, cache, lines)
  cache.scan = cache.scan or scan_resources(entity, prototype)
  local scan = cache.scan
  local productivity = entity.productivity_bonus
  lines.bonus = bonus_line(entity.speed_bonus, productivity, (entity.effects or {}).quality)
  if not scan.tiles then return end

  local cycles = prototype.mining_speed * (1 + entity.speed_bonus) / scan.time
  local rates = {}
  for name, count in pairs(scan.kinds) do
    add_products(rates, prototypes.entity[name].mineable_properties.products, cycles * count, productivity)
  end
  lines.output = rates_text(rates)
  lines.math = math_line("erro-ui.card-mining", cycles * scan.tiles, productivity)

  local detail = { "" }
  if scan.amount > 0 then
    local drain = prototype.resource_drain_rate_percent / 100 * entity.quality.mining_drill_resource_drain_multiplier
    detail[#detail + 1] = { "erro-ui.card-drain", percent(drain) }
    detail[#detail + 1] = " · "
    detail[#detail + 1] = { "erro-ui.card-in-ground", number(scan.amount) }
  end
  if scan.yield > 0 then
    if #detail > 1 then detail[#detail + 1] = " · " end
    detail[#detail + 1] = { "erro-ui.card-yield", percent(scan.yield) }
  end
  lines.detail = detail
end

local function crafting(entity, _, _, lines)
  local recipe = entity.get_recipe()
  local productivity = entity.productivity_bonus
  if recipe then
    productivity = math.min(productivity + recipe.productivity_bonus, recipe.prototype.maximum_productivity)
  end
  lines.bonus = bonus_line(entity.speed_bonus, productivity, (entity.effects or {}).quality)
  if not recipe then return end
  local crafts = entity.crafting_speed / recipe.energy
  local rates = {}
  add_products(rates, recipe.products, crafts, productivity)
  lines.output = rates_text(rates)
  lines.math = math_line("erro-ui.card-crafting", crafts, productivity)
end
main["assembling-machine"] = crafting
main["furnace"] = crafting

main["accumulator"] = function(entity, _, _, lines)
  lines.output = { "erro-ui.card-charge", percent(entity.energy / entity.electric_buffer_size) }
end

main["resource"] = function(entity, prototype, _, lines)
  if prototype.infinite_resource then
    lines.output = { "erro-ui.card-yield", percent(entity.amount / prototype.normal_resource_amount) }
  else
    lines.output = { "erro-ui.card-in-ground", number(entity.amount) }
  end
end

-- Top to bottom.
M.line_names = { "status", "power", "health", "output", "math", "detail", "bonus" }

--- cache is an empty table that lives as long as the entity stays selected.
function M.describe(entity, cache)
  local quality = entity.quality
  local ghost = entity.type == "entity-ghost" or entity.type == "tile-ghost"
  local title = { "", ghost and entity.ghost_localised_name or entity.localised_name }
  if quality and quality.level > 0 then title[#title + 1] = " [quality=" .. quality.name .. "]" end

  local lines = {}
  if ghost then
    lines.status = { "", "[img=utility/status_yellow] ", { "entity-status.ghost" } }
    return title, lines
  end
  local prototype = entity.prototype
  lines.status = status_line(entity, prototype)
  lines.power = power_line(entity, prototype)
  lines.health = health_line(entity)
  local add_main = main[entity.type]
  if add_main then
    add_main(entity, prototype, cache, lines)
  else
    local effects = entity.effects
    if effects and entity.type ~= "beacon" then
      lines.bonus = bonus_line(entity.speed_bonus, entity.productivity_bonus, effects.quality)
    end
  end
  return title, lines
end

return M

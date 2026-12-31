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

local belts = {
  ["transport-belt"] = true, ["underground-belt"] = true, ["splitter"] = true, ["lane-splitter"] = true,
  ["loader"] = true, ["loader-1x1"] = true, ["linked-belt"] = true,
}

local function status_line(entity, prototype)
  local custom = entity.custom_status
  if custom then return { "", "[img=utility/" .. (diode_icons[custom.diode] or RED) .. "] ", custom.label } end
  local status = entity.status
  if belts[entity.type] then
    if not status or status == defines.entity_status.normal then status = defines.entity_status.working end
  elseif not status or status == defines.entity_status.normal then
    return
  elseif status == defines.entity_status.working and (prototype.get_max_energy_usage(entity.quality) or 0) <= 0 then
    -- Walls and tanks always count as working, which says nothing.
    return
  end
  return { "", "[img=utility/" .. (status_icons[status] or RED) .. "] ", { status_keys[status] } }
end

--- " (+50%)", or nothing if there is no bonus.
local function in_brackets(bonus)
  return math.abs(bonus) >= 0.0005 and " (" .. bonus_percent(bonus) .. ")" or ""
end

--- Satisfaction, maximum draw and what modules and beacons do to that draw, for anything electric.
local function power_line(entity, prototype)
  local buffer = entity.electric_buffer_size
  if not (buffer and buffer > 0) or entity.type == "accumulator" or entity.type == "burner-generator" then return end
  local usage
  if entity.type == "electric-energy-interface" then
    usage = entity.power_usage
  else
    usage = prototype.get_max_energy_usage(entity.quality) or 0
  end
  if usage <= 0 then return end -- generators and the like
  local bonus = entity.consumption_bonus
  local watts = 60 * (usage * (1 + bonus) + (entity.electric_drain or 0))
  local satisfaction = math.min(1, entity.energy / buffer)
  -- The game's "Consumes electricity" bolt, or its red power alert when there is not enough.
  local icon = satisfaction < 0.995 and "utility/electricity_icon" or "tooltip-category-electricity"
  return { "", "[img=" .. icon .. "] ", percent(satisfaction), " · ", number(watts) .. "W" .. in_brackets(bonus) }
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

-- ─── Contents ────────────────────────────────────────────────────────────────

local MAX_ITEMS = 12

local item_inventories = {
  ["container"] = defines.inventory.chest,
  ["logistic-container"] = defines.inventory.chest,
  ["infinity-container"] = defines.inventory.chest,
  ["temporary-container"] = defines.inventory.chest,
  ["linked-container"] = defines.inventory.linked_container_main,
  ["proxy-container"] = defines.inventory.proxy_main,
  ["cargo-landing-pad"] = defines.inventory.cargo_landing_pad_main,
  ["space-platform-hub"] = defines.inventory.hub_main,
  ["cargo-wagon"] = defines.inventory.cargo_wagon,
  ["car"] = defines.inventory.car_trunk,
  ["spider-vehicle"] = defines.inventory.spider_trunk,
  ["character-corpse"] = defines.inventory.character_corpse,
}

local fluid_holders = {
  ["storage-tank"] = true, ["fluid-wagon"] = true, ["pipe"] = true, ["pipe-to-ground"] = true,
  ["infinity-pipe"] = true, ["pump"] = true, ["offshore-pump"] = true, ["valve"] = true,
}

local function item_tag(name, quality)
  if quality and quality ~= "normal" then return "[item=" .. name .. ",quality=" .. quality .. "]" end
  return "[item=" .. name .. "]"
end

--- Icons and counts of everything in some inventories or belt lanes, most first.
local function items_text(holders)
  local items, by_key = {}, {}
  for _, holder in ipairs(holders) do
    for _, item in pairs(holder.get_contents()) do
      local key = item.name .. "/" .. item.quality
      if by_key[key] then
        by_key[key].count = by_key[key].count + item.count
      else
        by_key[key] = item
        items[#items + 1] = item
      end
    end
  end
  if #items == 0 then return { "erro-ui.card-empty" } end
  table.sort(items, function(a, b)
    if a.count ~= b.count then return a.count > b.count end
    if a.name ~= b.name then return a.name < b.name end
    return a.quality < b.quality
  end)
  local parts = {}
  for i = 1, math.min(MAX_ITEMS, #items) do
    parts[i] = item_tag(items[i].name, items[i].quality) .. " " .. number(items[i].count)
  end
  local text = table.concat(parts, "  ")
  if #items > MAX_ITEMS then return { "", text, "  ", { "erro-ui.card-more", #items - MAX_ITEMS } } end
  return text
end

--- Slots in use, then what is in them.
local function container_text(inventory)
  local size = #inventory
  local used = size - inventory.count_empty_stacks(true, true)
  local slots = { "erro-ui.card-slots", used, size }
  if used == 0 then return slots end
  return { "", slots, "\n", items_text({ inventory }) }
end

local function lanes_of(belt)
  local lanes = {}
  for i = 1, belt.get_max_transport_line_index() do lanes[i] = belt.get_transport_line(i) end
  return lanes
end

local function fluids_text(entity)
  local parts = {}
  for i = 1, entity.fluids_count do
    local fluid = entity.get_fluid(i)
    if fluid then
      parts[#parts + 1] = "[fluid=" .. fluid.name .. "] " .. number(fluid.amount) .. " / "
        .. number(entity.get_fluid_capacity(i))
    end
  end
  return #parts > 0 and table.concat(parts, "  ") or { "erro-ui.card-empty" }
end

-- ─── Effects ─────────────────────────────────────────────────────────────────

local beacon_receivers = {
  ["assembling-machine"] = true, ["furnace"] = true, ["rocket-silo"] = true, ["lab"] = true, ["mining-drill"] = true,
}

--- How many beacons of each kind affect a machine.
local function beacons_line(entity)
  -- Nil for machines that beacons cannot affect, such as burner mining drills.
  local beacons = entity.get_beacons()
  if not (beacons and beacons[1]) then return end
  local counts, names = {}, {}
  for _, beacon in pairs(beacons) do
    local name = beacon.name
    if not counts[name] then
      counts[name] = 0
      names[#names + 1] = name
    end
    counts[name] = counts[name] + 1
  end
  table.sort(names)
  local parts = {}
  for i, name in ipairs(names) do parts[i] = "[entity=" .. name .. "] " .. counts[name] end
  return { "erro-ui.card-beacons", table.concat(parts, "  ") }
end

--- Stats that other mods attach to a building, such as Rigor.
local function extra_line(entity)
  local result
  for _, field in pairs(entity.get_tooltip_fields()) do
    local text = { "", field.name, " ", field.value }
    result = result and { "", result, "\n", text } or text
  end
  return result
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
  local scan = { kinds = {}, resources = {}, time = 0 }
  local categories = prototype.resource_categories or {}
  for _, resource in pairs(entity.surface.find_entities_filtered({ area = entity.mining_area, type = "resource" })) do
    local name, resource_prototype = resource.name, resource.prototype
    if categories[resource_prototype.resource_category]
      and (not filtered or (listed[name] == true) == whitelist) then
      local yield = 1
      if resource_prototype.infinite_resource then
        yield = resource.amount / resource_prototype.normal_resource_amount
      else
        scan.finite = true
      end
      -- Ore left in the ground, or the total yield of an infinite resource.
      scan.resources[name] = (scan.resources[name] or 0)
        + (resource_prototype.infinite_resource and yield or resource.amount)
      -- Tiles take turns, so each one gets the same number of mining operations.
      scan.kinds[name] = (scan.kinds[name] or 0) + yield
      scan.time = scan.time + resource_prototype.mineable_properties.mining_time
      scan.tiles = (scan.tiles or 0) + 1
    end
  end
  return scan
end

local function resources_text(resources)
  local names, parts = {}, {}
  for name in pairs(resources) do names[#names + 1] = name end
  table.sort(names, function(a, b)
    if resources[a] ~= resources[b] then return resources[a] > resources[b] end
    return a < b
  end)
  for i, name in ipairs(names) do
    local infinite = prototypes.entity[name].infinite_resource
    parts[i] = "[entity=" .. name .. "] " .. (infinite and percent or number)(resources[name])
  end
  return { "", { "description.expected-resources" }, "\n", table.concat(parts, "  ") }
end

--- The three figures at the top of the game's electric network window.
local function grid_text(network)
  local flow = network.flow_last_tick
  local function line(key, used, total, unit)
    local ratio = total > 0 and " (" .. percent(used / total) .. ")" or ""
    return { "", { "gui-electric-network." .. key }, " ", number(used) .. unit .. " / " .. number(total) .. unit .. ratio }
  end
  local demand, supply = flow.maximum_consumption * 60, flow.maximum_production * 60
  local icon = GREEN
  if demand > 0 and flow.consumption_satisfaction < 0.995 then
    icon = flow.consumption_satisfaction < 0.5 and RED or YELLOW
  end
  local text = { "", "[img=utility/" .. icon .. "] ",
    line("satisfaction", demand * flow.consumption_satisfaction, demand, "W"), "\n",
    line("production", supply * flow.production_satisfaction, supply, "W") }
  if flow.accumulator_capacity > 0 then
    text[#text + 1] = "\n"
    text[#text + 1] = line("accumulator-charge", flow.accumulator_energy, flow.accumulator_capacity, "J")
  end
  return text
end

local main = {}

local function show_grid(entity, _, _, lines)
  local network = entity.electric_network
  if network then lines.contents = grid_text(network.parent_network) end
end
for _, name in pairs({
  "electric-pole", "solar-panel", "electric-energy-interface", "lightning-attractor", "burner-generator",
  "fusion-generator",
}) do main[name] = show_grid end

--- What it makes now out of the most it can make, then the network. The other types that make
--- electricity do not tell mods their current output.
main["generator"] = function(entity, prototype, cache, lines)
  lines.output = { "erro-ui.card-making", number(entity.energy_generated_last_tick * 60) .. "W",
    number(prototype.get_max_energy_production(entity.quality) * 60) .. "W" }
  show_grid(entity, prototype, cache, lines)
end

--- The network on each side, or just one if the switch joins them.
main["power-switch"] = function(entity, _, _, lines)
  local networks = {}
  for _, id in ipairs({
    defines.wire_connector_id.power_switch_left_copper, defines.wire_connector_id.power_switch_right_copper,
  }) do
    local connector = entity.get_wire_connector(id, false)
    local network = connector and connector.electric_network
    if network then networks[#networks + 1] = network.parent_network end
  end
  if not networks[1] then return end
  lines.contents = grid_text(networks[1])
  if networks[2] and networks[2] ~= networks[1] then
    lines.contents = { "", lines.contents, "\n", grid_text(networks[2]) }
  end
end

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

  if scan.finite then
    local drain = prototype.resource_drain_rate_percent / 100 * entity.quality.mining_drill_resource_drain_multiplier
    lines.detail = { "erro-ui.card-drain", percent(drain) }
  end
  lines.contents = resources_text(scan.resources)
end

main["roboport"] = function(entity, _, _, lines)
  local cell = entity.logistic_cell
  local network = cell and cell.logistic_network
  if network then
    lines.output = { "erro-ui.card-robots",
      "[item=logistic-robot] " .. number(network.available_logistic_robots) .. " / "
        .. number(network.all_logistic_robots),
      "[item=construction-robot] " .. number(network.available_construction_robots) .. " / "
        .. number(network.all_construction_robots) }
  end
  lines.contents = { "erro-ui.card-inside",
    items_text({
      entity.get_inventory(defines.inventory.roboport_robot),
      entity.get_inventory(defines.inventory.roboport_material),
    }) }
end

local function crafting(entity, _, _, lines)
  local recipe = entity.get_recipe()
  local productivity = entity.productivity_bonus
  if recipe then
    productivity = math.min(productivity + recipe.productivity_bonus, recipe.prototype.maximum_productivity)
  end
  lines.math = { "", { "description.crafting-speed" }, " ", number(entity.crafting_speed),
    in_brackets(entity.speed_bonus) }
  lines.bonus = bonus_line(nil, productivity, (entity.effects or {}).quality)
  if not recipe then return end
  local crafts = entity.crafting_speed / recipe.energy
  local rates = {}
  add_products(rates, recipe.products, crafts, productivity)
  lines.output = rates_text(rates)
end
main["assembling-machine"] = crafting
main["furnace"] = crafting

main["accumulator"] = function(entity, prototype, cache, lines)
  show_grid(entity, prototype, cache, lines)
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
M.line_names = { "status", "power", "health", "output", "math", "detail", "contents", "beacons", "bonus", "extra" }

--- cache is an empty table that lives as long as the entity stays selected.
function M.describe(entity, cache)
  local quality = entity.quality
  if entity.type == "item-entity" then
    local stack = entity.stack
    local tag = item_tag(stack.name, stack.quality.name)
    local count = stack.count > 1 and " × " .. number(stack.count) or ""
    return { "", tag .. " ", stack.prototype.localised_name, count }, { status = entity.localised_name }
  end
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
  lines.extra = extra_line(entity)
  if beacon_receivers[entity.type] then lines.beacons = beacons_line(entity) end
  local inventory = item_inventories[entity.type] and entity.get_inventory(item_inventories[entity.type])
  if inventory then
    lines.contents = container_text(inventory)
  elseif belts[entity.type] then
    -- Speed is in tiles per tick, and each of the two lanes holds four items per tile.
    lines.math = { "", { "description.belt-speed" }, " ", number(prototype.belt_speed * 60 * 8) .. "/s" }
    lines.contents = items_text(lanes_of(entity))
  elseif fluid_holders[entity.type] then
    lines.contents = fluids_text(entity)
  end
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

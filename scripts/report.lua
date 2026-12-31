-- Gathers the planet report. Nothing here runs unless a report is being built: it reads what the
-- game already keeps (statistics, network contents) and looks at machines once, one surface at a time.
-- Knows nothing about the GUI.
local config = require("scripts.config")
local model = require("scripts.model")

local M = {}

local settings = config.report

-- Destroyed things that say nothing about how well a planet is defended.
local not_structures = {
  ["character"] = true, ["logistic-robot"] = true, ["construction-robot"] = true, ["combat-robot"] = true,
  ["land-mine"] = true, ["unit"] = true, ["segmented-unit"] = true, ["segment"] = true, ["spider-unit"] = true,
  ["spider-leg"] = true, ["cargo-pod"] = true, ["item-entity"] = true, ["entity-ghost"] = true,
  ["tile-ghost"] = true, ["character-corpse"] = true, ["tree"] = true, ["plant"] = true,
}

local building_rocket = {
  [defines.rocket_silo_status.building_rocket] = true,
  [defines.rocket_silo_status.create_rocket] = true,
}

-- ─── Prototype lookups, built on first use ───────────────────────────────────

local science_packs
local function is_science_pack(name)
  if not science_packs then
    science_packs = {}
    for _, lab in pairs(prototypes.get_entity_filtered({ { filter = "type", type = "lab" } })) do
      for _, input in pairs(lab.lab_inputs or {}) do science_packs[input] = true end
    end
  end
  return science_packs[name]
end

local lab_packs = {}
--- The science packs a kind of lab takes.
local function packs_taken_by(lab)
  local packs = lab_packs[lab.name]
  if not packs then
    packs = lab.prototype.lab_inputs or {}
    lab_packs[lab.name] = packs
  end
  return packs
end

local base_packs = {}
--- Whether a pack comes with the base game, rather than Space Age or a mod.
local function is_base_pack(name)
  if base_packs[name] == nil then
    base_packs[name] = prototypes.get_history(prototypes.item[name].type, name).created == "base"
  end
  return base_packs[name]
end

local recipe_uses = {}
--- The science packs a recipe uses up. Packs that come out again, such as refreshed ones, don't count.
local function packs_used_by(recipe)
  local packs = recipe_uses[recipe.name]
  if not packs then
    packs = {}
    for _, ingredient in pairs(recipe.ingredients) do
      local used = ingredient.type == "item" and is_science_pack(ingredient.name)
      for _, product in pairs(recipe.products) do
        if product.name == ingredient.name then used = false end
      end
      if used then packs[#packs + 1] = ingredient.name end
    end
    recipe_uses[recipe.name] = packs
  end
  return packs
end

local recipe_packs = {}
--- The science pack a recipe makes, or false. Recipes that take the same pack in (such as
--- refreshing spoiled packs) don't count as making it.
local function pack_made_by(recipe)
  local pack = recipe_packs[recipe.name]
  if pack == nil then
    pack = false
    for _, product in pairs(recipe.products) do
      if product.type == "item" and is_science_pack(product.name) then pack = product.name end
    end
    for _, ingredient in pairs(recipe.ingredients) do
      if ingredient.name == pack then pack = false end
    end
    recipe_packs[recipe.name] = pack
  end
  return pack
end

local modules = {}
local function module_info(name)
  local info = modules[name]
  if info == nil then
    local prototype = prototypes.item[name]
    info = prototype and prototype.type == "module" and { category = prototype.category, tier = prototype.tier } or false
    modules[name] = info
  end
  return info
end

-- ─── One surface ─────────────────────────────────────────────────────────────

--- Totals over every quality. Statistics keep each quality separately.
local function flow(statistics, name, category, precision, count)
  local total = 0
  for quality in pairs(prototypes.quality) do
    total = total + statistics.get_flow_count({
      name = { name = name, quality = quality }, category = category, precision_index = precision, count = count,
    })
  end
  return total
end

--- Everything in the surface's robot networks: item name -> count over all qualities.
local function read_networks(force, surface, planet)
  local items = {}
  for _, network in pairs(force.logistic_networks[surface.name] or {}) do
    for _, item in pairs(network.get_contents()) do
      items[item.name] = (items[item.name] or 0) + item.count
      local info = module_info(item.name)
      if info then
        local level = prototypes.quality[item.quality].level
        local best = planet.modules[info.category]
        if not best or info.tier > best.tier or (info.tier == best.tier and level > best.level) then
          planet.modules[info.category] =
            { name = item.name, quality = item.quality, tier = info.tier, level = level, count = item.count }
        elseif best.name == item.name and best.quality == item.quality then
          best.count = best.count + item.count
        end
      end
    end
  end
  return items
end

local function read_science(machine, recipe, planet)
  local pack = pack_made_by(recipe)
  if not pack then return end
  local science = planet.science[pack]
  if not science then
    science = { working = 0, full = 0, machines = 0, rate = 0, reasons = {} }
    planet.science[pack] = science
  end
  science.machines = science.machines + 1
  local status = machine.status
  if status == defines.entity_status.working then
    science.working = science.working + 1
  elseif status == defines.entity_status.full_output then
    science.full = science.full + 1
  elseif status then
    science.reasons[status] = (science.reasons[status] or 0) + 1
  end
end

--- Which packs the labs here take, and which of those they are actually given.
local function read_lab(lab, planet)
  for _, pack in pairs(packs_taken_by(lab)) do planet.labs[pack] = (planet.labs[pack] or 0) + 1 end
  for _, item in pairs(lab.get_inventory(defines.inventory.lab_input).get_contents()) do
    planet.used[item.name] = true
  end
end

--- What a silo is short of: ingredients of its recipe it lacks and the robot network can't bring.
local function read_silo(silo, items, planet)
  local silos = planet.silos
  silos.total = silos.total + 1
  if silo.rocket_silo_status == defines.rocket_silo_status.rocket_ready then
    silos.ready = silos.ready + 1
    return
  end
  if not building_rocket[silo.rocket_silo_status] then
    silos.launching = silos.launching + 1
    return
  end
  local recipe = silo.get_recipe()
  if not recipe then
    silos.no_recipe = silos.no_recipe + 1
    return
  end
  local inventory = silo.get_inventory(defines.inventory.crafter_input)
  local short = false
  for _, ingredient in pairs(recipe.ingredients) do
    local held, available
    if ingredient.type == "fluid" then
      held, available = silo.get_fluid_count(ingredient.name), 0
    else
      held = 0
      for quality in pairs(prototypes.quality) do
        held = held + inventory.get_item_count({ name = ingredient.name, quality = quality })
      end
      available = items[ingredient.name] or 0
    end
    if held < ingredient.amount and available <= settings.part_available then
      silos.missing[ingredient.type .. "/" .. ingredient.name] = true
      short = true
    end
  end
  if short then silos.short = silos.short + 1 else silos.building = silos.building + 1 end
end

local function read_requests(pad, planet)
  local point = pad.get_logistic_point(defines.logistic_member_index.cargo_landing_pad_requester)
  local inventory = pad.get_inventory(defines.inventory.cargo_landing_pad_main)
  if not (point and inventory) then return end
  for _, filter in pairs(point.filters or {}) do
    if filter.name and filter.count > 0 then
      local quality = filter.quality or "normal"
      local have = inventory.get_item_count({ name = filter.name, quality = quality })
      if have < filter.count then
        planet.requests[#planet.requests + 1] =
          { name = filter.name, quality = quality, have = have, want = filter.count }
      end
    end
  end
end

local function read_threat(player, surface, planet)
  local threat = planet.threat
  local statistics = player.force.get_kill_count_statistics(surface)
  for name in pairs(statistics.output_counts) do
    local prototype = prototypes.entity[name]
    if prototype and not not_structures[prototype.type] then
      local lost = flow(statistics, name, "output", defines.flow_precision_index.one_hour, true)
      if lost >= 1 then
        threat.lost = threat.lost + lost
        threat.names[name] = (threat.names[name] or 0) + lost
      end
    end
  end
  for _, by_type in pairs(player.get_alerts({ surface = surface, type = defines.alert_type.entity_under_attack })) do
    for _, alerts in pairs(by_type) do threat.under_attack = threat.under_attack + #alerts end
  end
end

local function scan_surface(player, surface, planet)
  local force = player.force
  local items = read_networks(force, surface, planet)
  local pads = {}
  for _, entity in pairs(surface.find_entities_filtered({
    type = { "assembling-machine", "furnace", "lab", "rocket-silo", "cargo-landing-pad" }, force = force,
  })) do
    local kind = entity.type
    if kind == "cargo-landing-pad" then
      pads[#pads + 1] = entity
    elseif kind == "rocket-silo" then
      read_silo(entity, items, planet)
    elseif kind == "lab" then
      read_lab(entity, planet)
    else
      planet.machines = planet.machines + 1
      if kind == "assembling-machine" then
        local recipe = entity.get_recipe()
        if recipe then
          read_science(entity, recipe, planet)
          for _, pack in pairs(packs_used_by(recipe)) do planet.used[pack] = true end
        end
      end
    end
  end

  for _, pad in pairs(pads) do
    read_requests(pad, planet)
    -- With no roboport in range, the networks above don't include what the pad holds.
    if not pad.logistic_network then
      for _, item in pairs(pad.get_inventory(defines.inventory.cargo_landing_pad_main).get_contents()) do
        items[item.name] = (items[item.name] or 0) + item.count
      end
    end
  end
  for name, count in pairs(items) do
    if is_science_pack(name) then planet.stock[name] = (planet.stock[name] or 0) + count end
  end

  local production = force.get_item_production_statistics(surface)
  for pack, science in pairs(planet.science) do
    science.rate = science.rate + flow(production, pack, "input", defines.flow_precision_index.ten_minutes)
  end
  read_threat(player, surface, planet)
end

-- ─── Whole report ────────────────────────────────────────────────────────────

--- @return table report to pass to M.step until report.done
function M.start()
  local report = { queue = {}, position = 0, planets = {}, tick = game.tick, done = false }
  for _, surface in pairs(game.surfaces) do
    local home = model.home_planet(surface)
    if home then report.queue[#report.queue + 1] = { surface_index = surface.index, home = home } end
  end
  return report
end

--- Reads one more surface.
function M.step(player, report)
  report.position = report.position + 1
  local item = report.queue[report.position]
  if not item then
    report.done = true
    return
  end
  local surface = game.get_surface(item.surface_index)
  if not surface then return end
  local planet = report.planets[item.home]
  if not planet then
    planet = {
      name = item.home, machines = 0, science = {}, stock = {}, modules = {}, requests = {},
      labs = {}, -- pack -> how many labs here take it
      used = {}, -- pack -> true if a lab here holds it or a recipe set here uses it up
      silos = { total = 0, ready = 0, launching = 0, building = 0, short = 0, no_recipe = 0, missing = {} },
      threat = { lost = 0, under_attack = 0, names = {} },
    }
    report.planets[item.home] = planet
  end
  if surface.name == item.home then
    planet.surface_index = surface.index
    planet.evolution = game.forces.enemy.get_evolution_factor(surface)
  end
  scan_surface(player, surface, planet)
end

-- ─── Judging what was found ──────────────────────────────────────────────────

M.OK, M.WARN, M.BAD = 1, 2, 3

--- The planet whose stock of a pack matters: where the packs made on this planet get used.
--- @return string planet name
--- @return boolean needed false if nothing is known to use the pack there
local function destination(report, planet, pack, options)
  local hub = options.ship_to
  if planet.name == hub then return hub, true end
  if planet.used[pack] then return planet.name, true end

  -- Packs for special labs, which are neither on the planet shipped to nor on the home planet.
  local function takes(name)
    local other = report.planets[name]
    return other and other.labs[pack] or 0
  end
  local special = takes(hub) + takes(config.hub_planet) == 0
  if special and takes(planet.name) > 0 then return planet.name, true end

  if is_base_pack(pack) and not options.ship_base_packs then return planet.name, false end

  local best = hub
  if special then
    for name in pairs(report.planets) do
      local more = takes(name) - takes(best)
      if more > 0 or (more == 0 and takes(name) > 0 and name < best) then best = name end
    end
  end
  return best, true
end

--- @param options table { ship_to = planet name, ship_base_packs = boolean }
--- @return table[] science lines, worst first: { pack, state, rate, where, stock, reason?, level }
function M.judge_science(report, planet, options)
  local lines = {}
  for pack, science in pairs(planet.science) do
    local where, needed = destination(report, planet, pack, options)
    local there = report.planets[where]
    local line = { pack = pack, rate = science.rate, where = where, stock = there and there.stock[pack] or 0 }
    -- Whether it stays here instead of being shipped. The planet shipped to is held to the full stock.
    local stays = where == planet.name and where ~= options.ship_to
    local enough = line.stock >= (where == options.ship_to and settings.enough_science or settings.enough_local)
    line.stays = stays
    if science.working > 0 or science.rate >= 1 then
      line.state = "making"
      line.level = (enough or stays) and M.OK or M.WARN
    elseif science.full > 0 then
      -- Packs waiting here while the other planet runs low are not being shipped.
      local stuck = not enough and where ~= planet.name
      line.state = stuck and "not-shipping" or "full"
      line.level = (enough or stays) and M.OK or stuck and M.BAD or M.WARN
    else
      line.state = "stalled"
      line.level = (enough or not needed) and M.WARN or M.BAD
      local most = 0
      for status, count in pairs(science.reasons) do
        if count > most then line.reason, most = status, count end
      end
    end
    lines[#lines + 1] = line
  end
  table.sort(lines, function(a, b)
    if a.level ~= b.level then return a.level > b.level end
    if a.stays ~= b.stays then return b.stays end
    if a.stock ~= b.stock then return a.stock < b.stock end
    return a.pack < b.pack
  end)
  return lines
end

function M.judge_silos(planet)
  local silos = planet.silos
  if silos.short + silos.no_recipe == 0 then return M.OK end
  return silos.ready + silos.launching > 0 and M.WARN or M.BAD
end

--- @return string threat, integer level
function M.judge_threat(planet)
  local lost = planet.threat.lost
  if lost >= settings.threat_high then return "high", M.BAD end
  if lost >= settings.threat_medium then return "medium", M.WARN end
  if lost > 0 or planet.threat.under_attack > 0 then return "low", M.OK end
  return "none", M.OK
end

return M

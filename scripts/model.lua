-- Works out what exists and how it is grouped. Knows nothing about the GUI.
local config = require("scripts.config")

local M = {}

local OTHER = "~other"
-- Built-in types, in display order. A type's key is "type-<kind>"; custom types use "custom-<n>".
local KINDS = { "planet", "station", "shuttle", "factory", "other" }
local KIND_ORDER = {}
for i, kind in ipairs(KINDS) do KIND_ORDER[kind] = i end

--- Lowercase, without rich text tags or surrounding/duplicate whitespace.
local function plain(text)
  text = text:gsub("%[[%w%-]+=[^%]]*%]", " "):gsub("%[/?[%w%-]+%]", " ")
  return (text:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""):lower())
end
M.plain = plain

function M.default_type(entry)
  return "type-" .. entry.kind
end

local function is_factory_floor(name)
  return name:find(config.factory_pattern) ~= nil
end

local function is_never_listed(name)
  for _, pattern in pairs(config.hidden_surface_patterns) do
    if name:find(pattern) then return true end
  end
  return false
end

--- "maraxsis-trench" belongs to "maraxsis". Returns nil for top-level planets.
local function parent_planet(name)
  for pattern, planet in pairs(config.surface_parents) do
    if name:find(pattern) and game.planets[planet] then return planet end
  end
  local parent = name
  while true do
    parent = parent:match("^(.+)%-[^%-]*$")
    if not parent then return nil end
    if game.planets[parent] then return parent end
  end
end

--- The planet a surface is reported under: itself, or the planet a factory floor or hidden
--- sub-surface belongs to. Nil for platforms and surfaces that belong to no planet.
function M.home_planet(surface)
  local name = surface.name
  if surface.platform or is_never_listed(name) then return nil end
  if is_factory_floor(name) then name = name:gsub(config.factory_pattern, "") end
  local planet = game.planets[name]
  if planet and not planet.prototype.hidden then return name end
  return parent_planet(name)
end

--- Every name a player might write for a space location, as { label, planet }, longest first.
function M.build_lookup(translations)
  local planets = {}
  for name in pairs(prototypes.space_location) do
    if not is_factory_floor(name) and not is_never_listed(name) then
      planets[name] = name
      local translated = translations[name] and plain(translations[name])
      if translated and translated ~= "" and not prototypes.space_location[translated] then
        planets[translated] = planets[translated] or name
      end
    end
  end
  local lookup = {}
  for label, planet in pairs(planets) do lookup[#lookup + 1] = { label = label, planet = planet } end
  table.sort(lookup, function(a, b)
    if #a.label ~= #b.label then return #a.label > #b.label end
    return a.label < b.label
  end)
  return lookup
end

local WORD = "[%w\128-\255]"

--- Whether the label appears in the text as separate words, and the text with it blanked out.
local function take_label(text, label)
  local from, found = 1, false
  while true do
    local first, last = text:find(label, from, true)
    if not first then return found, text end
    local starts = first == 1 or not text:sub(first - 1, first - 1):find(WORD)
    if starts and not text:sub(last + 1, last + 1):find(WORD) then
      found = true
      text = text:sub(1, first - 1) .. string.rep("\1", #label) .. text:sub(last + 1)
    end
    from = first + 1
  end
end

--- Every planet whose icon or full name is in a platform's name.
local function planets_in_name(name, lookup)
  local homes, seen = {}, {}
  local function add(location)
    local home = parent_planet(location) or location
    if not seen[home] then
      seen[home] = true
      homes[#homes + 1] = home
    end
  end

  for tag, value in name:gmatch("%[([%w%-]+)=([^%]]+)%]") do
    if tag == "planet" or tag == "space-location" then
      value = value:match("^[^,]+")
    elseif tag == "img" then
      value = value:match("^space%-location[%./](.+)$")
    else
      value = nil
    end
    if value and prototypes.space_location[value] then add(value) end
  end

  -- Longest names first, each blanked out once found, so a name inside a longer one does not count.
  local text = plain(name)
  for _, item in ipairs(lookup) do
    local found
    found, text = take_label(text, item.label)
    if found then add(item.planet) end
  end
  return homes
end

local function platform_status(platform)
  if platform.scheduled_for_deletion > 0 then return { "erro-ui.status-deleting" } end
  local state = platform.state
  local states = defines.space_platform_state
  if state == states.starter_pack_requested or state == states.starter_pack_on_the_way
    or state == states.waiting_for_starter_pack then
    return { "erro-ui.status-starter-pack" }
  end
  local schedule = platform.schedule
  -- Stations are normally paused, so only flag platforms that have somewhere to go.
  local has_route = schedule and #schedule.records > 1
  local paused = platform.paused and has_route and "[img=utility/status_yellow] " or ""
  local location = platform.space_location
  if location then return { "", paused, "[space-location=" .. location.name .. "]" } end
  local record = schedule and schedule.records[schedule.current]
  if record and record.station and prototypes.space_location[record.station] then
    return { "", paused, "→ [space-location=" .. record.station .. "]" }
  end
  return { "", paused, "→" }
end

local function platform_entry(platform, lookup)
  local name = platform.name
  local surface = platform.surface
  local first_word = plain(name):match("^%S+")
  return {
    id = "p" .. platform.index,
    is_platform = true,
    kind = first_word == config.station_prefix and "station" or "shuttle",
    homes = planets_in_name(name, lookup),
    name = name,
    caption = name,
    status = platform_status(platform),
    surface_index = surface and surface.index or nil,
  }
end

local function location_caption(name)
  return { "", "[space-location=" .. name .. "] ", prototypes.space_location[name].localised_name }
end

local function factory_entry(surface)
  local outside = surface.name:gsub(config.factory_pattern, "")
  local entry = {
    id = "s" .. surface.index, kind = "factory", surface_index = surface.index,
    name = surface.name:gsub("%-", " "),
  }
  if game.planets[outside] then
    entry.homes = { parent_planet(outside) or outside }
    entry.caption = { "erro-ui.factory-floor", location_caption(outside) }
  elseif outside == "space" then
    entry.homes = {}
    entry.caption = { "erro-ui.factory-floor-space" }
  else
    entry.homes = { parent_planet(outside) }
    entry.caption = { "erro-ui.factory-floor", outside }
  end
  return entry
end

--- The system a planet is in, or nil. A system only counts if all its planets exist.
local function system_of(planet)
  for _, system in ipairs(config.systems) do
    local member = false
    for _, name in ipairs(system) do
      if not prototypes.space_location[name] then
        member = false
        break
      end
      member = member or name == planet
    end
    if member then return system end
  end
end

local function system_caption(system)
  local icons, names = "", { "" }
  for i, name in ipairs(system) do
    icons = icons .. "[space-location=" .. name .. "]"
    if i > 1 then names[#names + 1] = "/" end
    names[#names + 1] = prototypes.space_location[name].localised_name
  end
  return { "", icons, " ", { "erro-ui.system", names } }
end

--- Every location the player's force can view. entry.homes lists the planets it belongs to.
--- @param lookup table from build_lookup
--- @param show_factories boolean?
function M.entries(player, translations, lookup, show_factories)
  local force = player.force
  local entries = {}

  for _, surface in pairs(game.surfaces) do
    local name = surface.name
    if not surface.platform and not is_never_listed(name) and not force.get_surface_hidden(surface) then
      local planet = surface.planet
      if is_factory_floor(name) then
        if show_factories then entries[#entries + 1] = factory_entry(surface) end
      elseif not planet then
        entries[#entries + 1] = {
          id = "s" .. surface.index, kind = "other", homes = { parent_planet(name) }, name = name,
          caption = surface.localised_name or name, surface_index = surface.index,
        }
      else
        local parent = parent_planet(planet.name)
        if force.is_space_location_unlocked(parent or planet.name) or force.is_space_location_unlocked(planet.name)
          or player.physical_surface_index == surface.index then
          entries[#entries + 1] = {
            id = "s" .. surface.index, kind = "planet", homes = { parent or planet.name },
            is_main = not parent, planet = planet.name, surface_index = surface.index,
            name = (translations[planet.name] or "") .. " " .. planet.name,
            caption = location_caption(planet.name),
          }
        end
      end
    end
  end

  for _, platform in pairs(force.platforms) do
    if platform.valid and not platform.hidden then
      entries[#entries + 1] = platform_entry(platform, lookup)
    end
  end
  return entries
end

--- Groups entries for display.
--- @param state table the player's state: mode, search, translations, types, assigned
--- @return table[] groups each { key, caption, entries, jumps, planet?, custom_id? }; jumps are the group's planet surfaces
--- @return table[] unlisted platforms that cannot be shown by planet
function M.groups(entries, state)
  local translations = state.translations
  local by_type = state.mode == "type"
  local search = plain(state.search)
  local by_key, groups, unlisted = {}, {}, {}

  local function group_for(key, caption, sort)
    local group = by_key[key]
    if not group then
      group = { key = key, caption = caption, sort = sort, entries = {}, jumps = {} }
      by_key[key] = group
      groups[#groups + 1] = group
    end
    return group
  end

  local function planet_sort(name)
    if name == config.hub_planet then return "" end
    return plain(translations[name] or name)
  end

  local function planet_group(planet)
    local system = system_of(planet)
    if system then
      return group_for("system-" .. system[1], system_caption(system), "1" .. planet_sort(system[1]))
    end
    local group = group_for("planet-" .. planet, location_caption(planet), "1" .. planet_sort(planet))
    group.planet = planet
    return group
  end

  if by_type then
    for i, custom in ipairs(state.types) do
      group_for("custom-" .. custom.id, custom.name, string.format("0%04d", i)).custom_id = custom.id
    end
  end

  for _, entry in pairs(entries) do
    local targets = {} -- groups this entry goes in
    if by_type then
      local key = state.assigned[entry.id]
      local group = by_key[key]
      if not group then
        -- Also how a built-in type that has nothing else in it comes to exist.
        local kind = key and key:match("^type%-(.+)$")
        kind = KIND_ORDER[kind] and kind or entry.kind
        group = group_for("type-" .. kind, { "erro-ui.type-" .. kind }, "1" .. KIND_ORDER[kind])
      end
      targets[1] = group
    elseif #entry.homes > 0 then
      local added = {}
      for _, home in ipairs(entry.homes) do
        local group = planet_group(home)
        if not added[group.key] then
          added[group.key] = true
          targets[#targets + 1] = group
        end
      end
      if entry.is_main then
        local jumps = targets[1].jumps
        jumps[#jumps + 1] = { planet = entry.planet, surface_index = entry.surface_index }
      end
    elseif entry.is_platform then
      unlisted[#unlisted + 1] = entry
    else
      targets[1] = group_for(OTHER, { "erro-ui.type-other" }, "2")
    end

    -- Searching for a planet also finds everything that belongs to it or its system.
    local haystack = { plain(entry.name) }
    for _, home in ipairs(entry.homes) do
      for _, planet in ipairs(system_of(home) or { home }) do
        haystack[#haystack + 1] = planet
        haystack[#haystack + 1] = plain(translations[planet] or "")
      end
    end
    if search == "" or table.concat(haystack, "\n"):find(search, 1, true) then
      for _, group in ipairs(targets) do group.entries[#group.entries + 1] = entry end
    end
  end

  local result = {}
  for _, group in pairs(groups) do
    -- Empty custom types stay visible so things can be moved into them.
    if #group.entries > 0 or (group.custom_id and search == "") then result[#result + 1] = group end
  end
  table.sort(result, function(a, b)
    if a.sort ~= b.sort then return a.sort < b.sort end
    return a.key < b.key
  end)

  for _, group in pairs(result) do
    table.sort(group.jumps, function(a, b) return planet_sort(a.planet) < planet_sort(b.planet) end)
    for _, entry in pairs(group.entries) do
      entry.sort = KIND_ORDER[entry.kind] .. (entry.is_main and "0" or "1")
        .. (entry.planet and planet_sort(entry.planet) or plain(entry.name))
    end
    table.sort(group.entries, function(a, b)
      if a.sort ~= b.sort then return a.sort < b.sort end
      return a.id < b.id
    end)
  end
  return result, unlisted
end

return M

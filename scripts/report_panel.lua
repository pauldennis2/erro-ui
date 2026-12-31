-- The planet report window. Building it is spread over ticks, one surface each; on_tick is only
-- registered while that is going on.
local config = require("scripts.config")
local options = require("scripts.options")
local report = require("scripts.report")

local R = {}

local FRAME = "erro_ui_report"
local WIDTHS = { planet = 180, science = 370, silos = 230, threat = 170 }
local COLUMNS = { "planet", "science", "silos", "threat" }

local LEVEL_ICONS = {
  [report.OK] = "[img=utility/status_working]",
  [report.WARN] = "[img=utility/status_yellow]",
  [report.BAD] = "[img=utility/status_not_working]",
}

local status_keys = {}
for name, status in pairs(defines.entity_status) do status_keys[status] = "entity-status." .. name:gsub("_", "-") end

--- Fields: compare (planet that science is shipped to), expanded (planet -> true), report, refs
local function state_of(player)
  storage.reports = storage.reports or {}
  local state = storage.reports[player.index]
  if not state then
    state = { compare = config.hub_planet, expanded = {} }
    storage.reports[player.index] = state
  end
  return state
end

local function amount(value)
  if value >= 1e6 then return string.format("%.1fM", value / 1e6) end
  if value >= 1e4 then return string.format("%.0fk", value / 1e3) end
  if value >= 1e3 then return string.format("%.1fk", value / 1e3) end
  return string.format("%.0f", value)
end

--- Joins localised strings. Nested, because one localised string holds at most 20 parts.
local function join(parts, separator)
  local result = ""
  for i, part in ipairs(parts) do result = i == 1 and part or { "", result, separator, part } end
  return result
end

local function first(list, count, make)
  local parts = {}
  for i = 1, math.min(count, #list) do parts[i] = make(list[i]) end
  if #list > count then parts[#parts + 1] = { "erro-ui-report.more", #list - count } end
  return parts
end

local function planet_name(name)
  return { "", "[space-location=" .. name .. "] ", prototypes.space_location[name].localised_name }
end

local function sorted_keys(map)
  local keys = {}
  for key in pairs(map) do keys[#keys + 1] = key end
  table.sort(keys, function(a, b)
    if map[a] ~= map[b] and type(map[a]) == "number" then return map[a] > map[b] end
    return a < b
  end)
  return keys
end

-- ─── Cells ───────────────────────────────────────────────────────────────────

local function science_line(line)
  local text
  if line.state == "making" then
    text = { "erro-ui-report.making", amount(line.rate) }
  elseif line.state == "stalled" and line.reason then
    text = { "erro-ui-report.stalled-reason", { status_keys[line.reason] } }
  else
    text = { "erro-ui-report." .. line.state }
  end
  return { "", LEVEL_ICONS[line.level], " [item=" .. line.pack .. "] ", text, " · ",
    { "erro-ui-report.stock", amount(line.stock), "[space-location=" .. line.where .. "]" } }
end

local function silo_text(planet)
  local silos = planet.silos
  if silos.total == 0 then return "" end
  local lines = { { "", LEVEL_ICONS[report.judge_silos(planet)], " ",
    { "erro-ui-report.silos-ready", silos.ready, silos.total } } }
  local missing = sorted_keys(silos.missing)
  if #missing > 0 then
    local icons = {}
    for i, key in ipairs(missing) do icons[i] = "[" .. key:gsub("/", "=", 1) .. "]" end
    lines[#lines + 1] = { "erro-ui-report.silos-missing", table.concat(icons, " ") }
  end
  if silos.no_recipe > 0 then lines[#lines + 1] = { "erro-ui-report.silos-no-recipe", silos.no_recipe } end
  return join(lines, "\n")
end

local function threat_text(planet)
  local threat = planet.threat
  local name, level = report.judge_threat(planet)
  local lines = { { "", LEVEL_ICONS[level], " ", { "erro-ui-report.threat-" .. name } } }
  if threat.lost > 0 then lines[#lines + 1] = { "erro-ui-report.lost", amount(threat.lost) } end
  if threat.under_attack > 0 then lines[#lines + 1] = { "erro-ui-report.under-attack" } end
  return join(lines, "\n")
end

local function details(planet, science)
  local lines = {}
  local function add(key, text) lines[#lines + 1] = { "", "[font=default-bold]", { key }, "[/font] ", text } end

  if #science > config.report.science_lines then
    add("erro-ui-report.all-science", { "", "\n", join(first(science, #science, science_line), "\n") })
  end

  table.sort(planet.requests, function(a, b)
    local filled_a, filled_b = a.have / a.want, b.have / b.want
    if filled_a ~= filled_b then return filled_a < filled_b end
    if a.name ~= b.name then return a.name < b.name end
    return a.quality < b.quality
  end)
  add("erro-ui-report.requests", #planet.requests == 0 and { "erro-ui-report.none" }
    or join(first(planet.requests, config.report.request_lines, function(request)
      return "[item=" .. request.name .. ",quality=" .. request.quality .. "] "
        .. amount(request.have) .. "/" .. amount(request.want)
    end), "   "))

  local modules = {}
  for _, category in ipairs(sorted_keys(planet.modules)) do
    local best = planet.modules[category]
    modules[#modules + 1] = "[item=" .. best.name .. ",quality=" .. best.quality .. "] " .. amount(best.count)
  end
  add("erro-ui-report.modules", #modules == 0 and { "erro-ui-report.none" } or table.concat(modules, "   "))

  if planet.threat.lost > 0 then
    local names = planet.threat.names
    add("erro-ui-report.losses", join(first(sorted_keys(names), 6, function(name)
      return "[entity=" .. name .. "] " .. amount(names[name])
    end), "   "))
  end
  add("erro-ui-report.size", { "erro-ui-report.machines", amount(planet.machines) })
  add("erro-ui-report.evolution", string.format("%.0f%%", 100 * (planet.evolution or 0)))
  return join(lines, "\n")
end

-- ─── Window ──────────────────────────────────────────────────────────────────

local function cell(parent, column, caption)
  local label = parent.add({ type = "label", caption = caption })
  label.style.width = WIDTHS[column]
  label.style.single_line = false
  return label
end

local function add_row(list, state, row)
  local frame = list.add({ type = "frame", direction = "vertical" })
  frame.style.horizontally_stretchable = true
  frame.style.top_padding, frame.style.bottom_padding = 4, 4
  local line = frame.add({ type = "flow", direction = "horizontal" })
  line.style.vertical_align = "center"
  local planet = row.planet
  local expanded = state.expanded[planet.name]
  local toggle = line.add({
    type = "button", style = "list_box_item",
    caption = { "", expanded and "▼ " or "▶ ", planet_name(planet.name) },
    elem_tooltip = { type = "space-location", name = planet.name },
    tags = { erro_ui = "report_details", planet = planet.name },
  })
  toggle.style.width = WIDTHS.planet
  toggle.style.font = "default-bold"
  cell(line, "science", join(first(row.science, config.report.science_lines, science_line), "\n"))
  cell(line, "silos", silo_text(planet))
  cell(line, "threat", threat_text(planet))
  line.add({
    type = "sprite-button", style = "mini_button_aligned_to_text_vertically_when_centered", sprite = "utility/map",
    tooltip = { "erro-ui.go-to-surface", prototypes.space_location[planet.name].localised_name },
    tags = { erro_ui = "go", surface_index = planet.surface_index }, enabled = planet.surface_index ~= nil,
  })
  if expanded then
    local label = frame.add({ type = "label", caption = details(planet, row.science) })
    label.style.single_line = false
    label.style.left_padding = 24
    label.style.maximal_width = 900
  end
end

--- Planets with something built, worst first.
local function rows_of(player)
  local state = state_of(player)
  local shipping = {
    ship_to = state.compare,
    ship_base_packs = options.ships_base_packs(player),
  }
  local rows = {}
  for _, planet in pairs(state.report.planets) do
    if planet.machines + planet.silos.total + #planet.requests + planet.threat.lost > 0 then
      local science = report.judge_science(state.report, planet, shipping)
      local _, threat = report.judge_threat(planet)
      rows[#rows + 1] = {
        planet = planet, science = science,
        level = math.max(science[1] and science[1].level or report.OK, report.judge_silos(planet), threat),
      }
    end
  end
  table.sort(rows, function(a, b)
    if a.level ~= b.level then return a.level > b.level end
    return a.planet.name < b.planet.name
  end)
  return rows
end

local function open_window(player)
  local state = state_of(player)
  local refs = state.refs
  return refs and refs.frame.valid and refs or nil
end

local function show_result(player)
  local state, refs = state_of(player), open_window(player)
  if not refs then return end
  refs.list.clear()
  local rows = rows_of(player)
  for _, row in ipairs(rows) do add_row(refs.list, state, row) end
  if #rows == 0 then refs.list.add({ type = "label", caption = { "erro-ui-report.empty" } }) end
  refs.progress.caption = ""
  refs.refresh.enabled = true
end

-- ─── Scanning ────────────────────────────────────────────────────────────────

local function on_tick()
  for index in pairs(storage.scans) do
    local player = game.get_player(index)
    local refs = player and open_window(player)
    if refs then
      local result = state_of(player).report
      report.step(player, result)
      if result.done then
        storage.scans[index] = nil
        show_result(player)
      else
        refs.progress.caption = { "erro-ui-report.scanning", result.position, #result.queue }
      end
    else
      storage.scans[index] = nil
    end
  end
  if not next(storage.scans) then script.on_event(defines.events.on_tick, nil) end
end

local function scan(player)
  local state = state_of(player)
  state.report = report.start()
  open_window(player).refresh.enabled = false
  storage.scans = storage.scans or {}
  storage.scans[player.index] = true
  script.on_event(defines.events.on_tick, on_tick)
end

--- For on_load: carries on with a report that was being built when the game was saved.
function R.resume()
  if storage.scans and next(storage.scans) then script.on_event(defines.events.on_tick, on_tick) end
end

-- ─── Actions ─────────────────────────────────────────────────────────────────

local function compare_choices(player)
  local names = {}
  for name, planet in pairs(game.planets) do
    if planet.surface and not planet.prototype.hidden and player.force.is_space_location_unlocked(name) then
      names[#names + 1] = name
    end
  end
  table.sort(names, function(a, b)
    if (a == config.hub_planet) ~= (b == config.hub_planet) then return a == config.hub_planet end
    return a < b
  end)
  return names
end

function R.close(player)
  local state = state_of(player)
  if state.refs and state.refs.frame.valid then
    state.location = state.refs.frame.location
    state.refs.frame.destroy()
  end
  -- Nothing of the report is kept once it is closed.
  state.refs, state.report = nil, nil
end

function R.open(player)
  local state = state_of(player)
  local frame = player.gui.screen.add({ type = "frame", name = FRAME, direction = "vertical" })
  local title = frame.add({ type = "flow", direction = "horizontal" })
  title.style.horizontal_spacing = 6
  title.drag_target = frame
  title.add({
    type = "label", style = "frame_title", caption = { "erro-ui-report.title" }, ignored_by_interaction = true,
  })
  local handle = title.add({ type = "empty-widget", style = "draggable_space_header", ignored_by_interaction = true })
  handle.style.horizontally_stretchable = true
  handle.style.height = 24
  title.add({
    type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
    tooltip = { "gui.close-instruction" }, tags = { erro_ui = "report_toggle" },
  })

  local controls = frame.add({ type = "flow", direction = "horizontal" })
  controls.style.vertical_align = "center"
  controls.add({ type = "label", caption = { "erro-ui-report.compare" } })
  local choices, captions, selected = compare_choices(player), {}, nil
  for i, name in ipairs(choices) do
    captions[i] = planet_name(name)
    if name == state.compare then selected = i end
  end
  if not selected and choices[1] then state.compare, selected = choices[1], 1 end
  controls.add({
    type = "drop-down", items = captions, selected_index = selected or 0,
    tags = { erro_ui = "report_compare", names = choices },
  })
  local refresh = controls.add({
    type = "button", style = "mini_button_aligned_to_text_vertically_when_centered",
    caption = { "erro-ui-report.refresh" }, tags = { erro_ui = "report_refresh" },
  })
  refresh.style.width = 80
  refresh.style.height = 24
  local progress = controls.add({ type = "label" })
  progress.style.left_padding = 12

  local inner = frame.add({ type = "frame", style = "inside_deep_frame", direction = "vertical" })
  local header = inner.add({ type = "flow", direction = "horizontal" })
  header.style.left_padding = 12
  for _, column in ipairs(COLUMNS) do
    cell(header, column, { "erro-ui-report.column-" .. column }).style.font = "default-bold"
  end
  local list = inner.add({
    type = "scroll-pane", style = "naked_scroll_pane",
    horizontal_scroll_policy = "never", vertical_scroll_policy = "auto-and-reserve-space",
  })
  list.style.maximal_height = math.max(300, player.display_resolution.height / player.display_scale - 260)
  list.style.minimal_width = 1010

  state.refs = { frame = frame, list = list, progress = progress, refresh = refresh }
  if state.location then frame.location = state.location else frame.auto_center = true end
  player.opened = frame
  scan(player)
end

function R.toggle(player)
  if open_window(player) then R.close(player) else R.open(player) end
end

function R.refresh(player)
  if open_window(player) then scan(player) end
end

function R.toggle_details(player, name)
  local state = state_of(player)
  if not (state.report and state.report.done) then return end
  state.expanded[name] = not state.expanded[name] or nil
  show_result(player)
end

function R.compare(player, name)
  local state = state_of(player)
  state.compare = name
  if state.report and state.report.done then show_result(player) end
end

function R.on_gui_closed(player, event)
  if event.element and event.element.valid and event.element.name == FRAME then R.close(player) end
end

function R.forget(player_index)
  if storage.reports then storage.reports[player_index] = nil end
  if storage.scans then storage.scans[player_index] = nil end
end

return R

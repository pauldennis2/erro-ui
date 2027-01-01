local config = require("scripts.config")
local model = require("scripts.model")
local options = require("scripts.options")
local panel = require("scripts.panel")
local card = require("scripts.card")
local report_panel = require("scripts.report_panel")

-- Planet names in the player's language, so "Station <planet>" can be matched to a planet and searched.
local function request_translations(player)
  if not player.connected then return end
  local state = panel.state(player)
  state.pending = {}
  state.lookup = nil
  local names, strings = {}, {}
  for name, prototype in pairs(prototypes.space_location) do
    names[#names + 1] = name
    strings[#strings + 1] = prototype.localised_name
  end
  local ids = player.request_translations(strings)
  for i, id in pairs(ids or {}) do state.pending[id] = names[i] end
end

local function setup()
  storage.players = storage.players or {}
  storage.open = storage.open or {} -- player index -> true while the panel is showing
  for _, player in pairs(game.players) do
    panel.upgrade_state(player)
    request_translations(player)
    panel.reset(player)
    card.reset(player)
    report_panel.close(player)
  end
end

script.on_init(setup)
script.on_configuration_changed(setup)
script.on_load(report_panel.resume)

local function with_player(handler)
  return function(event)
    local player = game.get_player(event.player_index)
    if player then handler(player, event) end
  end
end

script.on_event({ defines.events.on_player_joined_game, defines.events.on_player_locale_changed },
  with_player(function(player)
    request_translations(player)
    panel.sync(player)
  end))

script.on_event(defines.events.on_string_translated, with_player(function(player, event)
  local state = panel.state(player)
  local name = state.pending[event.id]
  if not name then return end
  state.pending[event.id] = nil
  if event.translated then state.translations[name] = event.result end
  if not next(state.pending) then
    state.lookup = nil
    panel.refresh(player)
  end
end))

script.on_event(defines.events.on_player_removed, function(event)
  storage.players[event.player_index] = nil
  storage.open[event.player_index] = nil
  card.forget(event.player_index)
  report_panel.forget(event.player_index)
end)

script.on_event({
  defines.events.on_player_controller_changed,
  defines.events.on_player_changed_surface,
  defines.events.on_player_changed_force,
}, with_player(panel.sync))

script.on_event({
  defines.events.on_player_display_resolution_changed,
  defines.events.on_player_display_scale_changed,
}, with_player(function(player)
  panel.fit_to_screen(player)
  card.fit_to_screen(player)
end))

script.on_event(defines.events.on_surface_deleted, function(event)
  for _, state in pairs(storage.players) do
    state.views[event.surface_index] = nil
    state.assigned["s" .. event.surface_index] = nil
  end
end)

-- Catches everything else (renames, schedules, arrivals, new surfaces) with a single cheap check.
-- Does nothing unless someone has the panel open.
script.on_nth_tick(config.refresh_ticks, function()
  for index in pairs(storage.open) do
    local player = game.get_player(index)
    if player and player.connected then panel.refresh(player) end
  end
end)

local function default_position(player, surface)
  if player.physical_surface_index == surface.index then return player.physical_position end
  if surface.platform then
    local hub = surface.platform.hub
    return hub and hub.position or { 0, 0 }
  end
  local pad = surface.find_entities_filtered({ type = "cargo-landing-pad", force = player.force, limit = 1 })[1]
  return pad and pad.position or player.force.get_spawn_position(surface)
end

local actions = {}

function actions.go(player, tags)
  local surface = tags.surface_index and game.get_surface(tags.surface_index)
  if not surface or surface.index == player.surface_index then return end
  local views = panel.state(player).views
  views[player.surface_index] = { position = player.position, zoom = player.zoom }
  local view = views[surface.index]
  player.set_controller({
    type = defines.controllers.remote,
    surface = surface,
    position = view and view.position or default_position(player, surface),
  })
  if view then player.zoom = view.zoom end
  panel.sync(player)
end

local function find_type(state, id)
  for i, custom in pairs(state.types) do
    if custom.id == id then return custom, i end
  end
end

--- Moves everything picked up into a type.
local function drop_held(player, key)
  local state = panel.state(player)
  for _, entry in pairs(panel.entries(player)) do
    if state.held[entry.id] then
      state.assigned[entry.id] = key ~= model.default_type(entry) and key or nil
    end
  end
  state.held = {}
  state.collapsed[key] = nil -- show where they went
  panel.refresh(player, true)
end

function actions.row(player, tags, event)
  local state = panel.state(player)
  if state.mode == "type" and event.button == defines.mouse_button_type.right then
    state.held[tags.id] = not state.held[tags.id] or nil
    panel.show_held(player)
  elseif next(state.held) then
    drop_held(player, tags.key)
  else
    actions.go(player, tags)
  end
end

function actions.group(player, tags)
  local state = panel.state(player)
  if next(state.held) then return drop_held(player, tags.key) end
  if state.search ~= "" then return end -- a search always shows its matches
  state.collapsed[tags.key] = not state.collapsed[tags.key] or nil
  panel.refresh(player, true)
end

function actions.cancel_move(player)
  panel.state(player).held = {}
  panel.show_held(player)
end

--- Applies the name being typed, if any.
local function finish_rename(state)
  local custom = state.editing and find_type(state, state.editing)
  if custom and state.edit_text:find("%S") then custom.name = state.edit_text end
  state.editing = nil
end

function actions.new_type(player)
  local state = panel.state(player)
  finish_rename(state)
  local id = state.next_type_id
  state.next_type_id = id + 1
  -- Plain text, not a localised string: it is the starting point for what the player types.
  state.types[#state.types + 1] = { id = id, name = "Type " .. id }
  if state.search ~= "" then
    state.search = ""
    state.refs.search.text = ""
  end
  actions.rename_type(player, { id = id })
  state.refs.list.scroll_to_top()
end

function actions.rename_type(player, tags)
  local state = panel.state(player)
  finish_rename(state)
  local custom = find_type(state, tags.id)
  if not custom then return end
  state.editing = custom.id
  state.edit_text = custom.name
  panel.refresh(player, true)
end

function actions.edit_type(player, _, event)
  panel.state(player).edit_text = event.text
end

function actions.save_type(player)
  finish_rename(panel.state(player))
  panel.refresh(player, true)
end

--- Whatever was in the type goes back to its default type.
function actions.delete_type(player, tags)
  local state = panel.state(player)
  local custom, position = find_type(state, tags.id)
  if not custom then return end
  local key = "custom-" .. custom.id
  table.remove(state.types, position)
  for id, assigned in pairs(state.assigned) do
    if assigned == key then state.assigned[id] = nil end
  end
  state.collapsed[key] = nil
  if state.editing == custom.id then state.editing = nil end
  panel.refresh(player, true)
end

function actions.show_factories(player, _, event)
  panel.state(player).show_factories = event.element.state
  panel.refresh(player, true)
end

--- Collapses every group in the current view, or expands them if all are collapsed already.
function actions.toggle_all(player)
  local state = panel.state(player)
  local groups = model.groups(panel.entries(player), state)
  local collapse = panel.any_expanded(state, groups) or nil
  for _, group in pairs(groups) do state.collapsed[group.key] = collapse end
  panel.refresh(player, true)
end

function actions.mode(player, tags)
  local state = panel.state(player)
  finish_rename(state)
  state.mode = tags.mode
  state.held = {}
  panel.refresh(player, true)
end

function actions.toggle_grouped(player)
  if not options.grouped_list(player) then
    player.create_local_flying_text({ text = { "erro-ui.off-in-settings" }, create_at_cursor = true })
    return
  end
  local state = panel.state(player)
  state.grouped = not state.grouped
  panel.sync(player)
end

function actions.toggle_card(player)
  card.toggle(player)
end

function actions.report_toggle(player)
  report_panel.toggle(player)
end

function actions.report_refresh(player)
  report_panel.refresh(player)
end

function actions.report_details(player, tags)
  report_panel.toggle_details(player, tags.planet)
end

function actions.report_compare(player, tags, event)
  report_panel.compare(player, tags.names[event.element.selected_index])
end

function actions.search(player, _, event)
  panel.state(player).search = event.text or ""
  panel.refresh(player, true)
end

function actions.refresh(player)
  panel.refresh(player)
end

local function handle_gui(event_names, wanted)
  script.on_event(event_names, with_player(function(player, event)
    local tags = event.element.tags
    local action = tags.erro_ui
    if action and wanted(action) then actions[action](player, tags, event) end
  end))
end

local is_text = { search = true, edit_type = true }
-- Actions of elements that have their own event; a click on those does nothing by itself.
local not_clicks = { search = true, edit_type = true, show_factories = true, report_compare = true }
handle_gui(defines.events.on_gui_click, function(action) return not not_clicks[action] end)
handle_gui(defines.events.on_gui_text_changed, function(action) return is_text[action] end)
handle_gui(defines.events.on_gui_checked_state_changed, function(action) return action == "show_factories" end)
handle_gui(defines.events.on_gui_selection_state_changed, function(action) return action == "report_compare" end)
script.on_event(defines.events.on_gui_closed, with_player(report_panel.on_gui_closed))

script.on_event(defines.events.on_gui_confirmed, with_player(function(player, event)
  if event.element.tags.erro_ui == "edit_type" then actions.save_type(player) end
end))

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  local player = event.player_index and game.get_player(event.player_index)
  if not player then return end
  if event.setting == "erro-ui-info-card" or event.setting:find("^erro%-ui%-card%-") then
    card.setting_changed(player, event.setting)
  elseif event.setting == "erro-ui-grouped-list" then
    panel.state(player).grouped = true
    panel.sync(player)
  end
end)

script.on_event("erro-ui-toggle", with_player(actions.toggle_grouped))

script.on_event(defines.events.on_selected_entity_changed, with_player(card.selection_changed))
script.on_nth_tick(config.card_refresh_ticks, card.refresh_all)
script.on_nth_tick(config.card_delay_ticks, card.show_due)
-- Missing if the mod was updated on disk while the game was running.
if prototypes.custom_input["erro-ui-toggle-card"] then
  script.on_event("erro-ui-toggle-card", with_player(actions.toggle_card))
end
if prototypes.custom_input["erro-ui-report"] then
  script.on_event("erro-ui-report", with_player(actions.report_toggle))
end
script.on_event(defines.events.on_lua_shortcut, with_player(function(player, event)
  if event.prototype_name == "erro-ui-report" then report_panel.toggle(player) end
end))

-- For tests and other mods: run the same action a click would.
remote.add_interface("erro-ui", {
  act = function(player_index, action, tags, event)
    actions[action](game.get_player(player_index), tags or {}, event or {})
  end,
})

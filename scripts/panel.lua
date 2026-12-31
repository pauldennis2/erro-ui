-- Builds and updates the panel. All GUI elements carry tags = { erro_ui = <action>, ... }.
local model = require("scripts.model")
local options = require("scripts.options")

local P = {}

local FRAME = "erro_ui_panel"
local STUB = "erro_ui_stub"
local WIDTH = 340

local function defaults()
  return {
    grouped = true,     -- false: the player asked for the vanilla list
    mode = "planet",
    search = "",
    show_factories = false,
    collapsed = {},     -- group key -> true
    views = {},         -- surface index -> { position, zoom } last looked at
    translations = {},  -- space location name -> name in the player's language
    pending = {},       -- translation request id -> space location name
    types = {},         -- custom types in display order: { id, name }
    next_type_id = 1,
    assigned = {},      -- entry id -> type key, for entries moved out of their default type
    held = {},          -- entry id -> true while picked up to be moved
    -- editing: id of the custom type being renamed; edit_text: what has been typed so far
    -- refs: elements of the open panel; lookup: see P.entries; location: where the panel was dragged to
  }
end

function P.state(player)
  local state = storage.players[player.index]
  if not state then
    state = defaults()
    storage.players[player.index] = state
  end
  return state
end

--- Adds fields introduced since the save was made.
function P.upgrade_state(player)
  local state = P.state(player)
  for key, value in pairs(defaults()) do
    if state[key] == nil then state[key] = value end
  end
end

local function in_remote_view(player)
  return player.controller_type == defines.controllers.remote
end

local function destroy(player, name)
  local frame = player.gui.screen[name]
  if frame then
    P.state(player).location = frame.location
    frame.destroy()
  end
end

--- The name lookup is kept between refreshes; request_translations clears it when names may change.
function P.entries(player)
  local state = P.state(player)
  state.lookup = state.lookup or model.build_lookup(state.translations)
  return model.entries(player, state.translations, state.lookup, state.show_factories)
end

--- Everything that forces a rebuild when it changes. Status is left out: it is updated in place,
--- so a moving shuttle never disturbs scrolling.
local function structure_of(groups)
  local parts = {}
  for _, group in pairs(groups) do
    parts[#parts + 1] = group.key
    for _, jump in pairs(group.jumps) do parts[#parts + 1] = "jump" .. jump.surface_index end
    for _, entry in pairs(group.entries) do
      parts[#parts + 1] = entry.id .. "|" .. entry.name .. "|" .. tostring(entry.surface_index)
    end
  end
  return table.concat(parts, "\n")
end

local function small_button(parent, sprite, tooltip, tags)
  return parent.add({
    type = "sprite-button", style = "mini_button_aligned_to_text_vertically_when_centered",
    sprite = sprite, tooltip = tooltip, tags = tags,
  })
end

--- The game's own planet tooltip, which planet_tooltips.lua shortens.
local function planet_tooltip(planet)
  return planet and { type = "space-location", name = planet } or nil
end

local function add_name_editor(header, state)
  local field = header.add({
    type = "textfield", text = state.edit_text, icon_selector = true, tags = { erro_ui = "edit_type" },
  })
  field.style.horizontally_stretchable = true
  field.style.maximal_width = 0
  field.focus()
  field.select_all()
  header.add({
    type = "sprite-button", style = "item_and_count_select_confirm", sprite = "utility/check_mark",
    tooltip = { "erro-ui.save-name" }, tags = { erro_ui = "save_type" },
  })
end

local function add_group(state, group, collapsed)
  local list, rows = state.refs.list, state.refs.rows
  local header = list.add({ type = "flow", direction = "horizontal" })
  header.style.horizontal_spacing = 0
  header.style.vertical_align = "center"
  if group.custom_id and group.custom_id == state.editing then
    add_name_editor(header, state)
  else
    local toggle = header.add({
      type = "button", style = "list_box_item",
      caption = { "", collapsed and "▶ " or "▼ ", group.caption, " (" .. #group.entries .. ")" },
      elem_tooltip = planet_tooltip(group.planet),
      tags = { erro_ui = "group", key = group.key },
    })
    toggle.style.horizontally_stretchable = true
    toggle.style.horizontally_squashable = true
    toggle.style.font = "default-bold"
    for _, jump in pairs(group.jumps) do
      -- A system has several planets, so its buttons show which is which.
      small_button(header, #group.jumps > 1 and "space-location/" .. jump.planet or "utility/map",
        { "erro-ui.go-to-surface", prototypes.space_location[jump.planet].localised_name },
        { erro_ui = "go", surface_index = jump.surface_index })
    end
    if group.custom_id then
      small_button(header, "utility/rename_icon", { "erro-ui.rename-type" },
        { erro_ui = "rename_type", id = group.custom_id })
      small_button(header, "utility/trash", { "erro-ui.delete-type" },
        { erro_ui = "delete_type", id = group.custom_id })
    end
  end
  if collapsed then return end

  local movable = state.mode == "type"
  for _, entry in pairs(group.entries) do
    local row = list.add({ type = "flow", direction = "horizontal" })
    row.style.horizontal_spacing = 4
    row.style.vertical_align = "center"
    row.style.left_padding = 16
    local button = row.add({
      type = "button", style = "list_box_item", caption = entry.caption,
      -- A platform's name can be cut off in the list, so its tooltip repeats it in full.
      tooltip = not entry.planet and entry.caption or nil,
      elem_tooltip = planet_tooltip(entry.planet),
      -- Rows without a surface yet can still be moved between types.
      tags = { erro_ui = "row", surface_index = entry.surface_index, id = entry.id, key = group.key },
      mouse_button_filter = movable and { "left", "right" } or { "left" },
      enabled = movable or entry.surface_index ~= nil,
    })
    button.style.horizontally_stretchable = true
    button.style.horizontally_squashable = true
    local status
    if entry.status then status = row.add({ type = "label", caption = entry.status }) end
    rows[#rows + 1] = {
      id = entry.id, button = button, status = status, caption = entry.caption, surface_index = entry.surface_index,
    }
  end
end

--- Marks picked-up rows and shows how many there are. Never rebuilds the list.
function P.show_held(player)
  local state = P.state(player)
  local refs = state.refs
  if not (refs and refs.list.valid) then return end
  local count = table_size(state.held)
  refs.held_bar.visible = count > 0
  refs.held_label.caption = { "erro-ui.held", count }
  for _, row in pairs(refs.rows) do
    if row.button.valid then
      row.button.caption = state.held[row.id] and { "", "[img=utility/status_yellow] ", row.caption } or row.caption
    end
  end
end

function P.any_expanded(state, groups)
  for _, group in pairs(groups) do
    if not state.collapsed[group.key] then return true end
  end
  return false
end

local function show_unlisted(refs, unlisted)
  refs.unlisted.visible = #unlisted > 0
  if #unlisted == 0 then return end
  local names = {}
  for _, entry in pairs(unlisted) do names[#names + 1] = entry.name end
  table.sort(names)
  refs.unlisted.caption = { "erro-ui.unlisted", #unlisted }
  refs.unlisted.tooltip = { "", { "erro-ui.unlisted-tooltip" }, "\n", table.concat(names, "\n") }
end

--- Brings an open panel up to date. Rebuilds the list only if its structure changed.
function P.refresh(player, force_rebuild)
  local state = P.state(player)
  local refs = state.refs
  if not (refs and refs.list.valid) then return end

  local entries = P.entries(player)
  local groups, unlisted = model.groups(entries, state)
  local structure = structure_of(groups)

  if force_rebuild or structure ~= refs.structure then
    refs.structure = structure
    refs.rows = {}
    refs.list.clear()
    for _, group in pairs(groups) do
      add_group(state, group, state.search == "" and state.collapsed[group.key] or false)
    end
    if #groups == 0 then
      refs.list.add({ type = "label", caption = { "erro-ui.no-results" } })
    end
    P.show_held(player)
  else
    local by_id = {}
    for _, entry in pairs(entries) do by_id[entry.id] = entry end
    for _, row in pairs(refs.rows) do
      local entry = by_id[row.id]
      if entry and row.status and row.status.valid then row.status.caption = entry.status end
    end
  end

  for _, row in pairs(refs.rows) do
    if row.button.valid then row.button.toggled = row.surface_index == player.surface_index end
  end
  show_unlisted(refs, unlisted)
  refs.toggle_all.caption = P.any_expanded(state, groups) and { "erro-ui.collapse-all" } or { "erro-ui.expand-all" }
  refs.toggle_all.enabled = state.search == "" -- a search always shows its matches
  refs.new_type.visible = state.mode == "type"
  refs.by_planet.toggled = state.mode == "planet"
  refs.by_type.toggled = state.mode == "type"
end

local function place(player, frame)
  frame.location = P.state(player).location or { x = 0, y = math.floor(40 * player.display_scale) }
end

function P.fit_to_screen(player)
  local refs = P.state(player).refs
  if refs and refs.list.valid then
    -- Leave room for the rest of the panel and the shortcut/quick bar.
    refs.list.style.maximal_height = math.max(200, player.display_resolution.height / player.display_scale - 380)
  end
end

local function build(player)
  local state = P.state(player)
  local frame = player.gui.screen.add({ type = "frame", name = FRAME, direction = "vertical" })
  frame.style.width = WIDTH

  local title = frame.add({ type = "flow", direction = "horizontal" })
  title.style.horizontal_spacing = 6
  title.drag_target = frame
  title.add({ type = "label", style = "frame_title", caption = { "erro-ui.title" }, ignored_by_interaction = true })
  local handle = title.add({ type = "empty-widget", style = "draggable_space_header", ignored_by_interaction = true })
  handle.style.horizontally_stretchable = true
  handle.style.height = 24
  title.add({
    type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
    tooltip = { "erro-ui.use-vanilla" }, tags = { erro_ui = "toggle_grouped" },
  })

  local modes = frame.add({ type = "flow", direction = "horizontal" })
  local by_planet = modes.add({
    type = "button", caption = { "erro-ui.by-planet" }, tags = { erro_ui = "mode", mode = "planet" },
  })
  local by_type = modes.add({
    type = "button", caption = { "erro-ui.by-type" }, tags = { erro_ui = "mode", mode = "type" },
  })
  by_planet.style.horizontally_stretchable = true
  by_type.style.horizontally_stretchable = true

  local search_row = frame.add({ type = "flow", direction = "horizontal" })
  search_row.style.vertical_align = "center"
  search_row.add({ type = "sprite", sprite = "utility/search" })
  local search = search_row.add({
    type = "textfield", text = state.search, tooltip = { "erro-ui.search" }, tags = { erro_ui = "search" },
  })
  search.style.horizontally_stretchable = true
  search.style.maximal_width = 0

  local controls = frame.add({ type = "flow", direction = "horizontal" })
  controls.style.vertical_align = "center"
  if script.active_mods["factorissimo-2-notnotmelon"] then
    controls.add({
      type = "checkbox", state = state.show_factories, caption = { "erro-ui.show-factories" },
      tags = { erro_ui = "show_factories" },
    })
  end
  controls.add({ type = "empty-widget" }).style.horizontally_stretchable = true
  local toggle_all = controls.add({
    type = "button", style = "mini_button_aligned_to_text_vertically_when_centered", tags = { erro_ui = "toggle_all" },
  })
  toggle_all.style.width = 96
  toggle_all.style.height = 24
  local new_type = controls.add({
    type = "button", style = "mini_button_aligned_to_text_vertically_when_centered",
    caption = { "erro-ui.new-type" }, tooltip = { "erro-ui.new-type-tooltip" }, tags = { erro_ui = "new_type" },
  })
  new_type.style.width = 90
  new_type.style.height = 24

  local held_bar = frame.add({ type = "flow", direction = "horizontal" })
  held_bar.style.vertical_align = "center"
  local held_label = held_bar.add({ type = "label", style = "bold_label" })
  held_label.style.horizontally_stretchable = true
  held_label.style.single_line = false
  small_button(held_bar, "utility/close", { "erro-ui.cancel-move" }, { erro_ui = "cancel_move" })

  local inner = frame.add({ type = "frame", style = "inside_deep_frame", direction = "vertical" })
  local list = inner.add({
    type = "scroll-pane", style = "naked_scroll_pane",
    horizontal_scroll_policy = "never", vertical_scroll_policy = "auto-and-reserve-space",
  })
  list.style.horizontally_stretchable = true

  local unlisted = frame.add({ type = "label" })
  unlisted.style.font_color = { 0.6, 0.6, 0.6 }

  state.refs = {
    list = list, search = search, by_planet = by_planet, by_type = by_type, new_type = new_type,
    toggle_all = toggle_all,
    held_bar = held_bar, held_label = held_label, unlisted = unlisted, rows = {},
  }
  P.fit_to_screen(player)
  P.refresh(player, true)
  place(player, frame)
end

--- Small button that brings the grouped list back while the vanilla list is showing.
local function build_stub(player)
  local frame = player.gui.screen.add({ type = "frame", name = STUB, style = "invisible_frame" })
  frame.add({
    type = "button", caption = { "erro-ui.use-grouped" }, tooltip = { "erro-ui.use-grouped-tooltip" },
    tags = { erro_ui = "toggle_grouped" },
  })
  -- Just right of the vanilla list, below the remote view title bar.
  local scale = player.display_scale
  frame.location = { x = math.floor(276 * scale), y = math.floor(44 * scale) }
end

--- Makes the panel and the vanilla list match what the player should currently see.
function P.sync(player)
  local state = P.state(player)
  local remote_view = in_remote_view(player)
  local enabled = options.grouped_list(player)
  local show = remote_view and enabled and state.grouped

  -- Only ever hidden while the panel is up, so a save made outside remote view is clean
  -- if this mod is later removed.
  if show then
    player.game_view_settings.show_surface_list = false
    state.hid_vanilla = true
  elseif state.hid_vanilla then
    player.game_view_settings.show_surface_list = true
    state.hid_vanilla = nil
  end

  local screen = player.gui.screen
  if show then
    if screen[STUB] then screen[STUB].destroy() end
    if screen[FRAME] then P.refresh(player) else build(player) end
  else
    destroy(player, FRAME)
    state.refs = nil
    state.held = {}
    state.editing = nil
    local want_stub = remote_view and enabled
    if want_stub and not screen[STUB] then
      build_stub(player)
    elseif not want_stub and screen[STUB] then
      screen[STUB].destroy()
    end
  end
  storage.open[player.index] = show or nil
end

--- Discards the GUI and builds it again, e.g. after a mod update.
function P.reset(player)
  destroy(player, FRAME)
  if player.gui.screen[STUB] then player.gui.screen[STUB].destroy() end
  P.state(player).refs = nil
  P.sync(player)
end

return P

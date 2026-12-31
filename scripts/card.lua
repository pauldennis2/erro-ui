-- The info card: a short summary of the entity under the cursor, in the bottom right corner.
local model = require("scripts.card_model")
local options = require("scripts.options")

local C = {}

local FRAME = "erro_ui_card"
local WIDTH = 256 -- same as the vanilla right-hand column

--- Fields: off (player hid the card with the hotkey), refs (GUI elements), cache (see model.describe), showing
local function state_of(player)
  storage.cards = storage.cards or {}
  local state = storage.cards[player.index]
  if not state then
    state = {}
    storage.cards[player.index] = state
  end
  return state
end

--- Everything on the card lets the mouse through, or covering an entity would deselect it.
local function add(parent, definition)
  definition.ignored_by_interaction = true
  return parent.add(definition)
end

--- An invisible column the height of the screen holds the card, so it sits on the bottom edge
--- whatever its height. The minimap and the rest of the vanilla column grow down from the top.
local function place(player, refs)
  local scale, resolution = player.display_scale, player.display_resolution
  refs.column.style.height = math.floor(resolution.height / scale)
  refs.frame.location = { x = math.floor(resolution.width - WIDTH * scale), y = 0 }
end

local function build(player)
  local old = player.gui.screen[FRAME]
  if old then old.destroy() end
  local frame = add(player.gui.screen, { type = "frame", name = FRAME, style = "invisible_frame" })
  local column = add(frame, { type = "flow", direction = "vertical" })
  column.style.width = WIDTH
  column.style.vertical_align = "bottom"
  column.style.vertical_spacing = 0

  local header = add(column, { type = "frame", style = "tooltip_title_frame_light" })
  local refs = { frame = frame, column = column, lines = {} }
  refs.title = add(header, { type = "label", style = "tooltip_heading_label" })

  local body = add(column, { type = "frame", style = "tooltip_panel_background", direction = "vertical" })
  refs.body = body
  for _, name in ipairs(model.line_names) do
    local label = add(body, { type = "label" })
    label.style.single_line = false
    label.style.maximal_width = WIDTH - 12
    if name == "output" then label.style.font = "default-bold" end
    refs.lines[name] = label
  end
  place(player, refs)
  return refs
end

local function hide(state)
  state.showing = nil
  state.cache = nil
  if state.refs and state.refs.frame.valid then state.refs.frame.visible = false end
end

local function draw(player, state)
  local entity = player.selected
  if state.off or not options.card(player) or not (entity and entity.valid) then return hide(state) end
  if not (state.refs and state.refs.frame.valid) then state.refs = build(player) end
  local refs = state.refs
  state.cache = state.cache or {}
  local title, lines = model.describe(entity, state.cache)
  refs.title.caption = title
  refs.body.visible = next(lines) ~= nil
  for name, label in pairs(refs.lines) do
    label.visible = lines[name] ~= nil
    if lines[name] then label.caption = lines[name] end
  end
  refs.frame.visible = true
  state.showing = true
end

--- The player is pointing at something else.
function C.selection_changed(player)
  local state = state_of(player)
  state.cache = nil
  draw(player, state)
end

--- Updates the numbers on every card that is showing.
function C.refresh_all()
  for index, state in pairs(storage.cards or {}) do
    if state.showing then
      local player = game.get_player(index)
      if player and player.connected then draw(player, state) else hide(state) end
    end
  end
end

--- The setting that turns the card on or off changed. Turning it on also undoes the hotkey.
function C.setting_changed(player)
  local state = state_of(player)
  state.off = nil
  draw(player, state)
end

function C.toggle(player)
  if not options.card(player) then
    player.create_local_flying_text({ text = { "erro-ui.off-in-settings" }, create_at_cursor = true })
    return
  end
  local state = state_of(player)
  state.off = not state.off or nil
  draw(player, state)
  player.create_local_flying_text({
    text = { state.off and "erro-ui.card-off" or "erro-ui.card-on" }, create_at_cursor = true,
  })
end

function C.fit_to_screen(player)
  local refs = state_of(player).refs
  if refs and refs.frame.valid then place(player, refs) end
end

--- Discards the GUI; it is built again when next needed. Used after a mod update.
function C.reset(player)
  local state = state_of(player)
  hide(state)
  state.refs = nil
  local frame = player.gui.screen[FRAME]
  if frame then frame.destroy() end
end

function C.forget(player_index)
  if storage.cards then storage.cards[player_index] = nil end
end

return C

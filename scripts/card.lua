-- The info card: a short summary of the entity under the cursor, on the right edge of the screen.
local config = require("scripts.config")
local model = require("scripts.card_model")
local options = require("scripts.options")

local C = {}

local FRAME = "erro_ui_card"
-- Changes when an update adds lines, so that cards built before it are replaced.
local LAYOUT = table.concat(model.line_names, " ")
local WIDTH = 256 -- same as the vanilla right-hand column

--- Fields: off (player hid the card with the hotkey), refs (GUI elements), cache (see model.describe), showing
--- storage.card_due: player index -> tick at which a delayed card appears; nil when there are none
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

--- Where the game's pin list ends, before UI scale. Nil in remote view, where the surface list takes up an
--- unknown amount of the column.
local function below_pins(player)
  if player.controller_type == defines.controllers.remote then return end
  local sizes = config.right_column
  local y = sizes.below_minimap + options.card_offset(player)
  if player.minimap_enabled then y = y + sizes.minimap end
  local pins = #player.get_pins()
  if pins > 0 then y = y + sizes.pins_border + sizes.pin * math.min(pins, sizes.most_pins) end
  return math.max(0, y)
end

--- An invisible column holds the card. It reaches from the top of the screen, or from below the pins, to the
--- bottom edge, and the card sits at the end of it that matches the setting.
local function place(player, refs)
  local scale, resolution = player.display_scale, player.display_resolution
  local height = resolution.height / scale
  local top = options.card_under_pins(player) and below_pins(player)
  if top and height - top < config.right_column.least_room then top = nil end
  refs.column.style.vertical_align = top and "top" or "bottom"
  top = top or 0
  refs.column.style.height = math.floor(height - top)
  refs.frame.location = { x = math.floor(resolution.width - WIDTH * scale), y = math.floor(top * scale) }
end

local function build(player)
  local old = player.gui.screen[FRAME]
  if old then old.destroy() end
  local frame = add(player.gui.screen, { type = "frame", name = FRAME, style = "invisible_frame" })
  local column = add(frame, { type = "flow", direction = "vertical" })
  column.style.width = WIDTH
  column.style.vertical_spacing = 0

  local header = add(column, { type = "frame", style = "tooltip_title_frame_light" })
  local refs = { frame = frame, column = column, lines = {}, layout = LAYOUT }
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
  return refs
end

--- Stops waiting to show a player's card.
local function cancel_delay(player_index)
  local due = storage.card_due
  if not due then return end
  due[player_index] = nil
  if not next(due) then storage.card_due = nil end
end

local function hide(state)
  state.showing = nil
  state.cache = nil
  if state.refs and state.refs.frame.valid then state.refs.frame.visible = false end
end

local function draw(player, state)
  local entity = player.selected
  if state.off or not options.card(player) or not (entity and entity.valid) then return hide(state) end
  if not (state.refs and state.refs.frame.valid and state.refs.layout == LAYOUT) then state.refs = build(player) end
  local refs = state.refs
  state.cache = state.cache or {}
  local title, lines = model.describe(entity, state.cache)
  refs.title.caption = title
  refs.body.visible = next(lines) ~= nil
  for name, label in pairs(refs.lines) do
    label.visible = lines[name] ~= nil
    if lines[name] then label.caption = lines[name] end
  end
  -- Pins can change without an event, so look again each time the card appears.
  if not state.showing then place(player, refs) end
  refs.frame.visible = true
  state.showing = true
end

--- The player is pointing at something else.
function C.selection_changed(player)
  local state = state_of(player)
  state.cache = nil
  cancel_delay(player.index)
  local delay = options.card_delay(player)
  if delay == 0 or state.off or not player.selected or not options.card(player) then return draw(player, state) end
  hide(state)
  storage.card_due = storage.card_due or {}
  storage.card_due[player.index] = game.tick + delay
end

--- Shows the delayed cards that are due. Nearly always has nothing to do.
function C.show_due()
  if not storage.card_due then return end
  local ready = {}
  for index, tick in pairs(storage.card_due) do
    if game.tick >= tick then ready[#ready + 1] = index end
  end
  for _, index in ipairs(ready) do
    cancel_delay(index)
    local player = game.get_player(index)
    if player and player.connected then draw(player, state_of(player)) end
  end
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

--- One of the card's settings changed. Turning it on also undoes the hotkey.
function C.setting_changed(player, name)
  local state = state_of(player)
  if name == "erro-ui-info-card" then state.off = nil end
  hide(state)
  C.selection_changed(player)
end

function C.toggle(player)
  if not options.card(player) then
    player.create_local_flying_text({ text = { "erro-ui.off-in-settings" }, create_at_cursor = true })
    return
  end
  local state = state_of(player)
  state.off = not state.off or nil
  cancel_delay(player.index)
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
  cancel_delay(player.index)
  hide(state)
  state.refs = nil
  local frame = player.gui.screen[FRAME]
  if frame then frame.destroy() end
end

function C.forget(player_index)
  cancel_delay(player_index)
  if storage.cards then storage.cards[player_index] = nil end
end

return C

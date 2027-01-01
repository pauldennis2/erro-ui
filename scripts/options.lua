-- The player's mod settings.
local O = {}

--- The value of a per-player setting. A missing setting means the mod was updated on disk while the
--- game was running; its default applies until the restart.
local function value_of(player, name, default)
  local setting = settings.get_player_settings(player)[name]
  if not setting then return default end
  return setting.value
end

function O.card(player) return value_of(player, "erro-ui-info-card", true) end
function O.card_under_pins(player) return value_of(player, "erro-ui-card-position", "bottom-right") == "under-pins" end
function O.card_offset(player) return value_of(player, "erro-ui-card-offset", 0) end
--- In ticks.
function O.card_delay(player) return math.floor(value_of(player, "erro-ui-card-delay", 0) * 60 + 0.5) end
function O.grouped_list(player) return value_of(player, "erro-ui-grouped-list", true) end
function O.ships_base_packs(player) return value_of(player, "erro-ui-ship-base-packs", false) end

return O

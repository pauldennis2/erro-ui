-- The player's mod settings.
local O = {}

--- Whether a per-player setting is on. A missing setting means the mod was updated on disk while the
--- game was running; its default applies until the restart.
function O.is_on(player, name, default)
  local setting = settings.get_player_settings(player)[name]
  if not setting then return default end
  return setting.value
end

function O.card(player) return O.is_on(player, "erro-ui-info-card", true) end
function O.grouped_list(player) return O.is_on(player, "erro-ui-grouped-list", true) end
function O.ships_base_packs(player) return O.is_on(player, "erro-ui-ship-base-packs", false) end

return O

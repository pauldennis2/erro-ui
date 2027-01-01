data:extend({
  {
    -- Changes prototypes, so it can only take effect when the game starts.
    type = "bool-setting",
    name = "erro-ui-planet-tooltips",
    setting_type = "startup",
    default_value = true,
  },
  {
    type = "bool-setting",
    name = "erro-ui-info-card",
    setting_type = "runtime-per-user",
    default_value = true,
    order = "a",
  },
  {
    type = "bool-setting",
    name = "erro-ui-grouped-list",
    setting_type = "runtime-per-user",
    default_value = true,
    order = "b",
  },
  {
    type = "string-setting",
    name = "erro-ui-card-position",
    setting_type = "runtime-per-user",
    default_value = "bottom-right",
    allowed_values = { "bottom-right", "under-pins" },
    order = "ab",
  },
  {
    -- Mods cannot see where the game's own panels end, so the position under the pins is an estimate.
    type = "int-setting",
    name = "erro-ui-card-offset",
    setting_type = "runtime-per-user",
    default_value = 0,
    minimum_value = -500,
    maximum_value = 500,
    order = "ac",
  },
  {
    type = "double-setting",
    name = "erro-ui-card-delay",
    setting_type = "runtime-per-user",
    default_value = 0,
    minimum_value = 0,
    maximum_value = 10,
    order = "ad",
  },
  {
    type = "bool-setting",
    name = "erro-ui-ship-base-packs",
    setting_type = "runtime-per-user",
    default_value = false,
    order = "c",
  },
})

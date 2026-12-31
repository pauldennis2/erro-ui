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
    type = "bool-setting",
    name = "erro-ui-ship-base-packs",
    setting_type = "runtime-per-user",
    default_value = false,
    order = "c",
  },
})

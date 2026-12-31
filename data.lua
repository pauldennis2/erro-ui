data:extend({
  {
    type = "custom-input",
    name = "erro-ui-toggle",
    key_sequence = "CONTROL + SHIFT + M",
    action = "lua",
  },
  {
    type = "custom-input",
    name = "erro-ui-toggle-card",
    key_sequence = "CONTROL + SHIFT + I",
    action = "lua",
  },
  {
    type = "custom-input",
    name = "erro-ui-report",
    key_sequence = "ALT + P",
    action = "lua",
  },
  {
    type = "shortcut",
    name = "erro-ui-report",
    action = "lua",
    associated_control_input = "erro-ui-report",
    icon = "__core__/graphics/icons/mip/list-view.png",
    icon_size = 32,
    small_icon = "__core__/graphics/icons/mip/list-view.png",
    small_icon_size = 32,
  },
})

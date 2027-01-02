-- What counts as a science pack, and how much research each one is worth.
local S = {}

-- Pack -> position in the game's own item order. Built on first use.
local positions

local function build_positions()
  local packs, names = {}, {}
  for _, lab in pairs(prototypes.get_entity_filtered({ { filter = "type", type = "lab" } })) do
    for _, input in pairs(lab.lab_inputs or {}) do
      if not packs[input] then
        packs[input] = true
        names[#names + 1] = input
      end
    end
  end
  table.sort(names, function(a, b)
    local first, second = prototypes.item[a], prototypes.item[b]
    if first.group.order ~= second.group.order then return first.group.order < second.group.order end
    if first.subgroup.order ~= second.subgroup.order then return first.subgroup.order < second.subgroup.order end
    if first.order ~= second.order then return first.order < second.order end
    return a < b
  end)
  positions = {}
  for i, name in ipairs(names) do positions[name] = i end
end

--- Where a pack comes in the game's item order, or nil if no lab takes the item.
function S.position(name)
  if not positions then build_positions() end
  return positions[name]
end

local values = {}
--- The research one full pack gives in a lab without bonuses, as the game and other mods have set it.
--- A normal pack is usually worth 1.
function S.value(name, quality)
  local by_quality = values[name]
  if not by_quality then
    by_quality = {}
    values[name] = by_quality
  end
  local value = by_quality[quality]
  if not value then
    local item = prototypes.item[name]
    if item.type == "tool" then
      value = item.get_durability(quality) or 1
    else
      value = item.science_capacity * prototypes.quality[quality].science_capacity_multiplier
    end
    by_quality[quality] = value
  end
  return value
end

return S

-- Farmopoly – „E: Farmopoly spielen“ in der Nähe des Tisches

FarmopolyActivatable = {}
local FarmopolyActivatable_mt = Class(FarmopolyActivatable)

function FarmopolyActivatable.new(placeable)
    local self = setmetatable({}, FarmopolyActivatable_mt)
    self.placeable = placeable
    self.activateText = FarmopolyUtil.getText("farmopoly_action_openTable", "Farmopoly spielen")
    return self
end

function FarmopolyActivatable:getIsActivatable()
    -- zusätzlich selbst prüfen, ob die eigene Figur zu Fuß am Tisch steht (nicht nur über getDistance)
    return self.placeable:farmopolyGetCanOpenTable() and self.placeable:farmopolyGetIsPlayerNear(nil, 0) ~= false
end

--- Außerhalb des Radius math.huge liefern -> das System wählt den Tisch dann nicht aus.
function FarmopolyActivatable:getDistance(x, y, z)
    local node, radius = self.placeable:farmopolyGetInteractionInfo()
    if node == nil then
        return math.huge
    end
    local tx, ty, tz = getWorldTranslation(node)
    local dx, dy, dz = x - tx, y - ty, z - tz
    local distance = math.sqrt(dx * dx + dy * dy + dz * dz)
    if distance <= radius then
        return distance
    end
    return math.huge
end

function FarmopolyActivatable:run()
    self.placeable:farmopolyEnterTableMode()
end

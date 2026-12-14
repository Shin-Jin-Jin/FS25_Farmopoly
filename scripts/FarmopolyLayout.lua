-- Farmopoly – Geometrie des Bretts (reines Lua, wird von HUD und 3D-Figuren genutzt)
-- Koordinaten normiert 0..1, Ursprung oben links, y nach unten (wie auf dem Brettbild).
-- Klassisches Layout: LOS unten rechts, dann im Uhrzeigersinn nach links, hoch, rechts, runter.

FarmopolyLayout = {}

FarmopolyLayout.DEFAULT_CORNER = 0.139 -- Ecke 255 von 1836 px auf dem Farmopoly-Brett

---@return number x, number y, number w, number h
function FarmopolyLayout.getFieldRect(pos, corner)
    local c = corner or FarmopolyLayout.DEFAULT_CORNER
    local w = (1 - 2 * c) / 9
    if pos == 0 then
        return 1 - c, 1 - c, c, c
    elseif pos < 10 then
        return 1 - c - pos * w, 1 - c, w, c
    elseif pos == 10 then
        return 0, 1 - c, c, c
    elseif pos < 20 then
        local k = pos - 10
        return 0, 1 - c - k * w, c, w
    elseif pos == 20 then
        return 0, 0, c, c
    elseif pos < 30 then
        local k = pos - 20
        return c + (k - 1) * w, 0, w, c
    elseif pos == 30 then
        return 1 - c, 0, c, c
    else
        local k = pos - 30
        return 1 - c, c + (k - 1) * w, c, w
    end
end

--- Seite des Felds: "bottom", "left", "top", "right" (Ecken: nil)
function FarmopolyLayout.getSide(pos)
    if pos % 10 == 0 then
        return nil
    elseif pos < 10 then
        return "bottom"
    elseif pos < 20 then
        return "left"
    elseif pos < 30 then
        return "top"
    end
    return "right"
end

--- Farbband einer Straße (innen liegende Kante des Felds)
--- Laufrichtung auf dem Brett (Bildkoordinaten, y nach unten): von Los aus im Uhrzeigersinn.
--- Ecken (und das Gefängnis) schauen schon in Richtung der folgenden Seite.
FarmopolyLayout.MOVE_DIRECTIONS = {
    [0] = { -1, 0 }, -- unten: nach links
    [1] = { 0, -1 }, -- links: nach oben
    [2] = { 1, 0 },  -- oben: nach rechts
    [3] = { 0, 1 },  -- rechts: nach unten
}

function FarmopolyLayout.getMoveDirection(pos)
    local dir = FarmopolyLayout.MOVE_DIRECTIONS[math.floor((pos or 0) / 10) % 4]
    return dir[1], dir[2]
end

function FarmopolyLayout.getBandRect(pos, corner)
    local x, y, w, h = FarmopolyLayout.getFieldRect(pos, corner)
    local side = FarmopolyLayout.getSide(pos)
    local t = 0.22
    if side == "bottom" then
        return x, y, w, h * t
    elseif side == "top" then
        return x, y + h * (1 - t), w, h * t
    elseif side == "left" then
        return x + w * (1 - t), y, w * t, h
    elseif side == "right" then
        return x, y, w * t, h
    end
    return x, y, 0, 0
end

--- Mittelpunkt für Figur Nr. slot (1..6) auf einem Feld, im 3x2-Raster.
--- Feld 10: inJail -> im orangen Testphasen-Quadrat oben rechts, sonst auf dem „Nur zu Besuch“-Streifen links/unten.
function FarmopolyLayout.getTokenPoint(pos, slot, corner, inJail)
    local x, y, w, h = FarmopolyLayout.getFieldRect(pos, corner)
    local s = (slot or 1) - 1
    if pos == 10 then
        local strip = 0.25
        if inJail then
            local col, row = s % 2, math.floor(s / 2) % 3
            return x + w * (strip + (1 - strip) * (col + 0.5) / 2), y + h * ((1 - strip) * (row + 0.5) / 3)
        end
        -- 6 Plätze im L: 3 links (von oben nach unten), 3 unten (von links nach rechts)
        local k = s % 6
        if k < 3 then
            return x + w * strip * 0.5, y + h * (0.2 + 0.25 * k)
        end
        return x + w * (0.35 + 0.25 * (k - 3)), y + h * (1 - strip * 0.5)
    end
    local col = s % 3
    local row = math.floor(s / 3) % 2
    local cols, rows = 3, 2
    if h > w then
        cols, rows = 2, 3
        col = s % 2
        row = math.floor(s / 2) % 3
    end
    return x + w * (col + 0.5) / cols, y + h * (0.2 + 0.6 * (row + 0.5) / rows)
end

return FarmopolyLayout

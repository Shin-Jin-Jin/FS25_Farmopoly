-- Farmopoly – Anzeige am Tisch: Brett (Bild oder Schema), Spielsteine, Besitz, Infopanel, große Meldungen
-- Nutzt nur Basis-Engine-Funktionen (renderOverlay, drawFilledRect, renderText), damit nichts von GUI-Profilen abhängt.
-- Bildschirmkoordinaten 0..1, Ursprung unten links. Alle Texte über FarmopolyText (l10n).

FarmopolyHud = {}
local FarmopolyHud_mt = Class(FarmopolyHud)

FarmopolyHud.TOKEN_STYLE = {
    Moai         = { label = "Mo", color = { 0.62, 0.62, 0.64 }, text = { 0, 0, 0 } },
    Pferd        = { label = "Pf", color = { 0.55, 0.35, 0.20 }, text = { 1, 1, 1 } },
    Traktor      = { label = "Tr", color = { 0.85, 0.12, 0.12 }, text = { 1, 1, 1 } },
    Kuh          = { label = "Ku", color = { 0.96, 0.96, 0.96 }, text = { 0, 0, 0 } },
    Maehdrescher = { label = "Mä", color = { 0.95, 0.80, 0.10 }, text = { 0, 0, 0 } },
    Schwein      = { label = "Sc", color = { 0.98, 0.60, 0.70 }, text = { 0, 0, 0 } },
}

FarmopolyHud.TEXT_SIZE = 0.0125
FarmopolyHud.TITLE_SIZE = 0.02
FarmopolyHud.NOTICE_DURATION = 4500
FarmopolyHud.MAX_POPUPS = 4

FarmopolyHud.COLOR = {
    gold   = { 0.95, 0.80, 0.30 },
    orange = { 0.93, 0.54, 0.13 },
    blue   = { 0.20, 0.45, 0.80 },
    red    = { 0.84, 0.15, 0.18 },
    green  = { 0.18, 0.62, 0.28 },
    legend = { 0.85, 0.68, 0.20 },
}

local T = FarmopolyText

local function aspectFix()
    return g_screenAspectRatio or (16 / 9)
end

---@param tokenIcons table|nil { [Figurname] = Dateiname } runde Spielsteine mit Alpha (aus dem Placeable-XML)
function FarmopolyHud.new(boardImageFilename, cornerRatio, tokenIcons)
    local self = setmetatable({}, FarmopolyHud_mt)
    self.cornerRatio = cornerRatio or FarmopolyLayout.DEFAULT_CORNER
    self.boardOverlay = nil
    if boardImageFilename ~= nil and fileExists(boardImageFilename) then
        self.boardOverlay = createImageOverlay(boardImageFilename)
    end
    self.tokenOverlays = {}
    for name, filename in pairs(tokenIcons or {}) do
        if FarmopolyHud.TOKEN_STYLE[name] ~= nil and fileExists(filename) then
            self.tokenOverlays[name] = createImageOverlay(filename)
        end
    end
    self.notice = nil
    self.noticeUntil = 0
    self.popups = {}
    return self
end

function FarmopolyHud:delete()
    if self.boardOverlay ~= nil and self.boardOverlay ~= 0 then
        delete(self.boardOverlay)
        self.boardOverlay = nil
    end
    for name, overlay in pairs(self.tokenOverlays) do
        if overlay ~= 0 then
            delete(overlay)
        end
        self.tokenOverlays[name] = nil
    end
end

--- Kleiner Hinweis unten im Panel. encoded = kodierte Meldung (FarmopolyText.msg) oder Schlüssel
function FarmopolyHud:showNotice(encoded)
    self.notice = encoded
    self.noticeUntil = (g_time or 0) + FarmopolyHud.NOTICE_DURATION
end

--- Große Meldung in der Bildschirmmitte (Texte schon fertig übersetzt)
function FarmopolyHud:addPopup(title, text, color, duration)
    if #self.popups >= FarmopolyHud.MAX_POPUPS then
        table.remove(self.popups, 2) -- die laufende Meldung bleibt, die älteste wartende fällt weg
    end
    table.insert(self.popups, { title = title, text = text, color = color or FarmopolyHud.COLOR.gold, duration = duration or 2600 })
end

function FarmopolyHud:hasPopups()
    return #self.popups > 0
end

----------------------------------------------------------------------------------------------------
-- Zeichenhelfer
----------------------------------------------------------------------------------------------------

local function rect(x, y, w, h, r, g, b, a)
    drawFilledRect(x, y, w, h, r, g, b, a or 1)
end

local function frame(x, y, w, h, t, r, g, b, a)
    local tw = t / aspectFix()
    rect(x, y, w, t, r, g, b, a)
    rect(x, y + h - t, w, t, r, g, b, a)
    rect(x, y, tw, h, r, g, b, a)
    rect(x + w - tw, y, tw, h, r, g, b, a)
end

local function text(x, y, size, str, r, g, b, a, bold, align)
    setTextBold(bold == true)
    setTextColor(r or 1, g or 1, b or 1, a or 1)
    setTextAlignment(align or RenderText.ALIGN_LEFT)
    renderText(x, y, size, str)
end

local function wrap(str, size, maxWidth)
    local lines = {}
    local line = ""
    for word in tostring(str):gmatch("%S+") do
        local candidate = line == "" and word or (line .. " " .. word)
        if getTextWidth(size, candidate) > maxWidth and line ~= "" then
            table.insert(lines, line)
            line = word
        else
            line = candidate
        end
    end
    if line ~= "" then
        table.insert(lines, line)
    end
    return lines
end

local function resetText()
    setTextBold(false)
    setTextColor(1, 1, 1, 1)
    setTextAlignment(RenderText.ALIGN_LEFT)
end

----------------------------------------------------------------------------------------------------
-- Hauptfunktion
----------------------------------------------------------------------------------------------------

---@param game table FarmopolyGame
---@param localSeat number|nil
---@param selectedPos number|nil
function FarmopolyHud:draw(game, localSeat, selectedPos)
    local boardH = 0.80
    local boardW = boardH / aspectFix()
    local boardX = 0.98 - boardW
    local boardY = 0.08

    self:drawBoard(game, boardX, boardY, boardW, boardH, selectedPos)

    -- Panel links neben dem Brett; nicht weiter links als 0.21 (dort sitzt die F1-Tastenhilfe)
    local gap = 0.012
    local panelW = math.min(0.27, boardX - gap - 0.21)
    local panelX = boardX - gap - panelW
    self:drawPanel(game, localSeat, selectedPos, panelX, boardY, panelW, boardH)

    self:drawPopups()
    resetText()
end

function FarmopolyHud:drawBoard(game, bx, by, bw, bh, selectedPos)
    local c = self.cornerRatio
    local board = game.board

    local function toScreen(nx, ny, nw, nh)
        return bx + nx * bw, by + (1 - ny - nh) * bh, nw * bw, nh * bh
    end

    if self.boardOverlay ~= nil then
        renderOverlay(self.boardOverlay, bx, by, bw, bh)
    else
        -- Schema-Brett, falls kein Brettbild vorhanden ist
        rect(bx, by, bw, bh, 0.80, 0.88, 0.74, 0.95)
        rect(bx + c * bw, by + c * bh, (1 - 2 * c) * bw, (1 - 2 * c) * bh, 0.55, 0.72, 0.45, 0.95)
        text(bx + bw / 2, by + bh / 2, FarmopolyHud.TITLE_SIZE, "FARMOPOLY", 1, 1, 1, 1, true, RenderText.ALIGN_CENTER)
        for pos = 0, game:getNumFields() - 1 do
            local def = game:getField(pos)
            local x, y, w, h = toScreen(FarmopolyLayout.getFieldRect(pos, c))
            rect(x, y, w, h, 0.97, 0.94, 0.85, 1)
            frame(x, y, w, h, 0.0012, 0.15, 0.12, 0.08, 1)
            if def.group ~= nil then
                local col = board.groups[def.group].color
                local x2, y2, w2, h2 = toScreen(FarmopolyLayout.getBandRect(pos, c))
                rect(x2, y2, w2, h2, col[1], col[2], col[3], 1)
            end
            text(x + w / 2, y + h / 2 - 0.004, 0.0085, def.short or def.name, 0.1, 0.08, 0.05, 1, false, RenderText.ALIGN_CENTER)
        end
    end

    -- Besitz (Rahmen in der Farbe des Besitzers), Hypotheken (abgedunkelt), Gebäude (im Farbband)
    local line = 0.0024
    local edge = 0.0008
    for pos = 0, game:getNumFields() - 1 do
        local state = game:getFieldState(pos)
        if state.owner > 0 then
            local owner = game.players[state.owner]
            local col = (FarmopolyHud.TOKEN_STYLE[owner.token] or FarmopolyHud.TOKEN_STYLE.Moai).color
            local x, y, w, h = toScreen(FarmopolyLayout.getFieldRect(pos, c))
            if state.mortgaged then
                rect(x, y, w, h, 0, 0, 0, 0.5)
            end
            local ex = edge / aspectFix()
            local lw = line / aspectFix()
            frame(x, y, w, h, edge, 0.1, 0.08, 0.05, 1)
            rect(x + ex, y + edge, w - 2 * ex, line, col[1], col[2], col[3], 1)
            rect(x + ex, y + h - edge - line, w - 2 * ex, line, col[1], col[2], col[3], 1)
            rect(x + ex, y + edge, lw, h - 2 * edge, col[1], col[2], col[3], 1)
            rect(x + w - ex - lw, y + edge, lw, h - 2 * edge, col[1], col[2], col[3], 1)

            if state.buildings > 0 then
                local bxr, byr, bwr, bhr = toScreen(FarmopolyLayout.getBandRect(pos, c))
                local horizontal = bwr >= bhr
                if state.buildings >= board.maxBuildings then
                    local gx, gy, gw, gh = bxr + bwr * 0.22, byr + bhr * 0.18, bwr * 0.56, bhr * 0.64
                    if not horizontal then
                        gx, gy, gw, gh = bxr + bwr * 0.18, byr + bhr * 0.22, bwr * 0.64, bhr * 0.56
                    end
                    rect(gx, gy, gw, gh, 0.80, 0.10, 0.10, 1)
                    frame(gx, gy, gw, gh, edge, 0.1, 0.08, 0.05, 1)
                else
                    for i = 1, state.buildings do
                        local sx, sy, sw, sh
                        if horizontal then
                            local cell = bwr / 4
                            sx, sy, sw, sh = bxr + (i - 1) * cell + cell * 0.18, byr + bhr * 0.18, cell * 0.64, bhr * 0.64
                        else
                            local cell = bhr / 4
                            sx, sy, sw, sh = bxr + bwr * 0.18, byr + (i - 1) * cell + cell * 0.18, bwr * 0.64, cell * 0.64
                        end
                        rect(sx, sy, sw, sh, 0.15, 0.55, 0.20, 1)
                        frame(sx, sy, sw, sh, edge, 0.1, 0.08, 0.05, 1)
                    end
                end
            end
        end
    end

    -- Kaufangebot und Auswahl hervorheben
    if game.pendingBuy ~= nil and game.pendingBuy >= 0 then
        local x, y, w, h = toScreen(FarmopolyLayout.getFieldRect(game.pendingBuy, c))
        frame(x, y, w, h, 0.003, 1, 0.55, 0.05, 1)
    end
    if selectedPos ~= nil then
        local x, y, w, h = toScreen(FarmopolyLayout.getFieldRect(selectedPos, c))
        frame(x, y, w, h, 0.0025, 1, 0.95, 0.2, 1)
    end

    -- Spielsteine (der Spieler am Zug wird größer und zuletzt gezeichnet)
    local slots = {}
    local order = {}
    for i, player in ipairs(game.players) do
        if not player.bankrupt then
            local slotKey = player.inJail and "jail" or player.position
            slots[slotKey] = (slots[slotKey] or 0) + 1
            local nx, ny = FarmopolyLayout.getTokenPoint(player.position, slots[slotKey], c, player.inJail)
            local isCurrent = game:isRunning() and i == game.current
            local entry = { player = player, x = bx + nx * bw, y = by + (1 - ny) * bh, isCurrent = isCurrent }
            if isCurrent then
                table.insert(order, entry)
            else
                table.insert(order, 1, entry)
            end
        end
    end
    for _, entry in ipairs(order) do
        local style = FarmopolyHud.TOKEN_STYLE[entry.player.token] or FarmopolyHud.TOKEN_STYLE.Moai
        local tokenH = (entry.isCurrent and 0.058 or 0.046) * bh
        local tokenW = tokenH / aspectFix()
        local overlay = self.tokenOverlays[entry.player.token]
        if overlay ~= nil then
            renderOverlay(overlay, entry.x - tokenW / 2, entry.y - tokenH / 2, tokenW, tokenH)
        else
            rect(entry.x - tokenW / 2, entry.y - tokenH / 2, tokenW, tokenH, style.color[1], style.color[2], style.color[3], 1)
            frame(entry.x - tokenW / 2, entry.y - tokenH / 2, tokenW, tokenH, 0.001, 0, 0, 0, 1)
            text(entry.x, entry.y - tokenH * 0.22, tokenH * 0.55, style.label, style.text[1], style.text[2], style.text[3], 1, true, RenderText.ALIGN_CENTER)
        end
    end
end

function FarmopolyHud:drawPanel(game, localSeat, selectedPos, px, py, pw, ph)
    rect(px, py, pw, ph, 0.05, 0.07, 0.05, 0.78)
    local size = FarmopolyHud.TEXT_SIZE
    local lineH = size * 1.3
    local x = px + 0.008
    local y = py + ph - FarmopolyHud.TITLE_SIZE - 0.008
    local maxW = pw - 0.016
    local gold = FarmopolyHud.COLOR.gold

    text(x, y, FarmopolyHud.TITLE_SIZE, "FARMOPOLY", gold[1], gold[2], gold[3], 1, true)
    y = y - lineH * 1.1
    local statusText
    if game.status == FarmopolyGame.STATUS_LOBBY then
        statusText = T.t("farmopoly_hud_lobby")
    elseif game.status == FarmopolyGame.STATUS_RUNNING then
        statusText = T.t("farmopoly_hud_turn", game.turn)
    else
        statusText = T.t("farmopoly_hud_finished")
    end
    text(x, y, size, statusText, 0.8, 0.8, 0.8, 1)
    y = y - lineH * 1.5

    -- Spielerliste
    for i, player in ipairs(game.players) do
        local style = FarmopolyHud.TOKEN_STYLE[player.token] or FarmopolyHud.TOKEN_STYLE.Moai
        local isCurrent = game:isRunning() and i == game.current
        local r, g, b = 1, 1, 1
        if player.bankrupt then
            r, g, b = 0.5, 0.5, 0.5
        elseif player.money < 0 then
            r, g, b = 1, 0.35, 0.3
        end
        rect(x, y - size * 0.1, size * 0.9 / aspectFix(), size * 0.9, style.color[1], style.color[2], style.color[3], 1)
        local flags = {}
        if player.skipTurns > 0 then table.insert(flags, T.t("farmopoly_hud_flagSkip")) end
        if player.bankrupt then table.insert(flags, T.t("farmopoly_hud_flagBankrupt")) end
        if player.isBot then table.insert(flags, T.t("farmopoly_hud_flagBot")) end
        if i == localSeat then table.insert(flags, T.t("farmopoly_hud_flagYou")) end
        local name = T.playerName(player.name)
        text(x + 0.012, y, size, (isCurrent and "► " or "") .. name, r, g, b, 1, isCurrent)
        text(x + maxW, y, size, T.formatMoney(player.money), r, g, b, 1, isCurrent, RenderText.ALIGN_RIGHT)
        y = y - lineH
        local where = T.fieldName(player.position)
        if player.inJail then
            where = T.t("farmopoly_hud_inJail", where)
        elseif player.position == game.board.jailPosition then
            where = T.t("farmopoly_hud_visiting", where)
        end
        if #flags > 0 then
            where = where .. " · " .. table.concat(flags, ", ")
        end
        text(x + 0.012, y, size * 0.85, where, 0.7, 0.7, 0.7, 1)
        y = y - lineH * 1.05
    end
    if #game.players == 0 then
        text(x, y, size, T.t("farmopoly_hud_noPlayers"), 0.8, 0.8, 0.8, 1)
        y = y - lineH
    end
    y = y - lineH * 0.5

    -- Zug
    if game:isRunning() then
        local current = game.players[game.current]
        local phaseKey = ({ roll = "farmopoly_hud_phaseRoll", buy = "farmopoly_hud_phaseBuy", done = "farmopoly_hud_phaseDone" })[game.phase]
        if current.isBot then
            phaseKey = "farmopoly_hud_phaseBot"
        end
        text(x, y, size, T.t("farmopoly_hud_atTurn", T.playerName(current.name), T.t(phaseKey or game.phase)), 1, 0.9, 0.5, 1, true)
        y = y - lineH
        if game.dice1 > 0 then
            local dice = T.t("farmopoly_hud_dice", game.dice1, game.dice2, game.dice1 + game.dice2)
            if game.dice1 == game.dice2 then
                dice = dice .. T.t("farmopoly_hud_doubles")
            end
            text(x, y, size, dice, 1, 1, 1, 1)
            y = y - lineH
        end
        if game.phase == FarmopolyGame.PHASE_BUY and game.pendingBuy >= 0 then
            local def = game:getField(game.pendingBuy)
            text(x, y, size, T.t("farmopoly_hud_buyQuestion", T.fieldName(game.pendingBuy), T.formatMoney(def.price)), 1, 0.6, 0.1, 1, true)
            y = y - lineH
        end
    elseif game.status == FarmopolyGame.STATUS_FINISHED and game.winner > 0 then
        text(x, y, size * 1.2, T.t("farmopoly_hud_wins", T.playerName(game.players[game.winner].name)), gold[1], gold[2], gold[3], 1, true)
        y = y - lineH * 1.3
    end

    -- zuletzt gezogene Karte
    if game.lastCard ~= nil and game.lastCard ~= "" then
        local card = FarmopolyHud.findCard(game, game.lastCard)
        if card ~= nil then
            y = y - lineH * 0.3
            local lines = wrap(card.text, size, maxW - 0.01)
            local boxH = (#lines + 1) * lineH + 0.006
            local col = card.color
            rect(x - 0.003, y - boxH + lineH, maxW + 0.006, boxH, col[1], col[2], col[3], 0.35)
            text(x, y, size, card.title, col[1], col[2], col[3], 1, true)
            y = y - lineH
            for _, l in ipairs(lines) do
                text(x, y, size, l, 1, 1, 1, 1)
                y = y - lineH
            end
            y = y - lineH * 0.5
        end
    end

    -- Auswahl (Bauen / Verkaufen / Hypothek)
    if selectedPos ~= nil and selectedPos >= 0 then
        local def = game:getField(selectedPos)
        local state = game:getFieldState(selectedPos)
        local info = { T.fieldName(selectedPos) }
        if def.group ~= nil then
            table.insert(info, T.t("farmopoly_group_" .. def.group))
            if state.buildings >= game.board.maxBuildings then
                table.insert(info, T.t("farmopoly_hud_estate"))
            elseif state.buildings > 0 then
                table.insert(info, T.t(state.buildings == 1 and "farmopoly_hud_barn" or "farmopoly_hud_barns", state.buildings))
            end
        end
        if state.mortgaged then
            table.insert(info, T.t("farmopoly_hud_mortgaged"))
        end
        text(x, y, size, T.t("farmopoly_hud_selection", table.concat(info, " · ")), 1, 0.95, 0.2, 1, true)
        y = y - lineH
        local details = { T.t("farmopoly_hud_rent", T.formatMoney(game:getRent(selectedPos))) }
        if def.buildCost ~= nil then
            table.insert(details, T.t("farmopoly_hud_build", T.formatMoney(def.buildCost)))
        end
        if state.mortgaged then
            table.insert(details, T.t("farmopoly_hud_unmortgage", T.formatMoney(game:getUnmortgageCost(selectedPos))))
        else
            table.insert(details, T.t("farmopoly_hud_mortgageValue", T.formatMoney(game:getMortgageValue(selectedPos))))
        end
        text(x, y, size * 0.9, table.concat(details, " · "), 0.85, 0.85, 0.85, 1)
        y = y - lineH * 1.5
    end

    -- Protokoll: von unten nach oben, so viel wie passt
    local bottom = py + 0.01
    if self.notice ~= nil and (g_time or 0) < self.noticeUntil then
        local lines = wrap(T.format(self.notice), size, maxW)
        for i = #lines, 1, -1 do
            text(x, bottom, size, lines[i], 1, 0.35, 0.3, 1, true)
            bottom = bottom + lineH
        end
        bottom = bottom + lineH * 0.3
    end
    local logTop = y - lineH * 0.5
    local yy = bottom
    for i = #game.log, 1, -1 do
        local lines = wrap(T.format(game.log[i]), size * 0.9, maxW)
        if yy + #lines * lineH > logTop then
            break
        end
        local alpha = i == #game.log and 1 or 0.75
        for j = #lines, 1, -1 do
            text(x, yy, size * 0.9, lines[j], 0.9, 0.9, 0.9, alpha)
            yy = yy + lineH
        end
    end
end

--- Große Meldung in der Mitte, eine nach der anderen, mit Ein- und Ausblenden
function FarmopolyHud:drawPopups()
    local now = g_time or 0
    while #self.popups > 0 do
        local popup = self.popups[1]
        popup.start = popup.start or now
        if now - popup.start <= popup.duration then
            break
        end
        table.remove(self.popups, 1)
    end
    local popup = self.popups[1]
    if popup == nil then
        return
    end
    local age = now - popup.start
    local alpha = math.min(1, age / 200, (popup.duration - age) / 400)
    alpha = math.max(0, alpha)

    local titleSize, textSize = 0.04, 0.019
    local w = 0.36
    local lines = popup.text ~= nil and popup.text ~= "" and wrap(popup.text, textSize, w - 0.03) or {}
    local h = 0.03 + titleSize * 1.1 + #lines * textSize * 1.3 + (#lines > 0 and 0.012 or 0)
    local x = 0.5 - w / 2
    local y = 0.64 - h / 2
    local col = popup.color

    rect(x, y, w, h, 0.05, 0.07, 0.05, 0.88 * alpha)
    rect(x, y + h - 0.006, w, 0.006, col[1], col[2], col[3], alpha)
    frame(x, y, w, h, 0.0015, col[1], col[2], col[3], alpha)
    local ty = y + h - 0.014 - titleSize
    text(0.5, ty, titleSize, popup.title, col[1], col[2], col[3], alpha, true, RenderText.ALIGN_CENTER)
    ty = ty - 0.008
    for _, line in ipairs(lines) do
        ty = ty - textSize * 1.3
        text(0.5, ty, textSize, line, 1, 1, 1, alpha, false, RenderText.ALIGN_CENTER)
    end
    resetText()
end

function FarmopolyHud.findCard(game, id)
    for _, deckName in ipairs(game.board.deckNames) do
        for _, card in ipairs(game.board.decks[deckName]) do
            if card.id == id then
                local color
                if card.legendary then
                    color = FarmopolyHud.COLOR.legend
                elseif deckName == "ereignis" then
                    color = FarmopolyHud.COLOR.orange
                else
                    color = FarmopolyHud.COLOR.blue
                end
                local titleKey = card.legendary and "farmopoly_deck_legendary" or ("farmopoly_deck_" .. deckName)
                return { text = T.cardText(card.id), title = T.t(titleKey), color = color, legendary = card.legendary }
            end
        end
    end
    return nil
end

-- Farmopoly – „Helfer“: einfache KI für Bot-Plätze
-- Reines Lua, keine Engine. Der Server fragt FarmopolyBot.decide(game) regelmäßig und führt die Antwort
-- mit FarmopolyBot.ACTOR aus – dieselben Regeln und Prüfungen wie für Menschen.
--
-- Strategie (bewusst simpel, aber nicht dumm):
--   * kauft, solange danach noch eine Reserve bleibt; immer, wenn das Feld eine Farbgruppe vervollständigt
--     oder einem Gegner die Gruppe kaputt macht
--   * baut gleichmäßig, sobald eine Gruppe komplett ist und genug Reserve bleibt
--   * Schulden: erst Gebäude verkaufen, dann Hypotheken (Einzelfelder zuerst), sonst aufgeben
--   * löst Hypotheken ab, wenn viel Geld da ist
--   * kauft sich früh im Spiel aus der Testphase frei, später bleibt er gern drin (sicherer)

FarmopolyBot = {}

FarmopolyBot.ACTOR = { uniqueId = "bot", name = "Helfer", isServerBot = true, isSingleplayer = false, isMaster = false }

FarmopolyBot.BUY_RESERVE = 150000
FarmopolyBot.BUILD_RESERVE = 250000
FarmopolyBot.UNMORTGAGE_RESERVE = 400000
FarmopolyBot.FREE_FIELDS_TO_PAY_JAIL = 6

local function allowed(game, action, seat, arg)
    return (game:checkAction(action, seat, arg, FarmopolyBot.ACTOR)) == true
end

local function groupStatus(game, seat, pos)
    -- liefert: vervollständigt eigene Gruppe?, blockiert fremde Gruppe?
    local def = game:getField(pos)
    if def.group == nil then
        return false, false
    end
    local mine, otherOwner, othersAllSame = true, nil, true
    for _, other in ipairs(game.board.groupPositions[def.group]) do
        if other ~= pos then
            local owner = game:getFieldState(other).owner
            if owner ~= seat then
                mine = false
            end
            if owner == 0 or owner == seat then
                othersAllSame = false
            elseif otherOwner == nil then
                otherOwner = owner
            elseif otherOwner ~= owner then
                othersAllSame = false
            end
        end
    end
    return mine, othersAllSame and otherOwner ~= nil
end

function FarmopolyBot.shouldBuy(game, seat, pos)
    local player = game.players[seat]
    local price = game:getField(pos).price
    if player.money < price then
        return false
    end
    local completes, blocks = groupStatus(game, seat, pos)
    if completes or blocks then
        return true
    end
    return player.money - price >= FarmopolyBot.BUY_RESERVE
end

function FarmopolyBot.countFreeFields(game)
    local count = 0
    for pos = 0, game:getNumFields() - 1 do
        if FarmopolyGame.isPurchasable(game:getField(pos)) and game:getFieldState(pos).owner == 0 then
            count = count + 1
        end
    end
    return count
end

--- Schulden abbauen: Gebäude verkaufen -> Hypothek -> aufgeben
function FarmopolyBot.resolveDebt(game, seat)
    local A = FarmopolyGame.ACTION
    local owned = game:getOwnedPositions(seat)

    local bestSell, bestBuildings = nil, 0
    for _, pos in ipairs(owned) do
        local buildings = game:getFieldState(pos).buildings
        if buildings > bestBuildings and allowed(game, A.SELL, seat, pos) then
            bestSell, bestBuildings = pos, buildings
        end
    end
    if bestSell ~= nil then
        return A.SELL, bestSell
    end

    -- Hypothek: zuerst Felder, die keine eigene Gruppe vervollständigen, dann die billigsten
    local bestMortgage, bestScore = nil, math.huge
    for _, pos in ipairs(owned) do
        local state = game:getFieldState(pos)
        if not state.mortgaged and allowed(game, A.MORTGAGE, seat, pos) then
            local def = game:getField(pos)
            local score = def.price
            if def.group ~= nil and game:ownsGroup(seat, def.group) then
                score = score + 10000000
            end
            if score < bestScore then
                bestMortgage, bestScore = pos, score
            end
        end
    end
    if bestMortgage ~= nil then
        return A.MORTGAGE, bestMortgage
    end

    return A.GIVE_UP, -1
end

--- Nächster Bauplatz: niedrigste Ausbaustufe zuerst, bei Gleichstand die teuerste Gruppe
function FarmopolyBot.findBuild(game, seat)
    local A = FarmopolyGame.ACTION
    local player = game.players[seat]
    local best, bestBuildings = nil, math.huge
    for _, pos in ipairs(game:getOwnedPositions(seat)) do
        local def = game:getField(pos)
        if def.type == "street" and player.money - def.buildCost >= FarmopolyBot.BUILD_RESERVE and allowed(game, A.BUILD, seat, pos) then
            local buildings = game:getFieldState(pos).buildings
            if buildings < bestBuildings or (buildings == bestBuildings and pos > best) then
                best, bestBuildings = pos, buildings
            end
        end
    end
    return best
end

function FarmopolyBot.findUnmortgage(game, seat)
    local A = FarmopolyGame.ACTION
    local player = game.players[seat]
    for _, pos in ipairs(game:getOwnedPositions(seat)) do
        if game:getFieldState(pos).mortgaged
            and player.money - game:getUnmortgageCost(pos) >= FarmopolyBot.UNMORTGAGE_RESERVE
            and allowed(game, A.MORTGAGE, seat, pos) then
            return pos
        end
    end
    return nil
end

--- Was soll ein Helfer jetzt tun?
---@return number|nil seat, number|nil action, number|nil arg
function FarmopolyBot.decide(game)
    if game.status ~= FarmopolyGame.STATUS_RUNNING then
        return nil
    end
    local A = FarmopolyGame.ACTION

    -- 1. Helfer mit Schulden (auch außerhalb des eigenen Zugs)
    for seat, player in ipairs(game.players) do
        if player.isBot and not player.bankrupt and player.money < 0 then
            local action, arg = FarmopolyBot.resolveDebt(game, seat)
            return seat, action, arg
        end
    end

    -- 2. eigener Zug
    local seat = game.current
    local player = game.players[seat]
    if player == nil or not player.isBot or player.bankrupt then
        return nil
    end

    if game.phase == FarmopolyGame.PHASE_ROLL then
        if player.inJail and allowed(game, A.PAY_JAIL, seat, -1)
            and FarmopolyBot.countFreeFields(game) >= FarmopolyBot.FREE_FIELDS_TO_PAY_JAIL
            and player.money - game.board.jailFine >= FarmopolyBot.BUY_RESERVE then
            return seat, A.PAY_JAIL, -1
        end
        if allowed(game, A.ROLL, seat, -1) then
            return seat, A.ROLL, -1
        end
        return nil
    end

    if game.phase == FarmopolyGame.PHASE_BUY then
        if FarmopolyBot.shouldBuy(game, seat, game.pendingBuy) and allowed(game, A.BUY, seat, -1) then
            return seat, A.BUY, -1
        end
        return seat, A.DECLINE, -1
    end

    -- PHASE_DONE: erst investieren, dann Zug beenden
    local unmortgage = FarmopolyBot.findUnmortgage(game, seat)
    if unmortgage ~= nil then
        return seat, A.MORTGAGE, unmortgage
    end
    local build = FarmopolyBot.findBuild(game, seat)
    if build ~= nil then
        return seat, A.BUILD, build
    end
    if allowed(game, A.END_TURN, seat, -1) then
        return seat, A.END_TURN, -1
    end
    return nil -- wartet z. B. darauf, dass ein Mensch seine Schulden begleicht
end

return FarmopolyBot

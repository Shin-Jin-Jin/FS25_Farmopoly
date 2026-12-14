-- Farmopoly – Spiellogik
-- Reines Lua 5.1 (LuaJIT-kompatibel), keine Engine-Aufrufe -> headless testbar.
-- Der Server ist die einzige Instanz, die applyAction() ausführt; Clients bekommen den Zustand per serialize().

FarmopolyGame = {}
FarmopolyGame.__index = FarmopolyGame

FarmopolyGame.STATE_VERSION = "FPLY3"
FarmopolyGame.OLD_STATE_VERSIONS = { FPLY1 = 1, FPLY2 = 2 } -- 1: ohne Bot-Kennung, 2: ohne Zähler
FarmopolyGame.MAX_PLAYERS = 6
FarmopolyGame.MIN_PLAYERS = 2
FarmopolyGame.LOG_SIZE = 12

FarmopolyGame.STATUS_LOBBY = "lobby"
FarmopolyGame.STATUS_RUNNING = "running"
FarmopolyGame.STATUS_FINISHED = "finished"

FarmopolyGame.PHASE_ROLL = "roll"   -- Spieler am Zug muss würfeln
FarmopolyGame.PHASE_BUY = "buy"     -- Kaufentscheidung offen
FarmopolyGame.PHASE_DONE = "done"   -- Zug kann beendet werden

FarmopolyGame.ACTION = {
    JOIN = 1,
    START = 2,
    ROLL = 3,
    BUY = 4,
    DECLINE = 5,
    END_TURN = 6,
    BUILD = 7,
    SELL = 8,
    MORTGAGE = 9,   -- Hypothek aufnehmen bzw. ablösen (Umschalter)
    PAY_JAIL = 10,
    GIVE_UP = 11,   -- Lobby: Platz verlassen, im Spiel: aufgeben
    RESET = 12,
    ADD_BOT = 13,   -- Lobby: Helfer (Bot) an den Tisch setzen
}
FarmopolyGame.NUM_ACTIONS = 13

local A = FarmopolyGame.ACTION

-- Meldungen werden als Schlüssel + Argumente gespeichert (siehe FarmopolyText) und erst beim Client übersetzt
local T = FarmopolyText
local P, F, M, K, N = T.P, T.F, T.M, T.K, T.N

----------------------------------------------------------------------------------------------------
-- Hilfsfunktionen
----------------------------------------------------------------------------------------------------

function FarmopolyGame.formatMoney(value)
    local negative = value < 0
    local s = tostring(math.floor(math.abs(value) + 0.5))
    s = s:reverse():gsub("(%d%d%d)", "%1."):reverse()
    if s:sub(1, 1) == "." then
        s = s:sub(2)
    end
    return (negative and "-" or "") .. s .. " €"
end
local money = FarmopolyGame.formatMoney

local function isPurchasable(def)
    return def.type == "street" or def.type == "station" or def.type == "utility"
end
FarmopolyGame.isPurchasable = isPurchasable

----------------------------------------------------------------------------------------------------
-- Aufbau
----------------------------------------------------------------------------------------------------

---@param board table FarmopolyBoard
---@param randomFunc function|nil random(n) -> 1..n
function FarmopolyGame.new(board, randomFunc)
    local self = setmetatable({}, FarmopolyGame)
    self.board = board
    self.random = randomFunc or function(n) return math.random(1, n) end
    self:reset()
    return self
end

function FarmopolyGame:reset()
    self.status = FarmopolyGame.STATUS_LOBBY
    self.players = {}
    self.current = 0
    self.phase = FarmopolyGame.PHASE_ROLL
    self.dice1 = 0
    self.dice2 = 0
    self.rolledDoubles = false
    self.pendingBuy = -1
    self.winner = 0
    self.turn = 0
    self.lastCard = ""
    self.rollCount = 0  -- zählt jeden Wurf (Clients erkennen daran neue Würfe)
    self.cardCount = 0  -- zählt jede gezogene Karte
    self.fields = {}
    for i = 1, #self.board.fields do
        self.fields[i] = { owner = 0, buildings = 0, mortgaged = false }
    end
    self.decks = {}
    for _, name in ipairs(self.board.deckNames) do
        self.decks[name] = { order = {}, pos = 1 }
    end
    self.log = {}
end

--- Protokolleintrag: addLog(schlüssel, P(name), M(betrag), ...) – Schlüssel aus l10n (farmopoly_log_...)
function FarmopolyGame:addLog(key, ...)
    table.insert(self.log, T.msg(key, ...))
    while #self.log > FarmopolyGame.LOG_SIZE do
        table.remove(self.log, 1)
    end
end

function FarmopolyGame:getField(pos)
    return self.board.fields[pos + 1]
end

function FarmopolyGame:getFieldState(pos)
    return self.fields[pos + 1]
end

function FarmopolyGame:getNumFields()
    return #self.board.fields
end

function FarmopolyGame:isRunning()
    return self.status == FarmopolyGame.STATUS_RUNNING
end

function FarmopolyGame:getSeatByOwner(ownerId)
    if ownerId == nil then
        return nil
    end
    for i, player in ipairs(self.players) do
        if player.ownerId == ownerId and not player.bankrupt and not player.isBot then
            return i
        end
    end
    -- auch ausgeschiedene Plätze zurückgeben, damit der Spieler zuschauen kann
    for i, player in ipairs(self.players) do
        if player.ownerId == ownerId and not player.isBot then
            return i
        end
    end
    return nil
end

function FarmopolyGame:getFirstDebtor()
    for i, player in ipairs(self.players) do
        if not player.bankrupt and player.money < 0 then
            return i
        end
    end
    return nil
end

function FarmopolyGame:getActivePlayerCount()
    local count = 0
    for _, player in ipairs(self.players) do
        if not player.bankrupt then
            count = count + 1
        end
    end
    return count
end

function FarmopolyGame:shuffle(list)
    for i = #list, 2, -1 do
        local j = self.random(i)
        list[i], list[j] = list[j], list[i]
    end
end

----------------------------------------------------------------------------------------------------
-- Besitz und Mieten
----------------------------------------------------------------------------------------------------

function FarmopolyGame:countOwnedOfType(owner, fieldType)
    local count = 0
    for i, def in ipairs(self.board.fields) do
        if def.type == fieldType and self.fields[i].owner == owner then
            count = count + 1
        end
    end
    return count
end

function FarmopolyGame:ownsGroup(owner, group)
    for _, pos in ipairs(self.board.groupPositions[group]) do
        if self:getFieldState(pos).owner ~= owner then
            return false
        end
    end
    return true
end

function FarmopolyGame:getGroupBuildingRange(group)
    local minB, maxB = math.huge, 0
    local anyMortgaged = false
    for _, pos in ipairs(self.board.groupPositions[group]) do
        local state = self:getFieldState(pos)
        minB = math.min(minB, state.buildings)
        maxB = math.max(maxB, state.buildings)
        anyMortgaged = anyMortgaged or state.mortgaged
    end
    return minB, maxB, anyMortgaged
end

function FarmopolyGame:getRent(pos, diceSum)
    local def = self:getField(pos)
    local state = self:getFieldState(pos)
    if state.owner == 0 or state.mortgaged then
        return 0
    end
    if def.type == "street" then
        if state.buildings > 0 then
            return def.rents[state.buildings + 1]
        end
        if self:ownsGroup(state.owner, def.group) then
            return def.rents[1] * 2
        end
        return def.rents[1]
    elseif def.type == "station" then
        local count = self:countOwnedOfType(state.owner, "station")
        return self.board.stationRents[math.max(1, math.min(count, #self.board.stationRents))]
    elseif def.type == "utility" then
        local count = self:countOwnedOfType(state.owner, "utility")
        local factor = self.board.utilityFactors[math.max(1, math.min(count, #self.board.utilityFactors))]
        return factor * (diceSum or (self.dice1 + self.dice2))
    end
    return 0
end

function FarmopolyGame:getUnmortgageCost(pos)
    return math.floor(self:getField(pos).price * 55 / 100)
end

function FarmopolyGame:getMortgageValue(pos)
    return math.floor(self:getField(pos).price / 2)
end

function FarmopolyGame:getOwnedPositions(seat)
    local list = {}
    for i, state in ipairs(self.fields) do
        if seat ~= nil and state.owner == seat then
            table.insert(list, i - 1)
        end
    end
    return list
end

----------------------------------------------------------------------------------------------------
-- Geld
----------------------------------------------------------------------------------------------------

-- reason: ein Argument-Baustein, z. B. K("farmopoly_reason_card") oder F(pos)
function FarmopolyGame:payBank(seat, amount, reason)
    local player = self.players[seat]
    player.money = player.money - amount
    if player.money < 0 then
        player.creditor = 0
    end
    self:addLog("farmopoly_log_pay", P(player.name), M(amount), reason)
end

function FarmopolyGame:receive(seat, amount, reason)
    local player = self.players[seat]
    player.money = player.money + amount
    self:addLog("farmopoly_log_receive", P(player.name), M(amount), reason)
end

function FarmopolyGame:transfer(fromSeat, toSeat, amount, reason)
    local from = self.players[fromSeat]
    local to = self.players[toSeat]
    from.money = from.money - amount
    to.money = to.money + amount
    if from.money < 0 then
        from.creditor = toSeat
    end
    self:addLog("farmopoly_log_transfer", P(from.name), M(amount), P(to.name), reason)
end

----------------------------------------------------------------------------------------------------
-- Bewegung und Felder
----------------------------------------------------------------------------------------------------

function FarmopolyGame:moveBy(seat, steps)
    local player = self.players[seat]
    local n = self:getNumFields()
    local target = player.position + steps
    if steps > 0 and target >= n then
        self:receive(seat, self.board.salary, K("farmopoly_reason_passGo"))
    end
    player.position = target % n
end

function FarmopolyGame:moveTo(seat, target, collectSalary)
    local player = self.players[seat]
    if collectSalary and target <= player.position then
        self:receive(seat, self.board.salary, K("farmopoly_reason_passGo"))
    end
    player.position = target
end

function FarmopolyGame:sendToJail(seat)
    local player = self.players[seat]
    player.position = self.board.jailPosition
    player.inJail = true
    player.jailTurns = 0
    player.doublesCount = 0
    self:addLog("farmopoly_log_toJail", P(player.name), F(self.board.jailPosition))
end

function FarmopolyGame:resolveLanding(seat, depth)
    depth = depth or 0
    local player = self.players[seat]
    local def = self:getField(player.position)
    local state = self:getFieldState(player.position)
    self:addLog("farmopoly_log_lands", P(player.name), F(player.position))

    if isPurchasable(def) then
        if state.owner == 0 then
            if player.money >= def.price then
                self.pendingBuy = player.position
            else
                self:addLog("farmopoly_log_cantAfford", P(player.name), F(player.position))
            end
        elseif state.owner ~= seat then
            if state.mortgaged then
                self:addLog("farmopoly_log_mortgagedNoRent", F(player.position))
            else
                self:transfer(seat, state.owner, self:getRent(player.position), F(player.position))
            end
        end
    elseif def.type == "tax" then
        self:payBank(seat, def.amount, F(player.position))
    elseif def.type == "card" then
        self:drawCard(seat, def.deck, depth)
    elseif def.type == "gotojail" then
        self:sendToJail(seat)
    end
end

function FarmopolyGame:drawCard(seat, deckName, depth)
    local deck = self.decks[deckName]
    local cards = self.board.decks[deckName]
    if #deck.order ~= #cards then
        deck.order = {}
        for i = 1, #cards do
            deck.order[i] = i
        end
        self:shuffle(deck.order)
        deck.pos = 1
    end
    local card = cards[deck.order[deck.pos]]
    deck.pos = deck.pos + 1
    if deck.pos > #deck.order then
        deck.pos = 1 -- Karten wandern unter den Stapel, Reihenfolge bleibt
    end
    self.lastCard = card.id
    self.cardCount = self.cardCount + 1
    self:addLog("farmopoly_log_drawCard", P(self.players[seat].name), K("farmopoly_deck_" .. (card.legendary and "legendary" or deckName)), K("farmopoly_card_" .. card.id))
    self:applyCard(seat, card, depth)
end

function FarmopolyGame:applyCard(seat, card, depth)
    local player = self.players[seat]
    local effect = card.effect
    if effect == "money" then
        if card.amount >= 0 then
            self:receive(seat, card.amount, K("farmopoly_reason_card"))
        else
            self:payBank(seat, -card.amount, K("farmopoly_reason_card"))
        end
    elseif effect == "collectEach" or effect == "payEach" then
        for other, otherPlayer in ipairs(self.players) do
            if other ~= seat and not otherPlayer.bankrupt then
                if effect == "collectEach" then
                    self:transfer(other, seat, card.amount, K("farmopoly_reason_card"))
                else
                    self:transfer(seat, other, card.amount, K("farmopoly_reason_card"))
                end
            end
        end
    elseif effect == "move" then
        self:moveBy(seat, card.steps)
        if depth < 3 then
            self:resolveLanding(seat, depth + 1)
        end
    elseif effect == "moveTo" then
        self:moveTo(seat, card.target, true)
        if depth < 3 then
            self:resolveLanding(seat, depth + 1)
        end
    elseif effect == "nearest" then
        local n = self:getNumFields()
        local target = player.position
        for step = 1, n do
            local pos = (player.position + step) % n
            if self:getField(pos).type == card.fieldType then
                target = pos
                break
            end
        end
        self:moveTo(seat, target, true)
        if depth < 3 then
            self:resolveLanding(seat, depth + 1)
        end
    elseif effect == "jail" then
        self:sendToJail(seat)
    elseif effect == "skip" then
        player.skipTurns = player.skipTurns + 1
    end
end

function FarmopolyGame:finishMove(seat, isDouble)
    local player = self.players[seat]
    self.rolledDoubles = isDouble and not player.inJail
    if self.pendingBuy >= 0 then
        self.phase = FarmopolyGame.PHASE_BUY
    elseif self.rolledDoubles then
        self.phase = FarmopolyGame.PHASE_ROLL
        self:addLog("farmopoly_log_doubles", P(player.name))
    else
        self.phase = FarmopolyGame.PHASE_DONE
    end
end

function FarmopolyGame:afterBuyDecision()
    self.pendingBuy = -1
    if self.rolledDoubles then
        self.phase = FarmopolyGame.PHASE_ROLL
        self:addLog("farmopoly_log_doubles", P(self.players[self.current].name))
    else
        self.phase = FarmopolyGame.PHASE_DONE
    end
end

function FarmopolyGame:advanceTurn()
    local n = #self.players
    local seat = self.current
    local found = false
    for _ = 1, n * 8 do
        seat = seat % n + 1
        local player = self.players[seat]
        if not player.bankrupt then
            if player.skipTurns > 0 then
                player.skipTurns = player.skipTurns - 1
                self:addLog("farmopoly_log_skip", P(player.name))
            else
                found = true
                break
            end
        end
    end
    if not found then
        for i, player in ipairs(self.players) do
            if not player.bankrupt then
                seat = i
                break
            end
        end
    end
    self.current = seat
    self.phase = FarmopolyGame.PHASE_ROLL
    self.rolledDoubles = false
    self.pendingBuy = -1
    self.turn = self.turn + 1
    self.players[seat].doublesCount = 0
    self:addLog("farmopoly_log_turn", P(self.players[seat].name))
end

function FarmopolyGame:checkWinner()
    -- Alle Menschen pleite -> der reichste Helfer gewinnt, statt Bots endlos weiterspielen zu lassen
    local hadHumans, activeHumans = false, 0
    for _, player in ipairs(self.players) do
        if not player.isBot then
            hadHumans = true
            if not player.bankrupt then
                activeHumans = activeHumans + 1
            end
        end
    end
    if hadHumans and activeHumans == 0 then
        local best = nil
        for i, player in ipairs(self.players) do
            if not player.bankrupt and (best == nil or player.money > self.players[best].money) then
                best = i
            end
        end
        if best ~= nil then
            self.winner = best
            self.status = FarmopolyGame.STATUS_FINISHED
            self:addLog("farmopoly_log_botsWin", P(self.players[best].name))
            return true
        end
    end
    if self:getActivePlayerCount() <= 1 then
        for i, player in ipairs(self.players) do
            if not player.bankrupt then
                self.winner = i
                self.status = FarmopolyGame.STATUS_FINISHED
                self:addLog("farmopoly_log_winner", P(player.name))
                return true
            end
        end
    end
    return false
end

----------------------------------------------------------------------------------------------------
-- Aktionen: Prüfen
----------------------------------------------------------------------------------------------------

-- actor = { uniqueId = string, name = string, isMaster = bool, isSingleplayer = bool }
function FarmopolyGame:canActorControl(seat, actor)
    local player = self.players[seat]
    if player == nil or actor == nil then
        return false
    end
    if player.isBot or actor.isServerBot then
        -- Helfer-Plätze steuert nur der Server-Bot, und der nur diese
        return player.isBot == true and actor.isServerBot == true
    end
    return actor.isSingleplayer == true or player.ownerId == actor.uniqueId
end

local function fail(key, ...)
    return false, T.msg(key, ...)
end

function FarmopolyGame:checkAction(action, seat, arg, actor)
    actor = actor or {}
    local running = self.status == FarmopolyGame.STATUS_RUNNING

    if action == A.JOIN then
        if self.status ~= FarmopolyGame.STATUS_LOBBY then return fail("farmopoly_err_running") end
        if #self.players >= FarmopolyGame.MAX_PLAYERS then return fail("farmopoly_err_full") end
        -- jeder Mensch hat genau einen Platz (auch im Einzelspieler; weitere Plätze = Helfer)
        if self:getSeatByOwner(actor.uniqueId or "") ~= nil then return fail("farmopoly_err_seated") end
        return true
    elseif action == A.START then
        if self.status ~= FarmopolyGame.STATUS_LOBBY then return fail("farmopoly_err_running") end
        if #self.players < FarmopolyGame.MIN_PLAYERS then return fail("farmopoly_err_minPlayers") end
        if not actor.isSingleplayer and self:getSeatByOwner(actor.uniqueId) == nil then return fail("farmopoly_err_onlyPlayersStart") end
        return true
    elseif action == A.ADD_BOT then
        if self.status ~= FarmopolyGame.STATUS_LOBBY then return fail("farmopoly_err_running") end
        if #self.players >= FarmopolyGame.MAX_PLAYERS then return fail("farmopoly_err_full") end
        if not actor.isSingleplayer and not actor.isMaster and self:getSeatByOwner(actor.uniqueId) == nil then
            return fail("farmopoly_err_onlyPlayersBots")
        end
        return true
    elseif action == A.RESET then
        if self.status == FarmopolyGame.STATUS_RUNNING and not (actor.isSingleplayer or actor.isMaster) then
            return fail("farmopoly_err_adminOnly")
        end
        if self.status == FarmopolyGame.STATUS_LOBBY and #self.players == 0 then return fail("farmopoly_err_tableEmpty") end
        return true
    end

    -- ab hier: Aktionen für einen bestimmten Platz
    local player = self.players[seat]
    if player == nil then return fail("farmopoly_err_noSeat") end
    if not self:canActorControl(seat, actor) then return fail("farmopoly_err_notYourSeat") end

    if action == A.GIVE_UP then
        if self.status == FarmopolyGame.STATUS_FINISHED then return fail("farmopoly_err_gameOver") end
        if player.bankrupt then return fail("farmopoly_err_alreadyOut") end
        return true
    end

    if not running then return fail("farmopoly_err_notRunning") end
    if player.bankrupt then return fail("farmopoly_err_eliminated") end
    local isCurrent = seat == self.current

    if action == A.ROLL then
        if not isCurrent then return fail("farmopoly_err_notYourTurn") end
        if self.phase ~= FarmopolyGame.PHASE_ROLL then return fail("farmopoly_err_noRollNow") end
        if player.money < 0 then return fail("farmopoly_err_debtFirst") end
        return true
    elseif action == A.BUY then
        if not isCurrent or self.phase ~= FarmopolyGame.PHASE_BUY then return fail("farmopoly_err_nothingToBuy") end
        if player.money < self:getField(self.pendingBuy).price then return fail("farmopoly_err_noMoney") end
        return true
    elseif action == A.DECLINE then
        if not isCurrent or self.phase ~= FarmopolyGame.PHASE_BUY then return fail("farmopoly_err_nothingToDecide") end
        return true
    elseif action == A.END_TURN then
        if not isCurrent then return fail("farmopoly_err_notYourTurn") end
        if self.phase ~= FarmopolyGame.PHASE_DONE then return fail("farmopoly_err_turnNotDone") end
        local debtor = self:getFirstDebtor()
        if debtor ~= nil then
            return fail("farmopoly_err_debtor", P(self.players[debtor].name))
        end
        return true
    elseif action == A.PAY_JAIL then
        if not isCurrent or self.phase ~= FarmopolyGame.PHASE_ROLL then return fail("farmopoly_err_notNow") end
        if not player.inJail then return fail("farmopoly_err_notInJail") end
        if player.money < self.board.jailFine then return fail("farmopoly_err_noMoney") end
        return true
    end

    -- Grundstücksaktionen: arg = Position
    local def = arg ~= nil and self:getField(arg) or nil
    if def == nil or not isPurchasable(def) then return fail("farmopoly_err_noProperty") end
    local state = self:getFieldState(arg)
    if state.owner ~= seat then return fail("farmopoly_err_notOwner") end
    local inDebt = player.money < 0

    if action == A.BUILD then
        if not isCurrent then return fail("farmopoly_err_buildOnlyTurn") end
        if def.type ~= "street" then return fail("farmopoly_err_cantBuildHere") end
        if not self:ownsGroup(seat, def.group) then return fail("farmopoly_err_noFullGroup") end
        local minB, _, anyMortgaged = self:getGroupBuildingRange(def.group)
        if anyMortgaged then return fail("farmopoly_err_mortgagedGroup") end
        if state.buildings >= self.board.maxBuildings then return fail("farmopoly_err_maxBuildings") end
        if state.buildings > minB then return fail("farmopoly_err_buildEvenly") end
        if player.money < def.buildCost then return fail("farmopoly_err_noMoney") end
        return true
    elseif action == A.SELL then
        if not isCurrent and not inDebt then return fail("farmopoly_err_sellOnlyTurn") end
        if def.type ~= "street" or state.buildings == 0 then return fail("farmopoly_err_nothingBuilt") end
        local _, maxB = self:getGroupBuildingRange(def.group)
        if state.buildings < maxB then return fail("farmopoly_err_sellEvenly") end
        return true
    elseif action == A.MORTGAGE then
        if state.mortgaged then
            if not isCurrent then return fail("farmopoly_err_unmortgageOnlyTurn") end
            if player.money < self:getUnmortgageCost(arg) then return fail("farmopoly_err_noMoneyUnmortgage") end
            return true
        end
        if not isCurrent and not inDebt then return fail("farmopoly_err_mortgageOnlyTurn") end
        if def.type == "street" then
            local _, maxB = self:getGroupBuildingRange(def.group)
            if maxB > 0 then return fail("farmopoly_err_sellBuildingsFirst") end
        end
        return true
    end

    return fail("farmopoly_err_unknown")
end

----------------------------------------------------------------------------------------------------
-- Aktionen: Ausführen
----------------------------------------------------------------------------------------------------

---@return boolean ok, string|nil reason
function FarmopolyGame:applyAction(action, seat, arg, actor)
    local ok, reason = self:checkAction(action, seat, arg, actor)
    if not ok then
        return false, reason
    end

    if action == A.JOIN then
        self:doJoin(actor)
    elseif action == A.ADD_BOT then
        self:doJoin({ uniqueId = "bot", name = "Helfer", isBot = true })
    elseif action == A.START then
        self:doStart()
    elseif action == A.RESET then
        self:reset()
        self:addLog("farmopoly_log_reset")
    elseif action == A.GIVE_UP then
        self:doGiveUp(seat)
    elseif action == A.ROLL then
        self:doRoll(seat)
    elseif action == A.BUY then
        local def = self:getField(self.pendingBuy)
        self.players[seat].money = self.players[seat].money - def.price
        self:getFieldState(self.pendingBuy).owner = seat
        self:addLog("farmopoly_log_buy", P(self.players[seat].name), F(self.pendingBuy), M(def.price))
        self:afterBuyDecision()
    elseif action == A.DECLINE then
        self:addLog("farmopoly_log_decline", P(self.players[seat].name), F(self.pendingBuy))
        self:afterBuyDecision()
    elseif action == A.END_TURN then
        self:advanceTurn()
    elseif action == A.PAY_JAIL then
        local player = self.players[seat]
        self:payBank(seat, self.board.jailFine, K("farmopoly_reason_jailFine"))
        player.inJail = false
        player.jailTurns = 0
    elseif action == A.BUILD then
        local def = self:getField(arg)
        local state = self:getFieldState(arg)
        self.players[seat].money = self.players[seat].money - def.buildCost
        state.buildings = state.buildings + 1
        local key = state.buildings == self.board.maxBuildings and "farmopoly_log_buildEstate" or "farmopoly_log_buildBarn"
        self:addLog(key, P(self.players[seat].name), F(arg))
    elseif action == A.SELL then
        local def = self:getField(arg)
        local state = self:getFieldState(arg)
        local key = state.buildings == self.board.maxBuildings and "farmopoly_log_sellEstate" or "farmopoly_log_sellBarn"
        state.buildings = state.buildings - 1
        local refund = math.floor(def.buildCost / 2)
        self.players[seat].money = self.players[seat].money + refund
        self:addLog(key, P(self.players[seat].name), F(arg), M(refund))
    elseif action == A.MORTGAGE then
        local def = self:getField(arg)
        local state = self:getFieldState(arg)
        if state.mortgaged then
            local cost = self:getUnmortgageCost(arg)
            self.players[seat].money = self.players[seat].money - cost
            state.mortgaged = false
            self:addLog("farmopoly_log_unmortgage", P(self.players[seat].name), F(arg), M(cost))
        else
            state.mortgaged = true
            local value = self:getMortgageValue(arg)
            self.players[seat].money = self.players[seat].money + value
            self:addLog("farmopoly_log_mortgage", P(self.players[seat].name), F(arg), M(value))
        end
    end
    return true
end

--- Namen am eigenen Platz auf den aktuellen Spielernamen bringen (z. B. alte Plätze „Server“).
--- Gibt true zurück, wenn sich etwas geändert hat.
function FarmopolyGame:refreshOwnerName(actor)
    if actor == nil or actor.isServerBot or actor.uniqueId == nil or actor.name == nil then
        return false
    end
    local changed = false
    for _, player in ipairs(self.players) do
        if not player.isBot and player.ownerId == actor.uniqueId and player.name ~= actor.name then
            player.name = actor.name
            changed = true
        end
    end
    return changed
end

function FarmopolyGame:doJoin(actor)
    local used = {}
    local sameOwner = 0
    for _, player in ipairs(self.players) do
        used[player.token] = true
        if player.ownerId == actor.uniqueId then
            sameOwner = sameOwner + 1
        end
    end
    local token = nil
    for _, t in ipairs(self.board.tokens) do
        if not used[t] then
            token = t
            break
        end
    end
    local name = actor.name or "Spieler"
    if actor.isBot then
        name = string.format("#bot:%d", sameOwner + 1) -- wird beim Anzeigen übersetzt („Helfer 1“ / „Helper 1“)
    end
    table.insert(self.players, {
        name = name,
        token = token,
        ownerId = actor.uniqueId or "",
        money = self.board.startMoney,
        position = 0,
        inJail = false,
        jailTurns = 0,
        skipTurns = 0,
        bankrupt = false,
        doublesCount = 0,
        creditor = 0,
        isBot = actor.isBot == true,
    })
    self:addLog(actor.isBot and "farmopoly_log_joinBot" or "farmopoly_log_join", P(name), K("farmopoly_token_" .. tostring(token)))
end

function FarmopolyGame:doStart()
    for _, name in ipairs(self.board.deckNames) do
        local deck = self.decks[name]
        deck.order = {}
        for i = 1, #self.board.decks[name] do
            deck.order[i] = i
        end
        self:shuffle(deck.order)
        deck.pos = 1
    end
    for _, player in ipairs(self.players) do
        player.money = self.board.startMoney
        player.position = 0
    end
    self.status = FarmopolyGame.STATUS_RUNNING
    self.current = 1
    self.phase = FarmopolyGame.PHASE_ROLL
    self.turn = 1
    self:addLog("farmopoly_log_start", N(#self.players), P(self.players[1].name))
end

function FarmopolyGame:doRoll(seat)
    local player = self.players[seat]
    local d1, d2 = self.random(6), self.random(6)
    self.dice1, self.dice2 = d1, d2
    local isDouble = d1 == d2
    self.rolledDoubles = false
    self.lastCard = ""
    self.rollCount = self.rollCount + 1
    self:addLog("farmopoly_log_roll", P(player.name), N(d1), N(d2))

    if player.inJail then
        if isDouble then
            player.inJail = false
            player.jailTurns = 0
            self:addLog("farmopoly_log_jailDoubles", P(player.name))
        else
            player.jailTurns = player.jailTurns + 1
            if player.jailTurns >= 3 then
                self:payBank(seat, self.board.jailFine, K("farmopoly_reason_jailForced"))
                player.inJail = false
                player.jailTurns = 0
            else
                self:addLog("farmopoly_log_jailStay", P(player.name), N(player.jailTurns))
                self.phase = FarmopolyGame.PHASE_DONE
                return
            end
        end
        self:moveBy(seat, d1 + d2)
        self:resolveLanding(seat, 0)
        self:finishMove(seat, false) -- nach der Testphase kein Extrawurf
        return
    end

    if isDouble then
        player.doublesCount = player.doublesCount + 1
        if player.doublesCount >= 3 then
            self:addLog("farmopoly_log_threeDoubles")
            self:sendToJail(seat)
            self.phase = FarmopolyGame.PHASE_DONE
            return
        end
    end
    self:moveBy(seat, d1 + d2)
    self:resolveLanding(seat, 0)
    self:finishMove(seat, isDouble)
end

function FarmopolyGame:doGiveUp(seat)
    local player = self.players[seat]
    if self.status == FarmopolyGame.STATUS_LOBBY then
        table.remove(self.players, seat)
        self:addLog("farmopoly_log_leave", P(player.name))
        return
    end

    local creditor = 0
    if player.money < 0 and player.creditor > 0 and not self.players[player.creditor].bankrupt then
        creditor = player.creditor
    end
    for _, state in ipairs(self.fields) do
        if state.owner == seat then
            state.buildings = 0
            if creditor > 0 then
                state.owner = creditor -- Hypotheken gehen mit über
            else
                state.owner = 0
                state.mortgaged = false
            end
        end
    end
    if creditor > 0 and player.money > 0 then
        self.players[creditor].money = self.players[creditor].money + player.money
    end
    player.money = 0
    player.bankrupt = true
    player.inJail = false
    player.skipTurns = 0
    if creditor > 0 then
        self:addLog("farmopoly_log_bankruptPlayer", P(player.name), P(self.players[creditor].name))
    else
        self:addLog("farmopoly_log_bankruptBank", P(player.name))
    end

    if self:checkWinner() then
        return
    end
    if seat == self.current then
        self:advanceTurn()
    end
end

----------------------------------------------------------------------------------------------------
-- Für die Oberfläche
----------------------------------------------------------------------------------------------------

--- Liefert für jede Aktion true/false, ob sie gerade erlaubt wäre.
---@param seat number|nil Platz, für den der lokale Spieler handelt
---@param selectedPos number|nil ausgewähltes Grundstück für Bauen/Verkaufen/Hypothek
function FarmopolyGame:getAllowedActions(seat, selectedPos, actor)
    local allowed = {}
    for action = 1, FarmopolyGame.NUM_ACTIONS do
        local arg = selectedPos
        local ok = self:checkAction(action, seat, arg, actor)
        allowed[action] = ok == true
    end
    return allowed
end

----------------------------------------------------------------------------------------------------
-- Serialisierung (Savegame und Netzwerk)
----------------------------------------------------------------------------------------------------

local SEP = "|"

local function escape(value)
    local s = tostring(value)
    s = s:gsub("\\", "\\\\")
    s = s:gsub("|", "\\p")
    return s
end

local function unescape(s)
    return (s:gsub("\\(.)", function(c)
        if c == "p" then
            return "|"
        end
        return c
    end))
end

local function b(value)
    return value and 1 or 0
end

function FarmopolyGame:serialize()
    local out = {}
    local function put(value)
        out[#out + 1] = escape(value)
    end
    put(FarmopolyGame.STATE_VERSION)
    put(self.status)
    put(self.current)
    put(self.phase)
    put(self.dice1)
    put(self.dice2)
    put(b(self.rolledDoubles))
    put(self.pendingBuy)
    put(self.winner)
    put(self.turn)
    put(self.lastCard)
    put(self.rollCount)
    put(self.cardCount)

    put(#self.players)
    for _, p in ipairs(self.players) do
        put(p.name)
        put(p.token)
        put(p.ownerId)
        put(p.money)
        put(p.position)
        put(b(p.inJail))
        put(p.jailTurns)
        put(p.skipTurns)
        put(b(p.bankrupt))
        put(p.doublesCount)
        put(p.creditor)
        put(b(p.isBot))
    end

    put(#self.fields)
    for _, state in ipairs(self.fields) do
        put(state.owner)
        put(state.buildings)
        put(b(state.mortgaged))
    end

    put(#self.board.deckNames)
    for _, name in ipairs(self.board.deckNames) do
        local deck = self.decks[name]
        put(name)
        put(deck.pos)
        put(#deck.order)
        for _, index in ipairs(deck.order) do
            put(index)
        end
    end

    put(#self.log)
    for _, line in ipairs(self.log) do
        put(line)
    end
    return table.concat(out, SEP)
end

---@return boolean ok, string|nil error
function FarmopolyGame:deserialize(text)
    if type(text) ~= "string" or text == "" then
        return false, "leer"
    end
    local tokens = {}
    for token in (text .. SEP):gmatch("(.-)|") do
        tokens[#tokens + 1] = unescape(token)
    end
    -- Leser ohne error(): bei kaputten Daten wird nur „bad“ gesetzt und am Ende abgebrochen
    local index, bad = 0, nil
    local function str()
        index = index + 1
        local value = tokens[index]
        if value == nil then
            bad = bad or "Zustand zu kurz"
            return ""
        end
        return value
    end
    local function num()
        local value = tonumber(str())
        if value == nil then
            bad = bad or "Zahl erwartet"
            return 0
        end
        return math.floor(value)
    end
    local function bool()
        return num() == 1
    end
    local function count() -- Anzahl für Schleifen, nie mehr als noch Daten übrig sind
        local n = num()
        if n < 0 or n > #tokens - index then
            bad = bad or "Anzahl ungültig"
            return 0
        end
        return n
    end

    local version = str()
    local level = version == FarmopolyGame.STATE_VERSION and 3 or FarmopolyGame.OLD_STATE_VERSIONS[version]
    if level == nil then
        return false, "falsche Version"
    end
    local hasBotFlag = level >= 2
    local s = {}
    s.status = str()
    s.current = num()
    s.phase = str()
    s.dice1 = num()
    s.dice2 = num()
    s.rolledDoubles = bool()
    s.pendingBuy = num()
    s.winner = num()
    s.turn = num()
    s.lastCard = str()
    s.rollCount = level >= 3 and num() or 0
    s.cardCount = level >= 3 and num() or 0

    s.players = {}
    for i = 1, count() do
        if bad then break end
        s.players[i] = {
            name = str(), token = str(), ownerId = str(), money = num(), position = num(),
            inJail = bool(), jailTurns = num(), skipTurns = num(), bankrupt = bool(),
            doublesCount = num(), creditor = num(),
        }
        s.players[i].isBot = hasBotFlag and bool() or false
    end

    local numFields = num()
    if bad == nil and numFields ~= #self.board.fields then
        bad = "Feldanzahl passt nicht"
    end
    s.fields = {}
    for i = 1, bad == nil and numFields or 0 do
        s.fields[i] = { owner = num(), buildings = num(), mortgaged = bool() }
    end

    s.decks = {}
    for _, name in ipairs(self.board.deckNames) do
        s.decks[name] = { order = {}, pos = 1 }
    end
    for _ = 1, count() do
        if bad then break end
        local name = str()
        local deck = { pos = num(), order = {} }
        for i = 1, count() do
            if bad then break end
            deck.order[i] = num()
        end
        if self.board.decks[name] ~= nil and #deck.order == #self.board.decks[name] then
            s.decks[name] = deck
        end
    end

    s.log = {}
    for _ = 1, count() do
        if bad then break end
        local line = str()
        -- alte Spielstände hatten fertigen deutschen Text im Protokoll: weglassen, er wäre nicht übersetzbar
        if line:sub(1, 10) == "farmopoly_" then
            table.insert(s.log, line)
        end
    end

    if bad ~= nil then
        return false, bad
    end
    -- erst übernehmen, wenn alles gelesen ist
    for key, value in pairs(s) do
        self[key] = value
    end
    return true
end

return FarmopolyGame

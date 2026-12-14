-- Farmopoly – Placeable-Spezialisierung „Spieltisch“
-- Server: hält das Spiel (FarmopolyGame), prüft Aktionen, speichert im Savegame, verteilt den Zustand.
-- Client: „E“ am Tisch -> Tischmodus (eigener Input-Kontext, HUD mit Brett), Tasten senden Aktionen an den Server.

PlaceableFarmopolyTable = {}
PlaceableFarmopolyTable.MOD_NAME = g_currentModName
PlaceableFarmopolyTable.SPEC_NAME = string.format("spec_%s.farmopolyTable", g_currentModName)
PlaceableFarmopolyTable.INPUT_CONTEXT = "FARMOPOLY_TABLE"
PlaceableFarmopolyTable.XML_KEY = "placeable.farmopoly"

-- Reihenfolge = Reihenfolge in der Tastenhilfe (F1)
PlaceableFarmopolyTable.INPUTS = {
    { action = "FARMOPOLY_ROLL",        game = "ROLL" },
    { action = "FARMOPOLY_BUY",         game = "BUY" },
    { action = "FARMOPOLY_DECLINE",     game = "DECLINE" },
    { action = "FARMOPOLY_END_TURN",    game = "END_TURN" },
    { action = "FARMOPOLY_PAY_JAIL",    game = "PAY_JAIL" },
    { action = "FARMOPOLY_SELECT_PREV", ui = "selectPrev" },
    { action = "FARMOPOLY_SELECT_NEXT", ui = "selectNext" },
    { action = "FARMOPOLY_BUILD",       game = "BUILD", needsSelection = true },
    { action = "FARMOPOLY_SELL",        game = "SELL", needsSelection = true },
    { action = "FARMOPOLY_MORTGAGE",    game = "MORTGAGE", needsSelection = true },
    { action = "FARMOPOLY_JOIN",        game = "JOIN" },
    { action = "FARMOPOLY_ADD_BOT",     game = "ADD_BOT" },
    { action = "FARMOPOLY_START",       game = "START" },
    { action = "FARMOPOLY_GIVE_UP",     game = "GIVE_UP", confirm = true },
    { action = "FARMOPOLY_RESET",       game = "RESET", confirm = true },
    { action = "FARMOPOLY_LEAVE",       ui = "leave" },
}
PlaceableFarmopolyTable.CONFIRM_TIME = 4000
PlaceableFarmopolyTable.BOT_DELAY = 1200 -- ms zwischen zwei Helfer-Aktionen, damit man mitlesen kann
PlaceableFarmopolyTable.atan2 = math.atan2 or math.atan -- LuaJIT bzw. Lua 5.3 (Tests)
PlaceableFarmopolyTable.LEAVE_MARGIN = 1.0 -- m über den Radius hinaus, ab dann schließt der Tischmodus
PlaceableFarmopolyTable.SERVER_MARGIN = 3.0 -- m Spielraum für Netzwerkverzögerung bei der Server-Prüfung

local function getSpec(object)
    return object[PlaceableFarmopolyTable.SPEC_NAME]
end

----------------------------------------------------------------------------------------------------
-- Registrierung
----------------------------------------------------------------------------------------------------

function PlaceableFarmopolyTable.prerequisitesPresent(specializations)
    return true
end

function PlaceableFarmopolyTable.registerFunctions(placeableType)
    SpecializationUtil.registerFunction(placeableType, "farmopolyGetGame", PlaceableFarmopolyTable.farmopolyGetGame)
    SpecializationUtil.registerFunction(placeableType, "farmopolyGetInteractionInfo", PlaceableFarmopolyTable.farmopolyGetInteractionInfo)
    SpecializationUtil.registerFunction(placeableType, "farmopolyGetCanOpenTable", PlaceableFarmopolyTable.farmopolyGetCanOpenTable)
    SpecializationUtil.registerFunction(placeableType, "farmopolyEnterTableMode", PlaceableFarmopolyTable.farmopolyEnterTableMode)
    SpecializationUtil.registerFunction(placeableType, "farmopolyGetIsPlayerNear", PlaceableFarmopolyTable.farmopolyGetIsPlayerNear)
    SpecializationUtil.registerFunction(placeableType, "farmopolyCheckTableDistance", PlaceableFarmopolyTable.farmopolyCheckTableDistance)
    SpecializationUtil.registerFunction(placeableType, "farmopolyLeaveTableMode", PlaceableFarmopolyTable.farmopolyLeaveTableMode)
    SpecializationUtil.registerFunction(placeableType, "farmopolyHandleAction", PlaceableFarmopolyTable.farmopolyHandleAction)
    SpecializationUtil.registerFunction(placeableType, "farmopolyBroadcastState", PlaceableFarmopolyTable.farmopolyBroadcastState)
    SpecializationUtil.registerFunction(placeableType, "farmopolyApplyState", PlaceableFarmopolyTable.farmopolyApplyState)
    SpecializationUtil.registerFunction(placeableType, "farmopolyOnStateChanged", PlaceableFarmopolyTable.farmopolyOnStateChanged)
    SpecializationUtil.registerFunction(placeableType, "farmopolyGetLocalSeat", PlaceableFarmopolyTable.farmopolyGetLocalSeat)
    SpecializationUtil.registerFunction(placeableType, "farmopolyGetSelectable", PlaceableFarmopolyTable.farmopolyGetSelectable)
    SpecializationUtil.registerFunction(placeableType, "farmopolyValidateSelection", PlaceableFarmopolyTable.farmopolyValidateSelection)
    SpecializationUtil.registerFunction(placeableType, "farmopolyMoveSelection", PlaceableFarmopolyTable.farmopolyMoveSelection)
    SpecializationUtil.registerFunction(placeableType, "farmopolyRefreshActionEvents", PlaceableFarmopolyTable.farmopolyRefreshActionEvents)
    SpecializationUtil.registerFunction(placeableType, "farmopolyUpdateTokens", PlaceableFarmopolyTable.farmopolyUpdateTokens)
    SpecializationUtil.registerFunction(placeableType, "farmopolyDraw", PlaceableFarmopolyTable.farmopolyDraw)
    SpecializationUtil.registerFunction(placeableType, "farmopolyUpdateBots", PlaceableFarmopolyTable.farmopolyUpdateBots)
    SpecializationUtil.registerFunction(placeableType, "farmopolyCheckPopups", PlaceableFarmopolyTable.farmopolyCheckPopups)
    SpecializationUtil.registerFunction(placeableType, "farmopolyDrawPopups", PlaceableFarmopolyTable.farmopolyDrawPopups)
end

function PlaceableFarmopolyTable.registerEventListeners(placeableType)
    SpecializationUtil.registerEventListener(placeableType, "onLoad", PlaceableFarmopolyTable)
    SpecializationUtil.registerEventListener(placeableType, "onFinalizePlacement", PlaceableFarmopolyTable)
    SpecializationUtil.registerEventListener(placeableType, "onDelete", PlaceableFarmopolyTable)
    SpecializationUtil.registerEventListener(placeableType, "onReadStream", PlaceableFarmopolyTable)
    SpecializationUtil.registerEventListener(placeableType, "onWriteStream", PlaceableFarmopolyTable)
end

function PlaceableFarmopolyTable.registerXMLPaths(schema, basePath)
    schema:setXMLSpecializationType("FarmopolyTable")
    local key = basePath .. ".farmopoly"
    schema:register(XMLValueType.NODE_INDEX, key .. "#interactionNode", "Punkt, an dem man „Farmopoly spielen“ bekommt")
    schema:register(XMLValueType.FLOAT, key .. "#interactionRadius", "Radius in Metern", 2.5)
    schema:register(XMLValueType.STRING, key .. "#boardImage", "Brettbild fürs HUD (dds/png)")
    schema:register(XMLValueType.FLOAT, key .. "#cornerRatio", "Anteil einer Ecke an der Brettbreite", 0.139)
    schema:register(XMLValueType.NODE_INDEX, key .. "#boardNode", "Brett im 3D-Modell (Mittelpunkt, Oberseite)")
    schema:register(XMLValueType.FLOAT, key .. "#boardSize", "Kantenlänge des Bretts in Metern", 0.5)
    schema:register(XMLValueType.FLOAT, key .. "#tokenHeight", "Höhe der Figuren über dem Brett-Node", 0.0)
    schema:register(XMLValueType.BOOL, key .. "#flipZ", "Brett-Z-Achse umdrehen", false)
    schema:register(XMLValueType.NODE_INDEX, key .. "#buildingsNode", "40 Kinder (field00..39), je Straße 4 Scheunen + Gutshof")
    schema:register(XMLValueType.STRING, key .. "#boardLanguage", "Sprache des Standard-Bretts", "de")
    schema:register(XMLValueType.STRING, key .. ".languageVariant(?)#language", "Sprachkürzel (en, fr, ...)")
    schema:register(XMLValueType.STRING, key .. ".languageVariant(?)#boardImage", "Brettbild fürs HUD in dieser Sprache")
    schema:register(XMLValueType.NODE_INDEX, key .. ".languageVariant(?).material(?)#node", "Shape, dessen Material getauscht wird")
    schema:register(XMLValueType.NODE_INDEX, key .. ".languageVariant(?).material(?)#refNode", "verstecktes Shape mit dem Material dieser Sprache")
    schema:register(XMLValueType.STRING, key .. ".token(?)#name", "Figur (Moai, Pferd, Traktor, Kuh, Maehdrescher, Schwein)")
    schema:register(XMLValueType.NODE_INDEX, key .. ".token(?)#node", "Node der Figur (Kind des Brett-Nodes)")
    schema:register(XMLValueType.STRING, key .. ".token(?)#icon", "runder Spielstein fürs HUD (dds mit Alpha)")
    schema:register(XMLValueType.ANGLE, key .. ".token(?)#yawOffset", "Drehung des Modells, damit es in Laufrichtung schaut (Grad; 0 = Vorderseite zeigt nach +Z)", 0)
    schema:register(XMLValueType.BOOL, key .. "#faceMoveDirection", "Figuren schauen in Laufrichtung", true)
    schema:setXMLSpecializationType()
end

function PlaceableFarmopolyTable.registerSavegameXMLPaths(schema, basePath)
    schema:setXMLSpecializationType("FarmopolyTable")
    schema:register(XMLValueType.STRING, basePath .. "#state", "Farmopoly-Spielstand")
    schema:setXMLSpecializationType()
end

----------------------------------------------------------------------------------------------------
-- Laden / Löschen / Speichern / Stream
----------------------------------------------------------------------------------------------------

function PlaceableFarmopolyTable:onLoad(savegame)
    local spec = getSpec(self)
    local xmlFile = self.xmlFile
    local key = PlaceableFarmopolyTable.XML_KEY

    spec.interactionNode = xmlFile:getValue(key .. "#interactionNode", self.rootNode, self.components, self.i3dMappings)
    spec.interactionRadius = xmlFile:getValue(key .. "#interactionRadius", 2.5)
    spec.cornerRatio = xmlFile:getValue(key .. "#cornerRatio", FarmopolyLayout.DEFAULT_CORNER)
    spec.boardNode = xmlFile:getValue(key .. "#boardNode", nil, self.components, self.i3dMappings)
    spec.boardSize = xmlFile:getValue(key .. "#boardSize", 0.5)
    spec.tokenHeight = xmlFile:getValue(key .. "#tokenHeight", 0.0)
    spec.flipZ = xmlFile:getValue(key .. "#flipZ", false)
    spec.buildingsNode = xmlFile:getValue(key .. "#buildingsNode", nil, self.components, self.i3dMappings)

    spec.faceMoveDirection = xmlFile:getValue(key .. "#faceMoveDirection", true)
    spec.tokenNodes = {}
    spec.tokenYawOffsets = {}
    spec.tokenIcons = {}
    xmlFile:iterate(key .. ".token", function(_, tokenKey)
        local name = xmlFile:getValue(tokenKey .. "#name")
        local node = xmlFile:getValue(tokenKey .. "#node", nil, self.components, self.i3dMappings)
        if name ~= nil and node ~= nil then
            spec.tokenNodes[name] = node
            spec.tokenYawOffsets[node] = xmlFile:getValue(tokenKey .. "#yawOffset", 0)
            setVisibility(node, false)
        end
        local icon = xmlFile:getValue(tokenKey .. "#icon")
        if name ~= nil and icon ~= nil then
            spec.tokenIcons[name] = Utils.getFilename(icon, self.baseDirectory)
        end
    end)

    spec.game = FarmopolyGame.new(FarmopolyBoard)
    spec.inTableMode = false
    spec.actionEvents = {}
    spec.selectedPos = nil
    spec.confirmInput = nil
    spec.confirmUntil = 0
    spec.botTimer = 0

    local variant = PlaceableFarmopolyTable.loadLanguageVariant(self, xmlFile, key)

    if self.isClient then
        local boardImage = variant ~= nil and variant.boardImage or xmlFile:getValue(key .. "#boardImage")
        local boardImageFilename = nil
        if boardImage ~= nil then
            boardImageFilename = Utils.getFilename(boardImage, self.baseDirectory)
        end
        spec.hud = FarmopolyHud.new(boardImageFilename, spec.cornerRatio, spec.tokenIcons)
        spec.activatable = FarmopolyActivatable.new(self)
    end
end

--- Spielsprache (kurz, z. B. „de“, „en“)
function PlaceableFarmopolyTable.getLanguage()
    if type(g_languageShort) == "string" and g_languageShort ~= "" then
        return g_languageShort
    end
    return nil
end

--- Brett und Karten passend zur Spielsprache: Standard-Brett (boardLanguage), sonst die Variante der
--- Sprache, sonst die englische. Tauscht die Materialien am 3D-Tisch und liefert die Variante fürs HUD.
function PlaceableFarmopolyTable.loadLanguageVariant(self, xmlFile, key)
    local language = PlaceableFarmopolyTable.getLanguage()
    local boardLanguage = xmlFile:getValue(key .. "#boardLanguage", "de")
    if language == nil or language == boardLanguage then
        return nil
    end
    local variants, chosen = {}, nil
    xmlFile:iterate(key .. ".languageVariant", function(_, variantKey)
        local variant = {
            language = xmlFile:getValue(variantKey .. "#language"),
            boardImage = xmlFile:getValue(variantKey .. "#boardImage"),
            materials = {},
        }
        xmlFile:iterate(variantKey .. ".material", function(_, materialKey)
            local node = xmlFile:getValue(materialKey .. "#node", nil, self.components, self.i3dMappings)
            local refNode = xmlFile:getValue(materialKey .. "#refNode", nil, self.components, self.i3dMappings)
            if node ~= nil and refNode ~= nil then
                table.insert(variant.materials, { node = node, refNode = refNode })
            end
        end)
        if variant.language ~= nil then
            variants[variant.language] = variant
        end
    end)
    chosen = variants[language] or variants.en
    if chosen == nil then
        return nil
    end
    for _, material in ipairs(chosen.materials) do
        setMaterial(material.node, getMaterial(material.refNode, 0), 0)
    end
    return chosen
end

function PlaceableFarmopolyTable:onFinalizePlacement()
    local spec = getSpec(self)
    if spec.activatable ~= nil then
        g_currentMission.activatableObjectsSystem:addActivatable(spec.activatable)
    end
    if self.isServer then
        FarmopolyMain.serverTables[self] = true
    end
    if self.isClient then
        FarmopolyMain.clientTables[self] = true
    end
    self:farmopolyUpdateTokens()
end

function PlaceableFarmopolyTable:onDelete()
    local spec = getSpec(self)
    if spec == nil then
        return
    end
    self:farmopolyLeaveTableMode()
    FarmopolyMain.serverTables[self] = nil
    FarmopolyMain.clientTables[self] = nil
    if spec.activatable ~= nil then
        g_currentMission.activatableObjectsSystem:removeActivatable(spec.activatable)
        spec.activatable = nil
    end
    if spec.hud ~= nil then
        spec.hud:delete()
        spec.hud = nil
    end
end

function PlaceableFarmopolyTable:loadFromXMLFile(xmlFile, key)
    local spec = getSpec(self)
    local state = xmlFile:getValue(key .. "#state")
    if state ~= nil then
        local ok, err = spec.game:deserialize(state)
        if not ok then
            Logging.warning("Farmopoly: Spielstand konnte nicht geladen werden (%s) – Tisch startet leer.", tostring(err))
        end
    end
end

function PlaceableFarmopolyTable:saveToXMLFile(xmlFile, key, usedModNames)
    local spec = getSpec(self)
    xmlFile:setValue(key .. "#state", spec.game:serialize())
end

function PlaceableFarmopolyTable:onReadStream(streamId, connection)
    local spec = getSpec(self)
    local state = streamReadString(streamId)
    spec.game:deserialize(state)
    self:farmopolyOnStateChanged(nil)
end

function PlaceableFarmopolyTable:onWriteStream(streamId, connection)
    local spec = getSpec(self)
    streamWriteString(streamId, spec.game:serialize())
end

----------------------------------------------------------------------------------------------------
-- Zugriff
----------------------------------------------------------------------------------------------------

function PlaceableFarmopolyTable:farmopolyGetGame()
    return getSpec(self).game
end

function PlaceableFarmopolyTable:farmopolyGetInteractionInfo()
    local spec = getSpec(self)
    return spec.interactionNode, spec.interactionRadius
end

--- Steht die Spielfigur (connection nil = lokal) zu Fuß im Radius (+ extra Meter)?
--- true/false – oder nil, wenn sich das nicht feststellen lässt (dann nicht blockieren).
function PlaceableFarmopolyTable:farmopolyGetIsPlayerNear(connection, extra)
    local spec = getSpec(self)
    local node = spec.interactionNode or self.rootNode
    if node == nil then
        return nil
    end
    local player = FarmopolyUtil.getPlayer(connection)
    local x, y, z = FarmopolyUtil.getPlayerPosition(player)
    if x == false then
        return false -- sitzt in einem Fahrzeug
    end
    if x == nil then
        return nil
    end
    local tx, ty, tz = getWorldTranslation(node)
    local dx, dy, dz = x - tx, y - ty, z - tz
    return math.sqrt(dx * dx + dy * dy + dz * dz) <= spec.interactionRadius + (extra or 0)
end

--- Client: Tischmodus beenden, sobald man sich vom Tisch entfernt (oder in ein Fahrzeug steigt)
function PlaceableFarmopolyTable:farmopolyCheckTableDistance()
    local spec = getSpec(self)
    if spec.inTableMode and self:farmopolyGetIsPlayerNear(nil, PlaceableFarmopolyTable.LEAVE_MARGIN) == false then
        self:farmopolyLeaveTableMode()
    end
end

function PlaceableFarmopolyTable:farmopolyGetCanOpenTable()
    local spec = getSpec(self)
    return not spec.inTableMode and FarmopolyMain.activeTable == nil
end

----------------------------------------------------------------------------------------------------
-- Server: Aktionen ausführen und verteilen
----------------------------------------------------------------------------------------------------

function PlaceableFarmopolyTable:farmopolyHandleAction(action, seat, arg, connection)
    local spec = getSpec(self)
    local actor = FarmopolyUtil.getUserInfo(connection)
    local ok, reason
    -- gespielt wird nur am Tisch: wer weiter weg steht (oder im Fahrzeug sitzt), wird abgewiesen
    local renamed = false
    if self:farmopolyGetIsPlayerNear(connection, PlaceableFarmopolyTable.SERVER_MARGIN) == false then
        ok, reason = false, FarmopolyText.msg("farmopoly_err_tooFar")
    else
        renamed = spec.game:refreshOwnerName(actor)
        ok, reason = spec.game:applyAction(action, seat, arg, actor)
    end
    if not ok and renamed then
        self:farmopolyBroadcastState() -- neuer Name soll trotzdem bei allen ankommen
    end
    if ok then
        self:farmopolyBroadcastState()
    elseif connection == nil then
        self:farmopolyOnStateChanged(reason)
    else
        connection:sendEvent(FarmopolyStateEvent.new(self, spec.game:serialize(), reason))
    end
end

function PlaceableFarmopolyTable:farmopolyBroadcastState()
    local spec = getSpec(self)
    if g_server ~= nil then
        g_server:broadcastEvent(FarmopolyStateEvent.new(self, spec.game:serialize(), nil), false)
    end
    self:farmopolyOnStateChanged(nil)
end

--- Server: Helfer (Bots) handeln lassen, eine Aktion pro BOT_DELAY
function PlaceableFarmopolyTable:farmopolyUpdateBots(dt)
    local spec = getSpec(self)
    local seat, action, arg = FarmopolyBot.decide(spec.game)
    if seat == nil then
        spec.botTimer = 0
        return
    end
    spec.botTimer = spec.botTimer + dt
    if spec.botTimer < PlaceableFarmopolyTable.BOT_DELAY then
        return
    end
    spec.botTimer = 0
    local ok, reason = spec.game:applyAction(action, seat, arg, FarmopolyBot.ACTOR)
    if ok then
        self:farmopolyBroadcastState()
    else
        Logging.warning("Farmopoly: Helfer-Aktion %s abgelehnt (%s)", tostring(action), tostring(reason))
        spec.botTimer = -5000 -- kurz Ruhe, damit das Log nicht vollläuft
    end
end

----------------------------------------------------------------------------------------------------
-- Client: Zustand übernehmen
----------------------------------------------------------------------------------------------------

function PlaceableFarmopolyTable:farmopolyApplyState(state, notice)
    local spec = getSpec(self)
    local ok, err = spec.game:deserialize(state)
    if not ok then
        Logging.warning("Farmopoly: Zustand vom Server ungültig (%s)", tostring(err))
    end
    self:farmopolyOnStateChanged(notice)
end

function PlaceableFarmopolyTable:farmopolyOnStateChanged(notice)
    local spec = getSpec(self)
    self:farmopolyUpdateTokens()
    if spec.hud ~= nil and notice ~= nil then
        spec.hud:showNotice(notice)
    end
    self:farmopolyCheckPopups()
    if spec.inTableMode then
        self:farmopolyValidateSelection()
        self:farmopolyRefreshActionEvents()
    end
end

--- 3D-Tisch aktualisieren: Figuren versetzen, Scheunen/Gutshöfe ein- und ausblenden
function PlaceableFarmopolyTable:farmopolyUpdateTokens()
    local spec = getSpec(self)
    local game = spec.game
    if spec.buildingsNode ~= nil then
        local numFields = math.min(getNumOfChildren(spec.buildingsNode), game:getNumFields())
        for pos = 0, numFields - 1 do
            local fieldNode = getChildAt(spec.buildingsNode, pos)
            local buildings = game.status == FarmopolyGame.STATUS_LOBBY and 0 or game:getFieldState(pos).buildings
            local numChildren = getNumOfChildren(fieldNode)
            for i = 0, numChildren - 1 do
                local visible
                if buildings >= game.board.maxBuildings then
                    visible = i == numChildren - 1 -- Gutshof ist das letzte Kind
                else
                    visible = i < buildings
                end
                setVisibility(getChildAt(fieldNode, i), visible)
            end
        end
    end
    if spec.boardNode == nil or next(spec.tokenNodes) == nil then
        return
    end
    local used = {}
    local slots = {}
    for _, player in ipairs(game.players) do
        local node = spec.tokenNodes[player.token]
        if node ~= nil then
            used[node] = true
            if player.bankrupt or game.status == FarmopolyGame.STATUS_LOBBY then
                setVisibility(node, false)
            else
                local slotKey = player.inJail and "jail" or player.position
                slots[slotKey] = (slots[slotKey] or 0) + 1
                local nx, ny = FarmopolyLayout.getTokenPoint(player.position, slots[slotKey], spec.cornerRatio, player.inJail)
                local x = (nx - 0.5) * spec.boardSize
                local z = (ny - 0.5) * spec.boardSize
                if spec.flipZ then
                    z = -z
                end
                setTranslation(node, x, spec.tokenHeight, z)
                if spec.faceMoveDirection then
                    -- in Laufrichtung drehen: rotY 0 = Blick nach +Z
                    local dx, dz = FarmopolyLayout.getMoveDirection(player.position)
                    if spec.flipZ then
                        dz = -dz
                    end
                    setRotation(node, 0, PlaceableFarmopolyTable.atan2(dx, dz) + (spec.tokenYawOffsets[node] or 0), 0)
                end
                setVisibility(node, true)
            end
        end
    end
    for _, node in pairs(spec.tokenNodes) do
        if not used[node] then
            setVisibility(node, false)
        end
    end
end

----------------------------------------------------------------------------------------------------
-- Client: Tischmodus und Eingaben
----------------------------------------------------------------------------------------------------

--- TODO(API): setContext/beginActionEventsModification/revertContext in FS25 prüfen.
function PlaceableFarmopolyTable:farmopolyEnterTableMode()
    local spec = getSpec(self)
    if spec.inTableMode or not self.isClient then
        return
    end
    spec.inTableMode = true
    FarmopolyMain.activeTable = self
    spec.actionEvents = {}

    local context = PlaceableFarmopolyTable.INPUT_CONTEXT
    g_inputBinding:setContext(context, true, false)
    g_inputBinding:beginActionEventsModification(context)
    for index, input in ipairs(PlaceableFarmopolyTable.INPUTS) do
        local inputAction = InputAction[input.action]
        if inputAction ~= nil then
            local _, eventId = g_inputBinding:registerActionEvent(inputAction, self, PlaceableFarmopolyTable.onFarmopolyInput, false, true, false, true, index)
            if eventId ~= nil then
                g_inputBinding:setActionEventTextPriority(eventId, GS_PRIO_HIGH)
                spec.actionEvents[index] = eventId
            end
        end
    end
    g_inputBinding:endActionEventsModification()

    self:farmopolyValidateSelection()
    self:farmopolyRefreshActionEvents()
end

function PlaceableFarmopolyTable:farmopolyLeaveTableMode()
    local spec = getSpec(self)
    if not spec.inTableMode then
        return
    end
    g_inputBinding:removeActionEventsByTarget(self)
    g_inputBinding:revertContext(true)
    spec.actionEvents = {}
    spec.inTableMode = false
    spec.confirmInput = nil
    if FarmopolyMain.activeTable == self then
        FarmopolyMain.activeTable = nil
    end
end

--- Für welchen Platz handelt dieser Client?
--- MP: der eigene Platz. Einzelspieler: der (einzige) Mensch am Tisch.
--- Alte Spielstände mit mehreren Menschen (Hotseat): Mensch mit Schulden, sonst der Mensch am Zug.
--- Helfer-Plätze werden nie lokal gesteuert.
function PlaceableFarmopolyTable:farmopolyGetLocalSeat()
    local spec = getSpec(self)
    local game = spec.game
    if FarmopolyUtil.isMultiplayer() then
        return game:getSeatByOwner(FarmopolyUtil.getUserInfo(nil).uniqueId)
    end
    local humanSeat, humans = nil, 0
    for i, player in ipairs(game.players) do
        if not player.isBot then
            humans = humans + 1
            humanSeat = humanSeat or i
        end
    end
    if humans <= 1 then
        return humanSeat
    end
    if game.status == FarmopolyGame.STATUS_RUNNING then
        for i, player in ipairs(game.players) do
            if not player.isBot and not player.bankrupt and player.money < 0 then
                return i
            end
        end
        local current = game.players[game.current]
        if current ~= nil and not current.isBot then
            return game.current
        end
        return nil
    end
    for i = #game.players, 1, -1 do
        if not game.players[i].isBot then
            return i
        end
    end
    return nil
end

function PlaceableFarmopolyTable:farmopolyGetSelectable()
    local seat = self:farmopolyGetLocalSeat()
    if seat == nil then
        return {}
    end
    return getSpec(self).game:getOwnedPositions(seat)
end

function PlaceableFarmopolyTable:farmopolyValidateSelection()
    local spec = getSpec(self)
    local list = self:farmopolyGetSelectable()
    if #list == 0 then
        spec.selectedPos = nil
        return
    end
    for _, pos in ipairs(list) do
        if pos == spec.selectedPos then
            return
        end
    end
    spec.selectedPos = list[1]
end

function PlaceableFarmopolyTable:farmopolyMoveSelection(direction)
    local spec = getSpec(self)
    local list = self:farmopolyGetSelectable()
    if #list == 0 then
        spec.selectedPos = nil
        return
    end
    local index = 1
    for i, pos in ipairs(list) do
        if pos == spec.selectedPos then
            index = i
        end
    end
    index = (index - 1 + direction) % #list + 1
    spec.selectedPos = list[index]
    self:farmopolyRefreshActionEvents()
end

function PlaceableFarmopolyTable:farmopolyRefreshActionEvents()
    local spec = getSpec(self)
    if not spec.inTableMode then
        return
    end
    local game = spec.game
    local seat = self:farmopolyGetLocalSeat()
    local actor = FarmopolyUtil.getUserInfo(nil)
    local allowed = game:getAllowedActions(seat, spec.selectedPos, actor)
    local hasSelection = #self:farmopolyGetSelectable() > 1

    for index, input in ipairs(PlaceableFarmopolyTable.INPUTS) do
        local eventId = spec.actionEvents[index]
        if eventId ~= nil then
            local active
            if input.game ~= nil then
                active = allowed[FarmopolyGame.ACTION[input.game]] == true
            elseif input.ui == "selectPrev" or input.ui == "selectNext" then
                active = hasSelection
            else
                active = true
            end
            g_inputBinding:setActionEventActive(eventId, active)
            g_inputBinding:setActionEventTextVisibility(eventId, active)

            -- Texte mit Kontext
            local label = nil
            if input.game == "BUY" and game.pendingBuy >= 0 then
                label = string.format("%s (%s)", FarmopolyUtil.getText("input_FARMOPOLY_BUY", "Kaufen"),
                    FarmopolyText.formatMoney(game:getField(game.pendingBuy).price))
            elseif input.game == "MORTGAGE" and spec.selectedPos ~= nil and game:getFieldState(spec.selectedPos).mortgaged then
                label = FarmopolyUtil.getText("farmopoly_text_unmortgage", "Hypothek ablösen")
            elseif input.game == "GIVE_UP" and game.status == FarmopolyGame.STATUS_LOBBY then
                label = FarmopolyUtil.getText("farmopoly_text_leaveSeat", "Platz verlassen")
            end
            if label ~= nil then
                g_inputBinding:setActionEventText(eventId, label)
            else
                g_inputBinding:setActionEventText(eventId, FarmopolyUtil.getText("input_" .. input.action, input.action))
            end
        end
    end
end

function PlaceableFarmopolyTable:onFarmopolyInput(actionName, inputValue, callbackState, isAnalog)
    local spec = getSpec(self)
    local input = PlaceableFarmopolyTable.INPUTS[callbackState]
    if input == nil then
        return
    end

    if input.ui == "leave" then
        self:farmopolyLeaveTableMode()
        return
    elseif input.ui == "selectPrev" then
        self:farmopolyMoveSelection(-1)
        return
    elseif input.ui == "selectNext" then
        self:farmopolyMoveSelection(1)
        return
    end

    -- Aufgeben/Abräumen im laufenden Spiel nur mit zweitem Tastendruck
    if input.confirm and spec.game.status == FarmopolyGame.STATUS_RUNNING then
        local now = g_time or 0
        if spec.confirmInput ~= callbackState or now > spec.confirmUntil then
            spec.confirmInput = callbackState
            spec.confirmUntil = now + PlaceableFarmopolyTable.CONFIRM_TIME
            if spec.hud ~= nil then
                spec.hud:showNotice("farmopoly_notice_confirm")
            end
            return
        end
        spec.confirmInput = nil
    end

    local seat = self:farmopolyGetLocalSeat() or 0
    local arg = -1
    if input.needsSelection then
        arg = spec.selectedPos or -1
    end
    FarmopolyActionEvent.send(self, FarmopolyGame.ACTION[input.game], seat, arg)
end

--- Client: große Meldungen aus dem Unterschied zum letzten Zustand ableiten
function PlaceableFarmopolyTable:farmopolyCheckPopups()
    local spec = getSpec(self)
    local hud = spec.hud
    local game = spec.game
    if hud == nil then
        return
    end
    local snapshot = {
        status = game.status, turn = game.turn, current = game.current, winner = game.winner,
        rollCount = game.rollCount, cardCount = game.cardCount, players = {},
    }
    for i, player in ipairs(game.players) do
        snapshot.players[i] = { inJail = player.inJail, bankrupt = player.bankrupt }
    end
    local prev = spec.lastSnapshot
    spec.lastSnapshot = snapshot
    if prev == nil then
        return -- erster Zustand (Laden/Beitreten): nichts nachholen
    end

    local T = FarmopolyText
    local C = FarmopolyHud.COLOR
    local isMP = FarmopolyUtil.isMultiplayer()
    local mySeat = isMP and game:getSeatByOwner(FarmopolyUtil.getUserInfo(nil).uniqueId) or nil
    local humans = 0
    for _, player in ipairs(game.players) do
        if not player.isBot then
            humans = humans + 1
        end
    end
    local function isLocal(seat)
        local player = game.players[seat]
        if player == nil or player.isBot then
            return false
        end
        return not isMP or seat == mySeat
    end
    -- Zuschauer ohne Platz bekommen Meldungen nur, wenn sie gerade am Tisch sitzen
    if isMP and mySeat == nil and not spec.inTableMode then
        return
    end

    if game.cardCount > prev.cardCount and game.lastCard ~= "" then
        local card = FarmopolyHud.findCard(game, game.lastCard)
        if card ~= nil then
            local drawer = game.players[game.current]
            hud:addPopup(card.title, card.text, card.color, (drawer ~= nil and drawer.isBot) and 3500 or 5000)
        end
    end
    for seat in ipairs(game.players) do
        local before = prev.players[seat]
        local player = game.players[seat]
        if before ~= nil and isLocal(seat) then
            if player.inJail and not before.inJail then
                hud:addPopup(T.t("farmopoly_popup_jail"), T.t("farmopoly_popup_jailText"), C.red, 3000)
            end
            if player.bankrupt and not before.bankrupt then
                hud:addPopup(T.t("farmopoly_popup_bankrupt"), T.t("farmopoly_popup_bankruptText"), C.red, 3500)
            end
        end
    end
    if game.status == FarmopolyGame.STATUS_RUNNING then
        if game.rollCount > prev.rollCount and game.dice1 == game.dice2 and game.phase == FarmopolyGame.PHASE_ROLL
            and game.turn == prev.turn and isLocal(game.current) then
            hud:addPopup(T.t("farmopoly_popup_doubles"), T.t("farmopoly_popup_doublesText"), C.green, 2200)
        end
        if (game.turn ~= prev.turn or prev.status ~= FarmopolyGame.STATUS_RUNNING) and isLocal(game.current) then
            if not isMP and humans > 1 then
                hud:addPopup(T.t("farmopoly_popup_playerTurn", T.playerName(game.players[game.current].name)), nil, C.gold, 2200)
            else
                hud:addPopup(T.t("farmopoly_popup_yourTurn"), nil, C.gold, 2200)
            end
        end
    end
    if game.status == FarmopolyGame.STATUS_FINISHED and prev.status ~= FarmopolyGame.STATUS_FINISHED and game.winner > 0 then
        local winnerIsMe = isLocal(game.winner) and (isMP or humans == 1)
        local title = winnerIsMe and T.t("farmopoly_popup_youWin") or T.t("farmopoly_popup_winner", T.playerName(game.players[game.winner].name))
        hud:addPopup(title, T.t("farmopoly_popup_gameOver"), C.gold, 6000)
    end
end

function PlaceableFarmopolyTable:farmopolyDrawPopups()
    local spec = getSpec(self)
    if spec.hud ~= nil and spec.hud:hasPopups() then
        spec.hud:drawPopups()
    end
end

function PlaceableFarmopolyTable:farmopolyDraw()
    local spec = getSpec(self)
    if spec.hud ~= nil and spec.inTableMode then
        spec.hud:draw(spec.game, self:farmopolyGetLocalSeat(), spec.selectedPos)
    end
end

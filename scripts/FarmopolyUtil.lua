-- Farmopoly – kleine Helfer für Engine/Netzwerk
-- Alle Zugriffe auf FS-APIs, die sich zwischen Versionen ändern können, laufen hier zentral und defensiv.

FarmopolyUtil = {}

function FarmopolyUtil.isMultiplayer()
    local mission = g_currentMission
    return mission ~= nil and mission.missionDynamicInfo ~= nil and mission.missionDynamicInfo.isMultiplayer == true
end

local function validName(name)
    if type(name) ~= "string" then
        return nil
    end
    name = name:match("^%s*(.-)%s*$")
    if name == "" or name == "Server" then
        return nil
    end
    return name
end

--- Wer handelt? connection == nil bedeutet: lokaler Spieler (Einzelspieler oder Host).
function FarmopolyUtil.getUserInfo(connection)
    local info = {
        uniqueId = "local",
        name = "Spieler",
        isMaster = true,
        isSingleplayer = not FarmopolyUtil.isMultiplayer(),
    }
    local mission = g_currentMission
    if mission == nil then
        return info
    end

    local userManager = mission.userManager
    local user = nil
    if userManager ~= nil then
        if connection ~= nil then
            if userManager.getUserByConnection ~= nil then
                user = userManager:getUserByConnection(connection)
            end
        elseif mission.playerUserId ~= nil and userManager.getUserByUserId ~= nil then
            user = userManager:getUserByUserId(mission.playerUserId)
        end
    end

    if user ~= nil then
        if user.getUniqueUserId ~= nil then
            info.uniqueId = user:getUniqueUserId() or info.uniqueId
        end
        if user.getNickname ~= nil then
            info.name = user:getNickname() or info.name
        end
        if user.getIsMasterUser ~= nil then
            info.isMaster = user:getIsMasterUser() == true
        elseif connection ~= nil then
            info.isMaster = false
        end
    elseif connection ~= nil then
        info.isMaster = false
    end

    -- Lokaler Spieler: im Einzelspieler liefert der UserManager „Server“, deshalb den Spielernamen
    -- aus den Spieleinstellungen (Mehrspieler-Name) bzw. dem Plattform-Namen nehmen
    if connection == nil then
        local nickname = FarmopolyUtil.getLocalNickname()
        if nickname ~= nil then
            info.name = nickname
        end
    end
    -- nie „Server“ am Tisch: dann lieber übersetztes „Spieler“ / „Player“
    if validName(info.name) == nil then
        info.name = "#player"
    end
    return info
end


--- Name des Spielers an diesem PC, nil wenn keiner gefunden wird
function FarmopolyUtil.getLocalNickname()
    -- 1. Mehrspieler-Name aus den Spieleinstellungen
    if g_gameSettings ~= nil and g_gameSettings.getValue ~= nil and GameSettings ~= nil and GameSettings.SETTING ~= nil
        and GameSettings.SETTING.ONLINE_PRESENCE_NAME ~= nil then
        local name = validName(g_gameSettings:getValue(GameSettings.SETTING.ONLINE_PRESENCE_NAME))
        if name ~= nil then
            return name
        end
    end
    -- 2. Name der Mission bzw. der eigenen Spielfigur
    if g_currentMission ~= nil then
        local name = validName(g_currentMission.playerNickname)
        if name ~= nil then
            return name
        end
    end
    if g_localPlayer ~= nil and g_localPlayer.getNickname ~= nil then
        return validName(g_localPlayer:getNickname())
    end
    return nil
end

--- Spielfigur zu einer Verbindung (nil = lokaler Spieler). nil, wenn keine gefunden wird.
function FarmopolyUtil.getPlayer(connection)
    local mission = g_currentMission
    if connection == nil then
        return g_localPlayer
    end
    if mission == nil then
        return nil
    end
    if mission.playerSystem ~= nil and mission.playerSystem.getPlayerByConnection ~= nil then
        local player = mission.playerSystem:getPlayerByConnection(connection)
        if player ~= nil then
            return player
        end
    end
    if mission.connectionsToPlayer ~= nil then
        return mission.connectionsToPlayer[connection]
    end
    return nil
end

--- Position der Spielfigur zu Fuß.
--- Rückgabe: x, y, z – oder false, wenn sie in einem Fahrzeug sitzt – oder nil, wenn unbekannt.
function FarmopolyUtil.getPlayerPosition(player)
    if player == nil then
        return nil
    end
    if player.getCurrentVehicle ~= nil and player:getCurrentVehicle() ~= nil then
        return false
    end
    if player.getPosition ~= nil then
        local x, y, z = player:getPosition()
        if x ~= nil and y ~= nil and z ~= nil then
            return x, y, z
        end
    end
    if player.rootNode ~= nil and player.rootNode ~= 0 then
        return getWorldTranslation(player.rootNode)
    end
    return nil
end

function FarmopolyUtil.getText(key, fallback)
    local text = FarmopolyText.get(key)
    if text == key and fallback ~= nil then
        return fallback
    end
    return text
end

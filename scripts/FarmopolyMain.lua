-- Farmopoly – globaler Einstieg: zeichnet das HUD des Tisches, an dem der lokale Spieler gerade sitzt

FarmopolyMain = {}
FarmopolyMain.MOD_NAME = g_currentModName
FarmopolyMain.MOD_DIR = g_currentModDirectory
FarmopolyMain.activeTable = nil
FarmopolyMain.serverTables = {} -- Tische, deren Helfer der Server steuert
FarmopolyMain.clientTables = {} -- Tische, deren große Meldungen dieser Client zeigt

function FarmopolyMain:loadMap(filename)
    FarmopolyMain.activeTable = nil
end

function FarmopolyMain:deleteMap()
    FarmopolyMain.activeTable = nil
    FarmopolyMain.serverTables = {}
    FarmopolyMain.clientTables = {}
end

function FarmopolyMain:update(dt)
    for placeable in pairs(FarmopolyMain.serverTables) do
        placeable:farmopolyUpdateBots(dt)
    end
    local activeTable = FarmopolyMain.activeTable
    if activeTable ~= nil and activeTable.farmopolyCheckTableDistance ~= nil then
        activeTable:farmopolyCheckTableDistance()
    end
end

function FarmopolyMain:draw()
    local activeTable = FarmopolyMain.activeTable
    if activeTable ~= nil and activeTable.farmopolyDraw ~= nil then
        activeTable:farmopolyDraw()
    end
    -- große Meldungen („Du bist dran!“) auch, wenn man gerade nicht am Tisch sitzt
    for placeable in pairs(FarmopolyMain.clientTables) do
        if placeable ~= activeTable then
            placeable:farmopolyDrawPopups()
        end
    end
end

addModEventListener(FarmopolyMain)

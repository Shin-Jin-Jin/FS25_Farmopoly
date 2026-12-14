-- Farmopoly – Brettdaten (Landwirtschafts-Simulator Community Edition)
-- Reine Daten, keine Engine-Aufrufe. Preise wie auf dem gedruckten Brett (klassisch x 1.000).
-- Angezeigte Namen und Kartentexte stehen in l10n/l10n_<sprache>.xml (farmopoly_field_XX, farmopoly_card_<id>);
-- name/short hier sind nur interne Bezeichnungen.
-- Positionen 0–39 im Uhrzeigersinn ab LOS; fields[pos + 1] ist das Feld an Position pos.

FarmopolyBoard = {}

FarmopolyBoard.startMoney = 1500000
FarmopolyBoard.salary     = 200000   -- über LOS
FarmopolyBoard.jailFine   = 50000    -- Freikauf aus der ModHub-Testphase
FarmopolyBoard.jailPosition = 10
FarmopolyBoard.maxBuildings = 5      -- 4 Scheunen + 1 Gutshof

FarmopolyBoard.tokens = { "Moai", "Pferd", "Traktor", "Kuh", "Maehdrescher", "Schwein" }

FarmopolyBoard.groups = {
    brown     = { title = "Braun",      color = { 0.45, 0.27, 0.13 } },
    lightblue = { title = "Hellblau",   color = { 0.62, 0.82, 0.94 } },
    pink      = { title = "Rosa",       color = { 0.84, 0.25, 0.55 } },
    orange    = { title = "Orange",     color = { 0.95, 0.55, 0.10 } },
    red       = { title = "Rot",        color = { 0.84, 0.15, 0.18 } },
    yellow    = { title = "Gelb",       color = { 0.96, 0.82, 0.12 } },
    green     = { title = "Grün",       color = { 0.10, 0.58, 0.25 } },
    darkblue  = { title = "Dunkelblau", color = { 0.12, 0.31, 0.61 } },
}

local function street(name, short, group, price, buildCost, rents)
    return { type = "street", name = name, short = short, group = group, price = price, buildCost = buildCost, rents = rents }
end
local function station(name, short)
    return { type = "station", name = name, short = short, price = 200000 }
end
local function utility(name, short)
    return { type = "utility", name = name, short = short, price = 150000 }
end
local function card(deck)
    local title = deck == "ereignis" and "Ereignis" or "Gemeinschaft"
    return { type = "card", name = title, short = title, deck = deck }
end

-- Mieten: { ohne, 1 Scheune, 2, 3, 4, Gutshof }
FarmopolyBoard.fields = {
    --[[ 0]] { type = "start",    name = "Farm gestartet",        short = "LOS" },
    --[[ 1]] street("LS08", "LS08", "brown", 60000, 50000, { 2000, 10000, 30000, 90000, 160000, 250000 }),
    --[[ 2]] card("gemeinschaft"),
    --[[ 3]] street("LS09", "LS09", "brown", 60000, 50000, { 4000, 20000, 60000, 180000, 320000, 450000 }),
    --[[ 4]] { type = "tax", name = "Pachtzahlung", short = "Pacht", amount = 200000 },
    --[[ 5]] station("ModHub Upload Center", "Upload"),
    --[[ 6]] street("LS11", "LS11", "lightblue", 100000, 50000, { 6000, 30000, 90000, 270000, 400000, 550000 }),
    --[[ 7]] card("ereignis"),
    --[[ 8]] street("LS13", "LS13", "lightblue", 100000, 50000, { 6000, 30000, 90000, 270000, 400000, 550000 }),
    --[[ 9]] street("LS15", "LS15", "lightblue", 120000, 50000, { 8000, 40000, 100000, 300000, 450000, 600000 }),
    --[[10]] { type = "jail",     name = "ModHub-Testphase",      short = "Test" },
    --[[11]] street("Mr.-Marcel-5-Allee", "Marcel", "pink", 140000, 100000, { 10000, 50000, 150000, 450000, 625000, 750000 }),
    --[[12]] utility("Biogasanlage", "BGA"),
    --[[13]] street("Benni-Straße", "Benni", "pink", 140000, 100000, { 10000, 50000, 150000, 450000, 625000, 750000 }),
    --[[14]] street("Chaki-Weg", "Chaki", "pink", 160000, 100000, { 12000, 60000, 180000, 500000, 700000, 900000 }),
    --[[15]] station("Dedicated Server Bahnhof", "DediBhf"),
    --[[16]] street("LS17", "LS17", "orange", 180000, 100000, { 14000, 70000, 200000, 550000, 750000, 950000 }),
    --[[17]] card("gemeinschaft"),
    --[[18]] street("LS19", "LS19", "orange", 180000, 100000, { 14000, 70000, 200000, 550000, 750000, 950000 }),
    --[[19]] street("LS22", "LS22", "orange", 200000, 100000, { 16000, 80000, 220000, 600000, 800000, 1000000 }),
    --[[20]] { type = "parking",  name = "BGA-Pause",             short = "Pause" },
    --[[21]] street("Amboss-Platz", "Amboss", "red", 220000, 150000, { 18000, 90000, 250000, 700000, 875000, 1050000 }),
    --[[22]] card("ereignis"),
    --[[23]] street("Stefan-Maurus-Ring", "Maurus", "red", 220000, 150000, { 18000, 90000, 250000, 700000, 875000, 1050000 }),
    --[[24]] street("Christian-Ammann-Boulevard", "Ammann", "red", 240000, 150000, { 20000, 100000, 300000, 750000, 925000, 1100000 }),
    --[[25]] station("GDN Hauptbahnhof", "GDN Hbf"),
    --[[26]] street("Elmcreek", "Elmcreek", "yellow", 260000, 150000, { 22000, 110000, 330000, 800000, 975000, 1150000 }),
    --[[27]] street("Haut-Beyleron", "Beyleron", "yellow", 260000, 150000, { 22000, 110000, 330000, 800000, 975000, 1150000 }),
    --[[28]] utility("Fendt Werk", "Fendt"),
    --[[29]] street("Erlengrat", "Erlengrat", "yellow", 280000, 150000, { 24000, 120000, 360000, 850000, 1025000, 1200000 }),
    --[[30]] { type = "gotojail", name = "Mod eingereicht", short = "Review" },
    --[[31]] street("ModHub-Zentrum", "ModHub", "green", 300000, 200000, { 26000, 130000, 390000, 900000, 1100000, 1275000 }),
    --[[32]] street("Barnyard Meetup", "Barnyard", "green", 300000, 200000, { 26000, 130000, 390000, 900000, 1100000, 1275000 }),
    --[[33]] card("gemeinschaft"),
    --[[34]] street("FarmCon Arena", "FarmCon", "green", 320000, 200000, { 28000, 150000, 450000, 1000000, 1200000, 1400000 }),
    --[[35]] station("TestRunner Terminal", "TestRun"),
    --[[36]] card("ereignis"),
    --[[37]] street("GIANTS Engine", "Engine", "darkblue", 350000, 200000, { 35000, 175000, 500000, 1100000, 1300000, 1500000 }),
    --[[38]] { type = "tax", name = "Reparaturkosten", short = "Reparatur", amount = 100000 },
    --[[39]] street("GIANTS Software HQ", "GIANTS HQ", "darkblue", 400000, 200000, { 50000, 200000, 600000, 1400000, 1700000, 2000000 }),
}

-- Bahnhöfe: Miete je nach Anzahl im Besitz; Werke: Faktor x Augenzahl
FarmopolyBoard.stationRents = { 25000, 50000, 100000, 200000 }
FarmopolyBoard.utilityFactors = { 4000, 10000 }

FarmopolyBoard.deckNames = { "ereignis", "gemeinschaft" }

-- Kartenwirkungen:
--   money (amount +/-), collectEach (von jedem Mitspieler), payEach (an jeden Mitspieler),
--   move (steps +/-), moveTo (target), nearest (fieldType), jail, skip (Runde aussetzen)
-- Die 3 legendären Karten liegen im Ereignis-Stapel. Zum Verschieben einfach die Einträge umhängen.
-- Texte: farmopoly_card_<id> in den l10n-Dateien.
FarmopolyBoard.decks = {
    ereignis = {
        { id = "E01", effect = "money", amount = 100000 },
        { id = "E02", effect = "move", steps = 3 },
        { id = "E03", effect = "collectEach", amount = 25000 },
        { id = "E04", effect = "money", amount = 150000 },
        { id = "E05", effect = "money", amount = -50000 },
        { id = "E06", effect = "skip" },
        { id = "E07", effect = "nearest", fieldType = "station" },
        { id = "E08", effect = "money", amount = -75000 },
        { id = "E09", effect = "money", amount = 200000 },
        { id = "E10", effect = "jail" },
        { id = "E11", effect = "money", amount = 100000 },
        { id = "E12", effect = "money", amount = 150000 },
        { id = "E13", effect = "money", amount = -100000 },
        { id = "E14", effect = "collectEach", amount = 50000 },
        { id = "E15", effect = "money", amount = -50000 },
        { id = "E16", effect = "money", amount = 125000 },
        { id = "L1", legendary = true, effect = "money", amount = 500000 },
        { id = "L2", legendary = true, effect = "collectEach", amount = 100000 },
        { id = "L3", legendary = true, effect = "jail" },
    },
    gemeinschaft = {
        { id = "G01", effect = "moveTo", target = 0 },
        { id = "G02", effect = "money", amount = 100000 },
        { id = "G03", effect = "money", amount = 50000 },
        { id = "G04", effect = "money", amount = -25000 },
        { id = "G05", effect = "money", amount = 200000 },
        { id = "G06", effect = "money", amount = 75000 },
        { id = "G07", effect = "money", amount = -75000 },
        { id = "G08", effect = "money", amount = 50000 },
        { id = "G09", effect = "money", amount = -25000 },
        { id = "G10", effect = "money", amount = 150000 },
        { id = "G11", effect = "money", amount = 100000 },
        { id = "G12", effect = "move", steps = -3 },
        { id = "G13", effect = "money", amount = 75000 },
        { id = "G14", effect = "collectEach", amount = 25000 },
        { id = "G15", effect = "skip" },
        { id = "G16", effect = "money", amount = 50000 },
    },
}

-- Abgeleitete Daten (Farbgruppen -> Positionen)
FarmopolyBoard.groupPositions = {}
for i, field in ipairs(FarmopolyBoard.fields) do
    if field.group ~= nil then
        local list = FarmopolyBoard.groupPositions[field.group]
        if list == nil then
            list = {}
            FarmopolyBoard.groupPositions[field.group] = list
        end
        table.insert(list, i - 1)
    end
end

return FarmopolyBoard

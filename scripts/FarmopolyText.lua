-- Farmopoly – Texte und Übersetzungen
-- Der Server speichert Meldungen nicht als fertigen Text, sondern als Schlüssel + Argumente
-- (z. B. "farmopoly_log_buy␟p:Florian␟f:3␟m:60000"). Jeder Client setzt sie in SEINER Sprache zusammen.
-- Texte kommen aus l10n/l10n_<sprache>.xml über g_i18n; ohne Spiel (Tests) aus FarmopolyText.texts.
--
-- Argument-Typen:  p: Spielername (Bots: "#bot:<n>")   f: Feldposition   m: Geldbetrag
--                  k: weiterer Textschlüssel           n:/s: unverändert

FarmopolyText = {}
FarmopolyText.SEP = "\031"
FarmopolyText.texts = nil -- nur für Tests: { key = "Text" }

local unpackArgs = unpack or table.unpack

function FarmopolyText.get(key)
    if g_i18n ~= nil and g_i18n.hasText ~= nil and g_i18n:hasText(key) then
        return g_i18n:getText(key)
    end
    if FarmopolyText.texts ~= nil and FarmopolyText.texts[key] ~= nil then
        return FarmopolyText.texts[key]
    end
    return key
end

--- Text mit %s-Platzhaltern füllen (%% = Prozentzeichen). Eigene Ersetzung statt string.format,
--- damit eine kaputte Übersetzung nie einen Lua-Fehler auslöst.
function FarmopolyText.fill(pattern, ...)
    pattern = tostring(pattern)
    local args, n, i = { ... }, select("#", ...), 0
    local result = pattern:gsub("%%(.?)", function(c)
        if c == "s" then
            i = i + 1
            return i <= n and tostring(args[i]) or ""
        elseif c == "%" then
            return "%"
        end
        return "%" .. c
    end)
    return result
end

function FarmopolyText.t(key, ...)
    return FarmopolyText.fill(FarmopolyText.get(key), ...)
end

-- Argument-Bausteine für Meldungen
function FarmopolyText.P(name) return "p:" .. tostring(name) end
function FarmopolyText.F(pos) return "f:" .. tostring(pos) end
function FarmopolyText.M(value) return "m:" .. tostring(math.floor(value)) end
function FarmopolyText.K(key) return "k:" .. key end
function FarmopolyText.N(value) return "n:" .. tostring(value) end

--- Meldung kodieren: msg("farmopoly_log_buy", P(name), F(pos), M(price))
function FarmopolyText.msg(key, ...)
    local parts = { key }
    for i = 1, select("#", ...) do
        parts[#parts + 1] = tostring((select(i, ...)))
    end
    return table.concat(parts, FarmopolyText.SEP)
end

function FarmopolyText.formatMoney(value)
    local sep = FarmopolyText.get("farmopoly_thousandsSep")
    if sep == "farmopoly_thousandsSep" then
        sep = "."
    end
    local pattern = FarmopolyText.get("farmopoly_moneyFormat")
    if pattern == "farmopoly_moneyFormat" then
        pattern = "%s €"
    end
    local negative = value < 0
    local s = tostring(math.floor(math.abs(value) + 0.5))
    s = s:reverse():gsub("(%d%d%d)", "%1" .. sep:gsub("%%", "%%%%")):reverse()
    if s:sub(1, #sep) == sep then
        s = s:sub(#sep + 1)
    end
    return (negative and "-" or "") .. FarmopolyText.fill(pattern, s)
end

function FarmopolyText.playerName(name)
    local botNumber = tostring(name):match("^#bot:(%d+)$")
    if botNumber ~= nil then
        return FarmopolyText.t("farmopoly_botName", botNumber)
    end
    if name == "#player" then
        return FarmopolyText.get("farmopoly_playerName")
    end
    return tostring(name)
end

function FarmopolyText.fieldName(pos)
    return FarmopolyText.get(string.format("farmopoly_field_%02d", tonumber(pos) or 0))
end

function FarmopolyText.cardText(id)
    return FarmopolyText.get("farmopoly_card_" .. id)
end

function FarmopolyText.formatArg(arg)
    local kind, value = arg:match("^(%a):(.*)$")
    if kind == "p" then
        return FarmopolyText.playerName(value)
    elseif kind == "f" then
        return FarmopolyText.fieldName(value)
    elseif kind == "m" then
        return FarmopolyText.formatMoney(tonumber(value) or 0)
    elseif kind == "k" then
        return FarmopolyText.get(value)
    elseif kind == "n" or kind == "s" then
        return value
    end
    return arg
end

--- Kodierte Meldung -> Text in der Sprache des Spielers
function FarmopolyText.format(encoded)
    if encoded == nil then
        return ""
    end
    local parts = {}
    for part in (encoded .. FarmopolyText.SEP):gmatch("(.-)" .. FarmopolyText.SEP) do
        parts[#parts + 1] = part
    end
    local args = {}
    for i = 2, #parts do
        args[#args + 1] = FarmopolyText.formatArg(parts[i])
    end
    return FarmopolyText.fill(FarmopolyText.get(parts[1]), unpackArgs(args))
end

return FarmopolyText

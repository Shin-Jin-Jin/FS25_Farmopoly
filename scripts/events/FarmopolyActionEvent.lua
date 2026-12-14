-- Farmopoly – Client -> Server: „Ich möchte Aktion X für Platz Y ausführen“
-- Der Server prüft Rechte und Regeln selbst (FarmopolyGame:checkAction), Clients entscheiden nichts.

FarmopolyActionEvent = {}
local FarmopolyActionEvent_mt = Class(FarmopolyActionEvent, Event)
InitEventClass(FarmopolyActionEvent, "FarmopolyActionEvent")

function FarmopolyActionEvent.emptyNew()
    return Event.new(FarmopolyActionEvent_mt)
end

function FarmopolyActionEvent.new(placeable, action, seat, arg)
    local self = FarmopolyActionEvent.emptyNew()
    self.placeable = placeable
    self.action = action
    self.seat = seat or 0
    self.arg = arg or -1
    return self
end

function FarmopolyActionEvent:readStream(streamId, connection)
    self.placeable = NetworkUtil.readNodeObject(streamId)
    self.action = streamReadUInt8(streamId)
    self.seat = streamReadUInt8(streamId)
    self.arg = streamReadInt8(streamId)
    self:run(connection)
end

function FarmopolyActionEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.placeable)
    streamWriteUInt8(streamId, self.action)
    streamWriteUInt8(streamId, self.seat)
    streamWriteInt8(streamId, self.arg)
end

function FarmopolyActionEvent:run(connection)
    -- nur auf dem Server ausführen (Verbindung kommt von einem Client)
    if not connection:getIsServer() and self.placeable ~= nil and self.placeable.farmopolyHandleAction ~= nil then
        self.placeable:farmopolyHandleAction(self.action, self.seat, self.arg, connection)
    end
end

--- Vom Client aufrufen. Auf Server/Host/Einzelspieler wird direkt ausgeführt.
function FarmopolyActionEvent.send(placeable, action, seat, arg)
    if g_server ~= nil then
        placeable:farmopolyHandleAction(action, seat or 0, arg or -1, nil)
    else
        g_client:getServerConnection():sendEvent(FarmopolyActionEvent.new(placeable, action, seat, arg))
    end
end

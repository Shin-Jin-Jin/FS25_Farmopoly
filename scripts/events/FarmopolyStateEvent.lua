-- Farmopoly – Server -> Client: kompletter Spielzustand (klein, ca. 1–2 KB) plus optionaler Hinweis
-- Nach jeder gültigen Aktion an alle, bei abgelehnten Aktionen nur an den Auslöser (mit Hinweis).

FarmopolyStateEvent = {}
local FarmopolyStateEvent_mt = Class(FarmopolyStateEvent, Event)
InitEventClass(FarmopolyStateEvent, "FarmopolyStateEvent")

function FarmopolyStateEvent.emptyNew()
    return Event.new(FarmopolyStateEvent_mt)
end

function FarmopolyStateEvent.new(placeable, state, notice)
    local self = FarmopolyStateEvent.emptyNew()
    self.placeable = placeable
    self.state = state
    self.notice = notice
    return self
end

function FarmopolyStateEvent:readStream(streamId, connection)
    self.placeable = NetworkUtil.readNodeObject(streamId)
    self.state = streamReadString(streamId)
    if streamReadBool(streamId) then
        self.notice = streamReadString(streamId)
    end
    self:run(connection)
end

function FarmopolyStateEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.placeable)
    streamWriteString(streamId, self.state)
    if streamWriteBool(streamId, self.notice ~= nil) then
        streamWriteString(streamId, self.notice)
    end
end

function FarmopolyStateEvent:run(connection)
    if connection:getIsServer() and self.placeable ~= nil and self.placeable.farmopolyApplyState ~= nil then
        self.placeable:farmopolyApplyState(self.state, self.notice)
    end
end

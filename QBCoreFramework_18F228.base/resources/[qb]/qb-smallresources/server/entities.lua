-- Blacklisting entities can just be handled entirely server side with onesync events
-- No need to run coroutines to supress or delete these when we can simply delete them before they spawn
AddEventHandler('entityCreating', function(handle)
    local entityModel = GetEntityModel(handle)

    -- 선누도: 은행 운송 중에는 경찰 NPC 추격조 (bnd_raid) 를 막지 않아요
    if Config.BlacklistedVehs[entityModel] or (Config.BlacklistedPeds[entityModel] and not GlobalState.bndHeistCops) then
        CancelEvent()
    end
end)

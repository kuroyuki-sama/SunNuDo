-- 선누도 그룹: 고용 제안 받기 (Y 수락 · N 거절)
local QBCore = exports['qb-core']:GetCoreObject()
local invite = nil

RegisterNetEvent('bnd_group:client:invite', function(d)
    invite = d
    PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true)
    QBCore.Functions.Notify(('%s %s에서 함께하자고 해요. [Y] 수락 · [N] 거절 (%d초)'):format(d.from or '', d.label or '그룹', d.seconds or 30), 'primary', (d.seconds or 30) * 1000)
    local untilT = GetGameTimer() + (d.seconds or 30) * 1000
    CreateThread(function()
        while invite == d and GetGameTimer() < untilT do
            if IsControlJustPressed(0, 246) then TriggerServerEvent('bnd_group:server:inviteAnswer', d.id, true) invite = nil break end   -- Y
            if IsControlJustPressed(0, 306) then TriggerServerEvent('bnd_group:server:inviteAnswer', d.id, false) invite = nil break end  -- N
            Wait(0)
        end
        if invite == d then invite = nil end
    end)
end)

-- 그룹 채팅 · 새 공지가 오면 MDT 를 새로 그려요
RegisterNetEvent('bnd_group:client:update', function(kind, data)
    if GetResourceState('bnd_mdt') == 'started' then TriggerEvent('bnd_mdt:client:groupUpdate', kind, data) end
    if kind == 'chat' and data and not data.mine then
        -- 휴대폰 앱 알림 (휴대폰이 닫혀 있으면 오른쪽 아래에서 쏙 올라와요)
        if GetResourceState('bnd_phone') == 'started' then
            exports.bnd_phone:AppNotify(data.biz and 'business' or 'group', ('💬 %s'):format(data.label or '그룹 채팅'), ('%s: %s'):format(data.name or '', data.text or ''))
        else
            QBCore.Functions.Notify(('💬 %s: %s'):format(data.name or '', data.text or ''), 'primary', 4000)
        end
    elseif kind == 'notice' and data then
        QBCore.Functions.Notify(('📢 새 공지 · %s'):format(data.title or ''), 'primary', 6000)
    end
end)

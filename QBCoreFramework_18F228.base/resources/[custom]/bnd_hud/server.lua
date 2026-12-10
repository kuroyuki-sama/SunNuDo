local QBCore = exports['qb-core']:GetCoreObject()

-- 배고픔 · 목마름 무한 (관리자 명령어)
--   /무한            나를 켜기 · 끄기
--   /무한 번호       그 사람을 켜기 · 끄기
--   /무한 all        지금 접속한 모두 켜기 · 끄기 (서버를 다시 켜면 풀려요)
local Inf = {}        -- citizenid → true
local AllOn = false

local function notify(src, msg, t) TriggerClientEvent('QBCore:Notify', src, msg, t or 'primary') end

local function fill(P)
    local m = P.PlayerData.metadata or {}
    if (m.hunger or 0) < 100 or (m.thirst or 0) < 100 then
        P.Functions.SetMetaData('hunger', 100)
        P.Functions.SetMetaData('thirst', 100)
        TriggerClientEvent('hud:client:UpdateNeeds', P.PlayerData.source, 100, 100)
    end
end

CreateThread(function()
    while true do
        Wait(3000)
        for _, P in pairs(QBCore.Functions.GetQBPlayers()) do
            if AllOn or Inf[P.PlayerData.citizenid] then fill(P) end
        end
    end
end)

local function toggle(src, args)
    local a = tostring(args[1] or '')
    if a == 'all' then
        AllOn = not AllOn
        for _, P in pairs(QBCore.Functions.GetQBPlayers()) do if AllOn then fill(P) end end
        return notify(src, AllOn and '모두 배고픔 · 목마름 무한을 켰어요.' or '모두 무한을 껐어요. (따로 켠 사람은 그대로예요)', 'success')
    end
    local target = tonumber(a) or src
    local P = QBCore.Functions.GetPlayer(target)
    if not P then return notify(src, '그 번호의 플레이어가 없어요.', 'error') end
    local cid = P.PlayerData.citizenid
    Inf[cid] = not Inf[cid] or nil
    if Inf[cid] then fill(P) end
    local name = (P.PlayerData.charinfo.lastname or '') .. (P.PlayerData.charinfo.firstname or '')
    notify(src, ('%s 님 배고픔 · 목마름 무한: %s'):format(name, Inf[cid] and '켜짐' or '꺼짐'), 'success')
    if target ~= src then notify(target, Inf[cid] and '배고픔 · 목마름이 무한이 됐어요.' or '배고픔 · 목마름 무한이 풀렸어요.', 'primary') end
end

local help = { { name = '번호', help = '비우면 나 · 플레이어 번호 · all = 모두' } }
QBCore.Commands.Add('무한', '배고픔 · 목마름 무한 켜기/끄기 (관리자)', help, false, toggle, 'admin')
QBCore.Commands.Add('infneeds', '배고픔 · 목마름 무한 켜기/끄기 (관리자)', help, false, toggle, 'admin')

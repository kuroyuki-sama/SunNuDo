-- bnd_work 서버 테스트
json = dofile('tests/lib_json.lua')
function CreateThread() end
function GetResourceState() return 'missing' end
local NOW = 1000
os.time = function() return NOW end
math.randomseed(3)

local Handlers, Callbacks, Commands, Log, KVP = {}, {}, {}, {}, {}
local Online, Pos, Ents = {}, {}, {}
function RegisterNetEvent(name, fn) if fn then Handlers[name] = fn end end
function AddEventHandler(name, fn) Handlers[name] = fn end
function TriggerClientEvent(name, target, ...) Log[#Log + 1] = { name = name, target = target, args = { ... } } end
function GetResourceKvpString(k) return KVP[k] end
function SetResourceKvp(k, v) KVP[k] = v end
function GetPlayerPed(src) return 'ped' .. src end
function GetEntityCoords(ent)
    if type(ent) == 'string' then local p = Pos[tonumber(ent:sub(4))] return { x = p[1], y = p[2], z = p[3] } end
    local e = Ents[ent] return { x = e.pos[1], y = e.pos[2], z = e.pos[3] }
end
function GetEntityHeading() return 90.0 end
function GetVehiclePedIsIn() return 0 end
function NetworkGetEntityFromNetworkId(id) return Ents[id] and id or 0 end
function DoesEntityExist(e) return Ents[e] ~= nil end
function GetEntityModel(e) return Ents[e].model end
function GetHashKey(s) return 'hash:' .. s end
function DeleteEntity(e) Ents[e] = nil end
function vector3(x, y, z) return { x = x, y = y, z = z } end
function vector4(x, y, z, w) return { x = x, y = y, z = z, w = w } end

local function mkPlayer(src, cid, cash, bank)
    local P = { PlayerData = { source = src, citizenid = cid, metadata = {}, money = { cash = cash or 0, bank = bank or 0 } } }
    P.Functions = {
        AddMoney = function(acc, amt) P.PlayerData.money[acc] = P.PlayerData.money[acc] + amt return true end,
        RemoveMoney = function(acc, amt) if P.PlayerData.money[acc] < amt then return false end P.PlayerData.money[acc] = P.PlayerData.money[acc] - amt return true end,
        SetMetaData = function(k, v) P.PlayerData.metadata[k] = v end,
    }
    Online[src] = P
    Pos[src] = { 0, 0, 0 }
    return P
end
local QB = { Functions = {}, Commands = {}, Shared = { Items = { stone = {}, copper_ore = {}, iron_ore = {}, gold_ore = {}, wood = {}, fishingrod = {}, apple = {}, beehive = {} } } }
local Inv = {}   -- [src] = { [item] = n }
local INV = {
    AddItem = function(_, src, item, n) Inv[src] = Inv[src] or {} Inv[src][item] = (Inv[src][item] or 0) + n return true end,
    GetItemCount = function(_, src, item) return (Inv[src] or {})[item] or 0 end,
    RemoveItem = function(_, src, item, n) local h = (Inv[src] or {})[item] or 0 if h < n then return false end Inv[src][item] = h - n return true end,
    HasItem = function(_, src, item, n) return ((Inv[src] or {})[item] or 0) >= (n or 1) end,
}
QB.Functions.GetPlayer = function(src) return Online[tonumber(src)] end
QB.Functions.CreateCallback = function(name, fn) Callbacks[name] = fn end
QB.Commands.Add = function(name, _, _, _, fn) Commands[name] = fn end
exports = setmetatable({}, { __call = function() end, __index = function(_, res)
    if res == 'qb-core' then return { GetCoreObject = function() return QB end } end
    if res == 'qb-inventory' then return INV end
end })

dofile('bnd_work/config.lua')
dofile('tests/old_scale.lua')(Config)
dofile('bnd_work/server/main.lua')

local pass, fail = 0, 0
local function check(cond, label) if cond then pass = pass + 1 else fail = fail + 1 print('FAIL: ' .. label) end end
local function fire(name, src, ...) source = src Handlers[name](...) source = nil end
local function notified(src, text)
    for i = #Log, 1, -1 do
        local e = Log[i]
        if e.name == 'QBCore:Notify' and e.target == src and tostring(e.args[1]):find(text, 1, true) then return true end
    end
    return false
end
local function at(src, c) Pos[src] = { c.x, c.y, c.z } end
local function c3(v) return { x = v.x, y = v.y, z = v.z } end


local P = mkPlayer(1, 'A', 100, 1000)
local L = Config.Jobs.logging
local c = c3(L.center)
at(1, c)
local woods, apples, hives, stings = 0, 0, 0, 0
local minW, maxW = 99, 0
for i = 1, 400 do
    NOW = NOW + 10
    local before = (Inv[1] or {}).wood or 0
    local nl = #Log
    fire('bnd_work:server:done', 1, 'logging', c)
    local got = ((Inv[1] or {}).wood or 0) - before
    if got < minW then minW = got end
    if got > maxW then maxW = got end
    for j = nl + 1, #Log do if Log[j].name == 'bnd_work:client:sting' then stings = stings + 1 end end
end
apples = (Inv[1] or {}).apple or 0
hives = (Inv[1] or {}).beehive or 0
check(minW == 1 and maxW == 2, '목재 1~2개 ' .. minW .. '~' .. maxW)
check(apples > 20 and apples < 70, '사과 약 10% ' .. apples)
check(hives > 40 and hives < 100, '벌집 약 15% (벌 든 것 포함) ' .. hives)
check(stings > 5 and stings < 40 and stings < hives, '벌 든 벌집 약 5% ' .. stings)
check(notified(1, '벌집에 벌이 들어있었다...앗 따가워!'), '따가워 알림')
-- 찍은 자리
P.PlayerData.permission = 'admin'
local spot = { x = c.x + 500, y = c.y + 500, z = c.z }
at(1, spot)
Commands['workspot'](1, { '벌목', 'add' })
check(WorkOverrides.logging and #WorkOverrides.logging.spots == 1, '자리 찍기')
NOW = NOW + 10
local w0 = Inv[1].wood
fire('bnd_work:server:done', 1, 'logging', spot)
check(Inv[1].wood > w0, '찍은 자리에서 벌목 됨 (일터 밖이어도)')
NOW = NOW + 10
at(1, c) w0 = Inv[1].wood
fire('bnd_work:server:done', 1, 'logging', c)
check(Inv[1].wood == w0, '찍은 자리가 있으면 다른 곳은 안 됨')
Commands['workspot'](1, { '벌목', 'clear' })
check(WorkOverrides.logging.spots == nil, '자리 모두 지우기')
-- 일 피로: 스트레스 100 이면 일 못 함
P.PlayerData.metadata.stress = 100
NOW = NOW + 10
local w1 = Inv[1].wood
at(1, c)
fire('bnd_work:server:done', 1, 'logging', c)
check(Inv[1].wood == w1 and notified(1, '너무 지쳤어요'), '지치면 벌목 못 함')
P.PlayerData.metadata.stress = 40
NOW = NOW + 10
fire('bnd_work:server:done', 1, 'logging', c)
check(Inv[1].wood > w1, '쉬고 나면 다시 됨')
-- 환경미화: 건마다 돈 대신 건수만 · 차 반납하면 정산 (20~25만원/건)
do
    local gh = WorkPlace('garbage').hub
    P.PlayerData.metadata.stress = 0
    at(1, gh)
    -- 한 번에 한 가지 일만: 방금 벌목했으면 환경미화를 바로 못 시작
    fire('bnd_work:server:routeStart', 1, 'garbage')
    check(notified(1, '방금까지 벌목 일을 했어요'), '방금 벌목 → 환경미화 바로 못 함')
    fire('bnd_work:server:clearLast', 1)   -- F5
    fire('bnd_work:server:routeStart', 1, 'garbage')
    fire('bnd_work:server:routeVehicle', 1, 77, 'WORK1234')
    local cash0 = P.PlayerData.money.cash
    local w1 = Inv[1].wood
    NOW = NOW + 200
    at(1, c)
    fire('bnd_work:server:done', 1, 'logging', c)
    at(1, gh)
    check(Inv[1].wood == w1 and notified(1, '환경미화 일을 하는 중이에요'), '환경미화 중엔 벌목 못 함')
    local s1 = { x = gh.x + 800, y = gh.y, z = gh.z }
    at(1, s1) NOW = NOW + 60
    fire('bnd_work:server:routeStop', 1, s1)
    local s2 = { x = gh.x + 800, y = gh.y + 900, z = gh.z }
    at(1, s2) NOW = NOW + 60
    fire('bnd_work:server:routeStop', 1, s2)
    check(P.PlayerData.money.cash == cash0, '환경미화: 건마다 돈 안 줌')
    local cnt, money
    for _, e in ipairs(Log) do if e.name == 'bnd_work:client:routeStats' then cnt, money = e.args[1], e.args[2] end end
    check(cnt == 2 and money == 0, '일 화면엔 건수만 (돈 숨김)')
    Ents[77] = { pos = { gh.x + 5, gh.y, gh.z }, model = 'hash:trash' }
    at(1, gh)
    fire('bnd_work:server:routeEnd', 1, 77)
    local got = P.PlayerData.money.cash - cash0
    local gp = Config.Jobs.garbage.pay
    check(got >= 2 * gp[1] and got <= 2 * gp[2], '차 반납 → 2건 정산 ' .. got)
end
-- 직장이 있는 사람은 출근 중엔 시민 업무 못 함 (퇴근하면 됨)
do
    local gh = WorkPlace('garbage').hub
    P.PlayerData.metadata.stress = 0
    P.PlayerData.job = { name = 'police', label = '경찰', onduty = true }
    at(1, gh)
    fire('bnd_work:server:routeStart', 1, 'garbage')
    check(notified(1, '출근 중에는 시민 업무'), '경찰 출근 중 → 환경미화 시작 막힘')
    P.PlayerData.job.onduty = false
    local _, why = WorkTired(1, true)
    check(why == nil, '퇴근하면 막지 않음')
    P.PlayerData.job = { name = 'unemployed', label = '시민', onduty = true }
    _, why = WorkTired(1, true)
    check(why == nil, '시민(무직)은 항상 가능')
end
print(('logging: %d passed, %d failed'):format(pass, fail))

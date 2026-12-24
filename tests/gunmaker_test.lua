-- bnd_gunmaker 서버 시험: 권한 · 제작 16종 · 환불 · 부품 호환 · 암시장 여러 개 사기. 실행: 저장소 맨 위에서 lua5.4 tests/gunmaker_test.lua
local R = 'QBCoreFramework_18F228.base/resources/'
local V = {} V.__index = V
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function read(p) local f = assert(io.open(R .. p, 'rb')) local s = f:read('a') f:close() return s end
local function cfg(p) Config = nil dofile(R .. p) return Config end

local env = setmetatable({ QBCore = { Shared = {} }, QBShared = {} }, { __index = _G })
assert(loadfile(R .. '[qb]/qb-core/shared/items.lua', 't', env))()
local items = env.QBCore.Shared.Items or env.QBShared.Items
local market = cfg('[custom]/bnd_hideout/config.lua')
local police = cfg('[custom]/bnd_police/config.lua')
local G = cfg('[custom]/bnd_gunmaker/config.lua')

-- 재료 · 아이템 · 압수품 되팔기로 돈이 복사되지 않는지
local price = {}
for _, m in ipairs(market.BlackMarketItems) do price[m.id] = m.price if m.cat then check(items[m.id], '암시장 재료 아이템 있음 ' .. m.id) end end
for _, r in ipairs(G.Recipes) do
  check(items[r.item] and r.label == items[r.item].label, '아이템 있음 · 이름 같음 ' .. r.item)
  local cost = 0
  for _, p in ipairs(r.parts) do check(items[p.item], '재료 있음 ' .. p.item) cost = cost + (price[p.item] or 0) * p.count end
  check((police.SeizedSell[r.item] or 0) <= math.max(cost, 60000), '압수품 값이 재료값보다 싸요 ' .. r.item)
end
for k, m in pairs({ gear = 0, med = 0, gun = 0 }) do for _, it in ipairs(market.BlackMarketItems) do if (it.cat or 'gear') == k then m = m + 1 end end check(m > 0 and m <= 5, '분류마다 5개 이하 ' .. k) end

-- 부품이 실제로 달리는 총 (qb-weapons)
local w = read('[qb]/qb-weapons/config.lua')
local function fits(part, gun) local b = w:match('\n%s+%[?\'?' .. part .. '\'?%]?%s*=%s*(%b{})') return b ~= nil and b:find(gun .. "[%s'%]]") ~= nil end
for part, l in pairs({
  smallscope_attachment = { 'microsmg', 'smg', 'assaultrifle' }, medscope_attachment = { 'carbinerifle' },
  suppressor_attachment = { 'ceramicpistol', 'pistol50', 'appistol', 'heavypistol', 'machinepistol', 'microsmg', 'assaultrifle', 'pistol', 'combatpistol', 'smg', 'carbinerifle' },
  clip_attachment = { 'ceramicpistol', 'pistol50', 'appistol', 'snspistol', 'heavypistol', 'machinepistol', 'microsmg', 'assaultrifle', 'pistol', 'combatpistol', 'smg', 'compactrifle', 'carbinerifle' },
  drum_attachment = { 'machinepistol', 'smg', 'assaultrifle', 'compactrifle', 'carbinerifle' },
  flashlight_attachment = { 'pistol50', 'appistol', 'heavypistol', 'microsmg', 'assaultrifle', 'pistol', 'combatpistol', 'smg', 'carbinerifle' },
  grip_attachment = { 'assaultrifle', 'carbinerifle' } }) do
  for _, g in ipairs(l) do check(fits(part, 'weapon_' .. g), part .. ' ↔ ' .. g) end
end
check(not fits('suppressor_attachment', 'weapon_snspistol') and not fits('suppressor_attachment', 'weapon_compactrifle') and not fits('suppressor_attachment', 'weapon_revolver') and not fits('clip_attachment', 'weapon_revolver') and not fits('flashlight_attachment', 'weapon_ceramicpistol'), '소음기 안 되는 총 안내가 맞음')

-- 서버
local ms, pos, inv, full, CB, EV, CMD, OWNER, benchSaved, dirty = 100000, {}, {}, false, {}, {}, {}, 'a', nil, 0
function GetGameTimer() return ms end
local function mk(gang) return { PlayerData = { gang = { name = gang }, metadata = {}, money = { cash = 0 }, charinfo = {} }, Functions = {} } end
local Ps = { [1] = mk('a'), [2] = mk('b'), [3] = mk('none') }
for s = 1, 3 do inv[s] = {} end
local QB = { Shared = { Items = items }, Functions = { CreateCallback = function(n, f) CB[n:match('%w+$')] = f end, GetPlayer = function(s) return Ps[s] end }, Commands = { Add = function(n, _, _, _, f) CMD[n] = f end } }
exports = setmetatable({}, { __call = function() end, __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  if r == 'bnd_death' then return { IsDown = function() return false end } end
  if r == 'bnd_illegal' then return { OwnerOf = function(_, id) return id == 'gunmaker' and OWNER or nil end } end
  if r == 'bnd_dev' then return { CfgSetValue = function(_, _, p, v) benchSaved = p == 'Bench.Coords' and v end } end
  if r == 'bnd_dirtymoney' then return { RemoveDirtyMoney = function(_, _, n) if dirty < n then return false end dirty = dirty - n return true end } end
  if r == 'qb-inventory' then return {
    GetItemCount = function(_, s, it) return inv[s][it] or 0 end, CanAddItem = function() return not full end,
    RemoveItem = function(_, s, it, n) if (inv[s][it] or 0) < n then return false end inv[s][it] = inv[s][it] - n return true end,
    AddItem = function(_, s, it, n, _, _, why) if full and why ~= 'bnd_gunmaker:refund' then return false end inv[s][it] = (inv[s][it] or 0) + n return true end } end
end })
function RegisterNetEvent(n, f) EV[n:match('%w+$')] = f end
AddEventHandler = RegisterNetEvent
function TriggerClientEvent() end function GetPlayerName() return 'p' end
function GetPlayerPed(s) return s end function GetEntityCoords(s) return pos[s] end function GetEntityHeading() return 0.0 end
function GetResourceState() return 'started' end function GetCurrentResourceName() return 'bnd_gunmaker' end
local p0 = print
print = function(s) if not tostring(s):find('%[bnd_') then p0(s) end end
dofile(R .. '[custom]/bnd_gunmaker/server.lua')
local function call(n, s, ...) local a, b CB[n](s, function(x, y) a, b = x, y end, ...) return a, b end
local function ev(n, s, ...) source = s EV[n](...) end
local b = G.Bench.Coords
local at, far = vector3(b.x, b.y - 1, b.z + 1), vector3(0, 0, 0)
for s = 1, 3 do pos[s] = at end
local ok, list = call('open', 1)
check(ok and #list == 16, '인수한 갱단은 열림 · 16종')
check(not call('open', 2) and not call('open', 3), '다른 갱단 · 시민은 안 됨')
OWNER = nil check(not call('open', 1), '포기하면 못 씀') OWNER = 'a'
pos[1] = far check(not call('open', 1), '멀면 안 됨') pos[1] = at
local function give(r) inv[1] = {} for _, p in ipairs(r.parts) do inv[1][p.item] = p.count end end
local function left(r) local n = 0 for _, p in ipairs(r.parts) do n = n + inv[1][p.item] end return n end
for _, r in ipairs(G.Recipes) do
  inv[1] = {} check(not call('start', 1, r.item), '재료 없으면 거절 ' .. r.item)
  give(r) check(call('start', 1, r.item), '시작 ' .. r.item)
  ms = ms + r.seconds * 1000 ev('finish', 1)
  check(inv[1][r.item] == 1 and left(r) == 0, '완성 ' .. r.item)
  ev('finish', 1) check(inv[1][r.item] == 1, '두 번 못 받음')
end
local r = G.Recipes[1]
local function try(f) give(r) local n = left(r) call('start', 1, r.item) f() ev('finish', 1) full = false pos[1] = at OWNER = 'a' return not inv[1][r.item] and left(r) == n end
check(try(function() ms = ms + 1000 end), '시간 안 지나면 실패')
check(try(function() ms = ms + 90000 pos[1] = far end), '자리 떠나면 실패')
check(try(function() ms = ms + 90000 OWNER = 'b' end), '도중에 주인이 바뀌면 실패')
check(try(function() ms = ms + 90000 full = true end), '가방 꽉 차면 환불')
CMD.gunbench(1) check(benchSaved and benchSaved.w == 180.0, '제작대 옮기기')

-- 암시장 여러 개 사기 (구매 처리 부분만 · 재료 판매를 켰을 때)
Config = market
local sells = market.MarketMaterials
market.MarketMaterials = true
local s = read('[custom]/bnd_hideout/server.lua')
local body = s:sub((s:find("RegisterNetEvent('bnd_hideout:server:BuyBlackMarketItem'", 1, true)))
local e = setmetatable({ QBCore = QB, HasHideoutAccess = function() return true end, BuildHideoutPayload = function() end, GetDirtyMoneyAmount = function() return 0 end }, { __index = _G })
assert(load(body, 'market', 't', e))()
local function buy(id, q, money) inv[1] = {} dirty = money ev('BuyBlackMarketItem', 1, { itemId = id, qty = q }) return inv[1][id] or 0, dirty end
local n, d = buy('gun_frame', 5, 4000000) check(n == 5 and d == 0, '5개 사기')
n, d = buy('gun_frame', 5, 3999999) check(n == 0 and d == 3999999, '돈 부족')
n, d = buy('gun_frame', 999, 9000000) check(n == 5 and d == 5000000, '최대 5개')
n, d = buy('gun_frame', -3, 9000000) check(n == 1 and d == 8200000, '이상한 개수는 1개')
n, d = buy('hacking_device', 1, 9000000) check(n == 0 and d == 9000000, '없는 아이템은 돈 안 빠짐')
n = buy('heavyarmor', 5, 9000000) check(n == 1, '특수 장비는 1개씩')
market.MarketMaterials = false n, d = buy('gun_frame', 1, 9000000) check(sells == false and n == 0 and d == 9000000, '재료는 안 팔아요') market.MarketMaterials = true
full = true n, d = buy('gun_frame', 5, 9000000) check(n == 0 and d == 9000000, '가방 꽉 차면 돈 안 빠짐')

p0(('gunmaker: %d passed, %d failed'):format(pass, fail))
if fail > 0 then os.exit(1) end

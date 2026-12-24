-- qb-weapons 총기 부품 끼우기 · 바꿔 끼기 · 빼기 (서버). 실행: 저장소 맨 위에서 lua5.4 tests/gunparts_test.lua
local R = 'QBCoreFramework_18F228.base/resources/[qb]/'
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function run(p) local f = assert(io.open(R .. p, 'rb')) local s = f:read('a') f:close() assert(load(s:gsub('`([%w_]+)`', "GetHashKey('%1')"), '@' .. p))() end
local H, n = {}, 1000
function GetHashKey(s) s = s:upper() if not H[s] then n = n + 1 H[s] = n end return H[s] end
function vector3() return {} end vector4 = vector3 vector2 = vector3
local CB, Use, Out, inv, maxKg = {}, {}, {}, {}, 99
Lang = { t = function() return '' end }
function RegisterNetEvent() end function TriggerClientEvent(e, s, ...) Out[#Out + 1] = { e, ... } end
function GetPlayerPed() return 1 end local held = 'weapon_smg' function GetSelectedPedWeapon() return GetHashKey(held) end
local function kg() local w = 0 for _, i in pairs(inv) do if i.type ~= 'weapon' then w = w + i.amount end end return w end
local function copy(t) if type(t) ~= 'table' then return t end local o = {} for k, v in pairs(t) do o[k] = copy(v) end return o end
local function find(name) for s = 1, 40 do if inv[s] and inv[s].name == name then return inv[s] end end end
local items = setmetatable({}, { __index = function(_, k) return { label = k } end })
local weapons = {} for _, w in ipairs({ 'weapon_smg', 'weapon_revolver', 'weapon_pistol' }) do weapons[GetHashKey(w)] = { name = w } end
exports = setmetatable({}, { __call = function() end, __index = function(_, r) return ({
  ['qb-core'] = { GetCoreObject = function() return { Functions = { CreateCallback = function(k, f) CB[k] = f end, CreateUseableItem = function(k, f) Use[k] = f end }, Commands = { Add = function() end } } end,
    GetShared = function(_, k) return k == 'Items' and items or weapons end, GetPlayer = function() return { PlayerData = { items = copy(inv) } } end },
  ['qb-inventory'] = {
    AddItem = function(_, _, it, a) if kg() + a > maxKg then return false end local i = find(it) if i then i.amount = i.amount + a return true end
      for s = 1, 40 do if not inv[s] then inv[s] = { name = it, amount = a, slot = s, type = 'item' } return true end end end,
    RemoveItem = function(_, _, it, a) local i = find(it) if not i then return false end i.amount = i.amount - a if i.amount <= 0 then inv[i.slot] = nil end return true end,
    SetItemData = function(_, _, name, key, val, slot) if not inv[slot] or inv[slot].name ~= name then return false end inv[slot][key] = copy(val) return true end } })[r] end })
run('qb-weapons/config.lua') run('qb-weapons/server/main.lua')

-- 모든 부품이 칸 하나에만 들어 있는지
local seen = {} for _, s in ipairs(WeaponPartSlots) do for _, i in ipairs(s.items) do check(WeaponAttachments[i] and not seen[i], '칸 목록 ' .. i) seen[i] = true end end
for i in pairs(WeaponAttachments) do check(seen[i], '칸이 없는 부품 ' .. i) end

local function reset() Out = {} maxKg = 99 inv = { [1] = { name = 'weapon_smg', type = 'weapon', amount = 1, slot = 1, info = { serie = 'A', ammo = 7 } }, [2] = { name = 'weapon_smg', type = 'weapon', amount = 1, slot = 2, info = { serie = 'B' } },
  [3] = { name = 'clip_attachment', amount = 1, slot = 3 }, [4] = { name = 'drum_attachment', amount = 1, slot = 4 }, [5] = { name = 'suppressor_attachment', amount = 2, slot = 5 }, [6] = { name = 'weapon_revolver', type = 'weapon', amount = 1, slot = 6, info = {} } } end
local function part(a, s, p) local r CB['qb-weapons:server:part'](1, function(x) r = x end, a, s, p) return r end
local function on(slot, p) for _, a in ipairs(inv[slot].info.attachments or {}) do if a.component == WeaponAttachments[p][inv[slot].name] then return true end end return false end
local function amount(it) local i = find(it) return i and i.amount or 0 end
reset() local r = part('fit', 2, 'clip_attachment') check(r.ok and on(2, 'clip_attachment') and not inv[1].info.attachments and amount('clip_attachment') == 0 and r.items[2], '누른 총에만 달려요')
check(part('fit', 2, 'suppressor_attachment').ok and #inv[2].info.attachments == 2, '다른 칸은 같이')
r = part('fit', 2, 'drum_attachment') check(r.ok and on(2, 'drum_attachment') and not on(2, 'clip_attachment') and on(2, 'suppressor_attachment') and amount('clip_attachment') == 1 and amount('drum_attachment') == 0, '탄창 바꿔 끼기 · 전 탄창은 가방으로')
check(not part('fit', 2, 'suppressor_attachment').ok and amount('suppressor_attachment') == 1, '같은 부품 두 번 안 됨')
check(part('take', 2, 'drum_attachment').ok and amount('drum_attachment') == 1 and #inv[2].info.attachments == 1, '빼기') check(not part('take', 2, 'drum_attachment').ok and amount('drum_attachment') == 1, '두 번 빼기 안 됨')
check(not part('fit', 6, 'suppressor_attachment').ok and amount('suppressor_attachment') == 1, '리볼버 소음기 안 됨') check(not part('fit', 3, 'clip_attachment').ok and not part('fit', 9, 'clip_attachment').ok and not part('fit', 1, 'nope').ok and not part('x', 1, 'clip_attachment').ok, '이상한 요청')
reset() part('fit', 1, 'suppressor_attachment') maxKg = kg() check(not part('take', 1, 'suppressor_attachment').ok and on(1, 'suppressor_attachment'), '가방 꽉 차면 못 빼고 그대로') check(inv[1].info.ammo == 7 and inv[1].info.serie == 'A', '탄약 · 일련번호 유지')
inv[4] = nil check(not part('fit', 1, 'drum_attachment').ok, '가방에 없는 부품')
reset() Use.clip_attachment(1, { name = 'clip_attachment' }) check(on(1, 'clip_attachment'), '사용하면 든 총에') held = 'weapon_pistol' Use.drum_attachment(1, { name = 'drum_attachment' }) check(amount('drum_attachment') == 1, '가방에 없는 총')
print(('gunparts: %d passed, %d failed'):format(pass, fail)) if fail > 0 then os.exit(1) end

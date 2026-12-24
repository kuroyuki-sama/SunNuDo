local now = 1000 os.time = function() return now end
local CB, EV, H2, sent = {}, {}, {}, {}
local files = {}
function LoadResourceFile() return nil end
function SaveResourceFile(_, n, d) files[n] = d end
function GetCurrentResourceName() return 'bnd_group' end
function CreateThread() end function Wait() end
function GetResourceState() return 'missing' end
local function mk(id, gang, lvl, boss)
  local P = { PlayerData = { source = id, citizenid = 'C' .. id, charinfo = { lastname = '김', firstname = tostring(id), phone = '555000' .. id },
    gang = gang and { name = gang, grade = { level = lvl or 0, isboss = boss } } or { name = 'none' }, money = { cash = 1000000, bank = 0 }, metadata = {} } }
  P.Functions = {
    SetGang = function(n, g) P.PlayerData.gang = n == 'none' and { name = 'none' } or { name = n, grade = { level = g } } end,
    SetMetaData = function(k, v) P.PlayerData.metadata[k] = v end,
    AddMoney = function(t, a, r) P.PlayerData.money[t] = P.PlayerData.money[t] + a TriggerEvent('QBCore:Server:OnMoneyChange', id, t, a, 'add', r) return true end,
    RemoveMoney = function(t, a) if P.PlayerData.money[t] < a then return false end P.PlayerData.money[t] = P.PlayerData.money[t] - a return true end,
  }
  return P
end
local Ps = { [1] = mk(1, 'heuksu', 3, true), [2] = mk(2, 'heuksu', 0), [3] = mk(3), [4] = mk(4) }
local QB = { Shared = { Gangs = { heuksu = { label = '흑수협', grades = { ['0'] = {}, ['1'] = {}, ['2'] = {}, ['3'] = { isboss = true } } } } },
  Functions = { GetPlayer = function(s) return Ps[tonumber(s)] end, GetQBPlayers = function() return Ps end, CreateCallback = function(n, f) CB[n] = f end } }
exports = setmetatable({}, { __index = function(_, r) if r == 'qb-core' then return { GetCoreObject = function() return QB end } end end, __call = function() end })
MySQL = { query = { await = function() local r = {} for _, P in pairs(Ps) do if P.PlayerData.gang.name == 'heuksu' then r[#r + 1] = { citizenid = P.PlayerData.citizenid, charinfo = '{}' } end end return r end }, update = { await = function() end } }
json = { encode = function() return '{}' end, decode = function() return {} end }
local handlers = {}
function RegisterNetEvent(n, f) EV[n] = f end
function AddEventHandler(n, f) handlers[n] = f end
function TriggerEvent(n, ...) if handlers[n] then handlers[n](...) end end
function TriggerClientEvent(n, s, a, b) sent[#sent + 1] = { n = n, s = s, a = a, b = b } end
dofile('sunnudo/QBCoreFramework_18F228.base/resources/[custom]/bnd_group/config.lua')
Config.OneGroupOnly = false   -- 앞부분은 둘 다 가능한 설정으로 시험 (하나만 규칙은 맨 아래)
Config.Account = true   -- 공용 계좌 시험 (서버 기본값은 꺼짐)
dofile('sunnudo/QBCoreFramework_18F228.base/resources/[custom]/bnd_group/server.lua')
local function rpc(src, name, data) local out; CB['bnd_group:server:rpc'](src, function(r) out = r end, name, data or {}) return out end
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end

local closed
handlers['bnd_group:server:businessClosed'] = function(id) closed = id end
local ex = {}
local _exp = exports
exports = setmetatable({}, { __index = function(_, r) return _exp[r] end, __call = function(_, n, f) ex[n] = f end })
-- exports() 는 server.lua 로드 때 이미 불렸어요 → 다시 로드해서 export 함수 모으기
dofile('sunnudo/QBCoreFramework_18F228.base/resources/[custom]/bnd_group/server.lua')
exports = _exp
-- 사장(1번 · 갱 두목이기도 함)이 사업체 인수
local ok = ex.CreateBusiness(1, 'rest_1', '선재버거')
check(ok and Ps[1].PlayerData.metadata.business == 'rest_1', '사업체 생성 · metadata')
check(ex.CreateBusiness(4, 'rest_1', 'x') == false, '같은 사업장 두 번 불가')
check(ex.CreateBusiness(1, 'rest_2', 'x') == false, '사업체 두 개 불가')
local b = rpc(1, 'overview', { _kind = 'business' })
check(b.ok and b.type == 'business' and b.label == '선재버거' and b.perms.boss, '사업체 MDT 사장')
local g = rpc(1, 'overview')
check(g.ok and g.type ~= 'business' and g.label ~= '선재버거', '갱단 MDT 는 따로')
check(rpc(2, 'overview', { _kind = 'business' }).ok == false, '사업체 없는 사람')
-- 갱단원(2번)도 사업체 직원으로 고용 가능 · 갱 소속은 그대로
check(rpc(1, 'hire', { target = 2, _kind = 'business' }).ok, '사업체 고용 제안 (갱단원에게)')
local invId; for _, m in ipairs(sent) do if m.n == 'bnd_group:client:invite' then invId = m.a.id end end
_G.source = 2; EV['bnd_group:server:inviteAnswer'](invId, true)
check(Ps[2].PlayerData.metadata.business == 'rest_1' and Ps[2].PlayerData.gang.name == 'heuksu', '입사 · 갱 소속 유지')
check(rpc(1, 'overview', { _kind = 'business' }).count == 2, '직원 2명')
check(rpc(1, 'overview').count == 2, '갱단 구성원 수 그대로')
-- 합법 벌이는 사업체로, 불법은 갱단으로
Ps[2].Functions.AddMoney('cash', 100000, 'bnd-taxi-fare')
Ps[2].Functions.AddMoney('cash', 100000, 'bnd-crime-atm')
check(rpc(1, 'account', { _kind = 'business' }).balance == 10000, '택시 수입 → 사업체 계좌')
check(rpc(1, 'account').balance == 10000, 'ATM → 갱단 계좌')
-- 퇴사 · 해고
check(rpc(1, 'member.fire', { cid = 'C2', _kind = 'business' }).ok and Ps[2].PlayerData.metadata.business == nil and Ps[2].PlayerData.gang.name == 'heuksu', '해고 → 사업체만 빠짐')
check(rpc(1, 'dissolve').ok == false, '갱단은 폐업 불가')
check(rpc(1, 'dissolve', { _kind = 'business' }).ok and closed == 'rest_1' and Ps[1].PlayerData.metadata.business == nil, '폐업')
check(Ps[1].PlayerData.money.bank == 10000, '폐업 잔액 → 사장 계좌')
check(ex.CreateBusiness(4, 'rest_1', '새가게'), '폐업 후 다시 매물')
check(ex.CreateBusiness(3, 'rest_3', '공동창업', { 2, 3 }) and Ps[2].PlayerData.metadata.business == 'rest_3', '창업 멤버 같이 입사')
check(rpc(3, 'overview', { _kind = 'business' }).count == 2 and rpc(2, 'overview', { _kind = 'business' }).me.rankName == '직원', '창업 멤버는 직원 직급')
local tg = ex.BusinessTag(2)
check(tg and tg.label == '공동창업' and tg.rank == '직원', '이름표: 사업체 이름 · 직급')
check(ex.BusinessTag(4) and ex.BusinessTag(4).rank == '사장', '이름표: 사장')
-- 갱단과 사업체 중 하나만 (기본값)
Config.OneGroupOnly = true
for i = 5, 8 do Ps[i] = mk(i) end
Ps[5].PlayerData.gang = { name = 'heuksu', grade = { level = 0 } }
local function lastNotify(s) for i = #sent, 1, -1 do if sent[i].n == 'QBCore:Notify' and sent[i].s == s then return tostring(sent[i].a) end end return '' end
local function invite(from, kind, target)
  local r = rpc(from, 'hire', { target = target, _kind = kind })
  local id for _, m in ipairs(sent) do if m.n == 'bnd_group:client:invite' then id = m.a.id end end
  return r, id
end
local okG, whyG = ex.CreateBusiness(5, 'rest_9', 'x')
check(okG == false and whyG:find('갱단'), '하나만: 갱단원은 사업체 인수 불가')
check(ex.CreateBusiness(6, 'rest_9', '하나만', { 5, 7 }) and Ps[5].PlayerData.metadata.business == nil and Ps[7].PlayerData.metadata.business == 'rest_9', '하나만: 갱단원은 창업 멤버에서 빠짐')
check(ex.GroupConflict(5, 'business') == true and ex.GroupConflict(6, 'gang') == true and ex.GroupConflict(8, 'gang') == false and ex.GroupConflict(8, 'business') == false, '하나만: 확인 함수')
check(rpc(6, 'hire', { target = 5, _kind = 'business' }).ok == false, '하나만: 갱단원 고용 불가')
check(rpc(1, 'hire', { target = 7, _kind = 'gang' }).ok == false, '하나만: 사업체 직원 갱단 초대 불가')
local names = {} for _, x in ipairs(rpc(6, 'players', { _kind = 'business' }).list) do names[x.id] = true end
check(names[8] and not names[5], '하나만: 고용 목록에서 갱단원 빠짐')
-- 초대를 받은 뒤에 다른 쪽에 들어가도 수락할 때 다시 막아요
local r8, id8 = invite(1, 'gang', 8)
check(r8.ok, '하나만: 소속 없는 사람 갱단 초대')
Ps[8].PlayerData.metadata.business = 'rest_9'
_G.source = 8; EV['bnd_group:server:inviteAnswer'](id8, true)
check(Ps[8].PlayerData.gang.name == 'none' and lastNotify(8):find('퇴사'), '하나만: 초대받은 뒤 입사해도 갱단 가입 막힘')
Config.OneGroupOnly = false
check(ex.GroupConflict(5, 'business') == false, '하나만: 끄면 둘 다 가능')
print(('bizgroup: %d passed, %d failed'):format(pass, fail))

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
    gang = gang and { name = gang, grade = { level = lvl or 0, isboss = boss } } or { name = 'none' }, money = { cash = 1000000, bank = 0 } } }
  P.Functions = {
    SetGang = function(n, g) P.PlayerData.gang = n == 'none' and { name = 'none' } or { name = n, grade = { level = g } } end,
    AddMoney = function(t, a, r) P.PlayerData.money[t] = P.PlayerData.money[t] + a TriggerEvent('QBCore:Server:OnMoneyChange', id, t, a, 'add', r) return true end,
    RemoveMoney = function(t, a) if P.PlayerData.money[t] < a then return false end P.PlayerData.money[t] = P.PlayerData.money[t] - a return true end,
  }
  return P
end
local Ps = { [1] = mk(1, 'heuksu', 3, true), [2] = mk(2, 'heuksu', 0), [3] = mk(3) }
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
Config.Account = true   -- 공용 계좌 시험 (서버 기본값은 꺼짐)
dofile('sunnudo/QBCoreFramework_18F228.base/resources/[custom]/bnd_group/server.lua')
local function rpc(src, name, data) local out; CB['bnd_group:server:rpc'](src, function(r) out = r end, name, data or {}) return out end
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local o = rpc(1, 'overview')
check(o.ok and o.me.rankName == '두목' and o.perms.admin, '두목은 모든 권한')
local o2 = rpc(2, 'overview')
check(o2.ok and o2.me.rankName == '조직원' and not o2.perms.notice, '조직원은 공지 권한 없음')
check(o.count == 2, '구성원 2명 ' .. tostring(o.count))
check(rpc(2, 'notice.add', { title = '공지', body = '내용입니다' }).ok == false, '조직원 공지 불가')
check(rpc(1, 'notice.add', { title = '공지', body = '내용입니다' }).ok, '두목 공지 작성')
check(rpc(2, 'post.add', { title = '익명글', body = '익명 내용', anon = true }).ok, '조직원 익명 글')
local ps = rpc(1, 'posts')
check(ps.list[1].by == '익명' and ps.list[1].canDel, '익명 표시 · 관리자 삭제 가능')
check(rpc(2, 'chat.send', { text = '안녕' }).ok and #rpc(1, 'chat').list == 1, '채팅')
-- 공용 계좌 자동 입금 10%
Ps[2].Functions.AddMoney('cash', 100000, 'bnd-crime-atm')
local acc = rpc(1, 'account')
check(acc.balance == 10000 and Ps[2].PlayerData.money.cash == 1000000 + 90000, '번 돈 10% 자동 입금')
Ps[2].Functions.AddMoney('cash', 5000, 'bnd-work-deposit')
check(rpc(1, 'account').balance == 10000, '보증금 환불은 제외')
check(rpc(2, 'account.withdraw', { amount = 100 }).ok == false, '조직원 출금 불가')
check(rpc(1, 'account.withdraw', { amount = 5000, to = 'cash' }).ok and rpc(1, 'account').balance == 5000, '두목 출금')
check(rpc(1, 'account.rate', { rate = 60 }).ok == false and rpc(1, 'account.rate', { rate = 20 }).ok, '비율 0~50%')
-- 고용
check(rpc(1, 'hire', { target = 3 }).ok, '고용 제안')
local invId; for _, m in ipairs(sent) do if m.n == 'bnd_group:client:invite' then invId = m.a.id end end
_G.source = 3; EV['bnd_group:server:inviteAnswer'](invId, true)
check(Ps[3].PlayerData.gang.name == 'heuksu' and rpc(1, 'overview').count == 3, '수락하면 가입')
-- 계급
local ranks = rpc(1, 'overview').ranks
check(rpc(1, 'member.rank', { cid = 'C3', rank = ranks[2].id }).ok, '간부로 승진')
check(Ps[3].PlayerData.gang.grade.level == 2, 'QBCore 등급 2 (간부)')
check(rpc(3, 'notice.add', { title = '간부공지', body = '간부가 씀' }).ok, '간부 공지 가능')
check(rpc(1, 'member.rank', { cid = 'C1', rank = ranks[2].id }).ok == false, '두목 계급은 못 바꿈')
-- 계급표 편집
local nr = { { id = ranks[1].id, name = '회장' }, { name = '부회장', perms = { fire = true } }, { id = ranks[#ranks].id, name = '막내' } }
check(rpc(1, 'ranks.save', { ranks = nr }).ok, '계급표 저장')
local ov = rpc(3, 'overview')
check(ov.me.rankName == '막내', '지운 계급 사람은 가장 낮은 계급으로 ' .. ov.me.rankName)
check(rpc(1, 'emoji', { emoji = '🐉' }).ok and rpc(1, 'overview').emoji == '🐉', '이모지')
-- 해고
check(rpc(1, 'member.fire', { cid = 'C3' }).ok and Ps[3].PlayerData.gang.name == 'none', '해고')
check(rpc(2, 'member.fire', { cid = 'C1' }).ok == false, '권한 없으면 해고 불가')
check(#rpc(1, 'log').list >= 5, '변경 기록')
-- 공용 계좌 꺼짐: 자동 입금 없음 · 입금 막힘 · 남은 잔액 출금은 됨
Config.Account = false
local before = Ps[2].PlayerData.money.cash
Ps[2].Functions.AddMoney('cash', 100000, 'bnd-crime-atm')
check(Ps[2].PlayerData.money.cash == before + 100000, '계좌 꺼짐: 번 돈 전부 본인')
check(rpc(1, 'account.deposit', { amount = 100, from = 'cash' }).ok == false, '계좌 꺼짐: 입금 불가')
local bal = rpc(1, 'account').balance
check(rpc(1, 'overview').account == (bal > 0), '잔액 있을 때만 메뉴 보임')
if bal > 0 then check(rpc(1, 'account.withdraw', { amount = bal, to = 'bank' }).ok and rpc(1, 'overview').account == false, '남은 잔액 출금 후 메뉴 사라짐') end
print(('group: %d passed, %d failed'):format(pass, fail))

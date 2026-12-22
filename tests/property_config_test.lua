-- bnd_property 설정 검사 (resources/[custom] 에서 실행: lua5.4 ../../../tests/property_config_test.lua)
local V = {} V.__index = V
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
dofile('bnd_property/config.lua')
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local slots, n = {}, 0
for id, p in pairs(Config.Properties) do
  n = n + 1
  check(Config.Interiors[p.interior] ~= nil, id .. ': 내부 ' .. tostring(p.interior) .. ' 있음')
  check(not slots[p.slot], id .. ': slot ' .. tostring(p.slot) .. ' 안 겹침')
  slots[p.slot] = true
  check(p.price >= 10000000 and p.price <= 1000000000, id .. ': 가격 ' .. p.price .. ' (1000만 ~ 10억)')
  check(p.entrance and p.entrance.w ~= nil, id .. ': 입구')
  local it = Config.Interiors[p.interior]
  local o = Config.InteriorOrigin(p)
  if it and it.type == 'ipl' then check(o.x == it.pos.x and o.z == it.pos.z, id .. ': ipl 기준점 = 내부 자리')
  else check(o.z == Config.ShellOrigin.z, id .. ': 쉘 기준점 = 하늘 위 격자') end
end
check(n >= 20, '매물 ' .. n .. '개')
-- 본 세상(world) 내부는 매물 하나만 써야 해요 (같이 쓰면 남의 집에 들어가요)
local used = {}
for id, p in pairs(Config.Properties) do
  local it = Config.Interiors[p.interior]
  if it and it.world then check(not used[p.interior], id .. ': world 내부 ' .. p.interior .. ' 혼자 씀') used[p.interior] = id end
end
check(Config.Properties.la_fuente_blanca == nil, 'La Fuente Blanca 빠짐')
-- 진짜 문: 스토리 집 · 아파트는 doors, 스토리 집은 walkin, 문 이름은 sunnudo_houses-
for id, p in pairs(Config.Properties) do
  if p.walkin then check(type(p.doors) == 'table' and #p.doors >= 1, id .. ': walkin 집은 진짜 문 있음') end
  if p.elevator then check(type(p.doors) == 'table' and #p.doors == 1, id .. ': 아파트 문 1개') end
  for _, d in ipairs(p.doors or {}) do check(d:match('^sunnudo_houses%-[%w_]+$') ~= nil, id .. ': 문 이름 ' .. d) end
end
check(Config.Properties.rockford_mansion.walkin and #Config.Properties.rockford_mansion.doors == 2, '마이클 집 문 2개')
check(not Config.Properties.wild_oats_estate.doors, '스틸트 하우스는 진짜 문 없음 ([E])')
check(Config.Properties.eclipse_penthouse_1.elevator == true and Config.Properties.wild_oats_estate.elevator == nil, '엘리베이터는 아파트 · 펜트하우스만')
for k, it in pairs(Config.Interiors) do
  if it.type ~= 'ipl' then check(it.model ~= nil, k .. ': 쉘 모델 이름 있음') end
end
print(('property_config: %d/%d 통과'):format(pass, pass + fail))
os.exit(fail == 0 and 0 or 1)

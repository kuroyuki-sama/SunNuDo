-- bnd_combat 총기 데미지 시험: 몇 발에 쓰러지는지 (GTA 원래 데미지까지 흉내). 실행: 저장소 맨 위에서 lua5.4 tests/combat_test.lua
local R = 'QBCoreFramework_18F228.base/resources/[custom]/bnd_combat/'
-- GTA 원래 데미지 (추정값 · 큰 쪽으로)
local NATIVE = { weapon_ceramicpistol = 30.0, weapon_appistol = 28.0, weapon_revolver = 160.0, weapon_pistol50 = 51.0 }
local hp, armor, bone, held, aim, threads, onHit, mod = 200, 0, 0, nil, nil, {}, nil, {}
function GetHashKey(n) return n end function GetWeaponDamage(h) return NATIVE[h] end
function GetWeapontypeGroup(w) return w == 'weapon_knife' and 'GROUP_MELEE' or 'GROUP_PISTOL' end
function PlayerPedId() return 1 end function PlayerId() return 1 end
function GetEntityHealth() return hp end function GetPedArmour() return armor end
function SetEntityHealth(_, v) hp = v end function SetPedArmour(_, v) armor = v end
function SetPedSuffersCriticalHits() end function DoesEntityExist() return true end function IsEntityAPed() return true end
function IsPedAPlayer(e) return e ~= 9 end function IsEntityDead() return hp <= 100 end
function GetPedLastDamageBone() return true, bone end function NetworkGetPlayerIndexFromPed() return -1 end
function GetSelectedPedWeapon() return held end function GetEntityPlayerIsFreeAimingAt() return aim ~= nil, aim end
local target = 0 function GetMeleeTargetForPed() return target end
function SetWeaponDamageModifier(h, m) mod[h] = m end
function CreateThread(f) threads[#threads + 1] = coroutine.create(f) end function Wait() coroutine.yield() end
function AddEventHandler(n, f) if n == 'gameEventTriggered' then onHit = f end end function RegisterNetEvent() end
exports = { ['qb-core'] = { GetCoreObject = function() return {} end } }
dofile(R .. 'config.lua') dofile(R .. 'client.lua')
NATIVE.weapon_unarmed = 9.0 NATIVE.weapon_crowbar = 40.0 NATIVE.weapon_wrench = 40.0 NATIVE.weapon_knife = 45.0
local function tick() for _, t in ipairs(threads) do assert(coroutine.resume(t)) end end
local function shots(w, b, vest)
  hp, armor, bone, held, aim = 200, vest and 100 or 0, b, w, nil
  for n = 1, 50 do
    tick()
    local d = NATIVE[w] * (mod[w] or 1.0)
    local a = math.min(armor, d) armor = armor - a hp = hp - (d - a)
    onHit('CEventNetworkEntityDamage', { 1, 2, 0, 0, 0, 0, w })
    if hp <= 100 then return n end
  end
end
local pass, fail = 0, 0
local function check(got, want, l) if got == want then pass = pass + 1 else fail = fail + 1 print(('FAIL %s: %s (기대 %s)'):format(l, got, want)) end end
for w, e in pairs({ weapon_ceramicpistol = { 4, 6, 6, 9 }, weapon_appistol = { 4, 7, 6, 10 }, weapon_revolver = { 3, 5, 4, 7 }, weapon_pistol50 = { 2, 4, 3, 5 } }) do
  check(shots(w, 31086), e[1], w .. ' 머리') check(shots(w, 0), e[2], w .. ' 몸')
  check(shots(w, 31086, true), e[3], w .. ' 머리 · 방탄복') check(shots(w, 0, true), e[4], w .. ' 몸 · 방탄복')
end
for _, w in ipairs({ 'weapon_unarmed', 'weapon_crowbar', 'weapon_wrench' }) do
  check(shots(w, 0), 10, w .. ' 몸 10대') check(shots(w, 31086), 10, w .. ' 머리도 10대') check(shots(w, 0, true), 15, w .. ' 방탄복')
end
check(shots('weapon_knife', 0), 3, '칼은 원래대로')
held, target = 'weapon_crowbar', 9 tick() check(mod.weapon_crowbar, 1.0, 'NPC 를 때리면 원래 세기') target = 5 tick() check(mod.weapon_crowbar, 0.15, '사람을 때리면 낮춤') target = 0
held, aim = 'weapon_revolver', 9 tick() check(mod.weapon_revolver, 1.0, 'NPC 를 겨누면 원래 데미지')
aim = 5 tick() check(mod.weapon_revolver < 1.0, true, '사람을 겨누면 낮춤')
print(('combat: %d passed, %d failed'):format(pass, fail))
if fail > 0 then os.exit(1) end

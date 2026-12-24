-- 레드도트 조준점: resources/[qb]/qb-weapons 안에서 실행
Config = {}
function joaat(s) return 'h_' .. s end
WeaponAttachments = { smallscope_attachment = { weapon_smg = 111, weapon_microsmg = 222 }, holoscope_attachment = { weapon_smg = 333 } }
Config.RedDot = { Items = { 'smallscope_attachment' }, Size = 3, Color = { 255, 30, 30 }, Alpha = 240, Glow = true }
local S = { weapon = 'h_weapon_smg', comps = {}, aim = false, drive = false, pause = false, dead = false }
local rects, t, body = {}, 0, nil
function PlayerPedId() return 1 end function PlayerId() return 0 end function GetGameTimer() return t end
function GetSelectedPedWeapon() return S.weapon end
function HasPedGotWeaponComponent(_, w, c) return S.comps[c] == true end
function IsPlayerFreeAiming() return S.aim end function IsPedDoingDriveby() return S.drive end
function IsPauseMenuActive() return S.pause end function IsEntityDead() return S.dead end
function GetActiveScreenResolution() return S.w or 1920, S.h or 1080 end
function DrawRect(x, y, w, h) rects[#rects + 1] = { x = x, y = y, w = w, h = h } end
function CreateThread(f) body = coroutine.wrap(f) end
function Wait(ms) coroutine.yield(ms) end
dofile('client/reddot.lua')
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function frame() rects = {} t = t + 250 return body() end
check(frame() == 200 and #rects == 0, '부품 없음')
S.aim = true frame() check(#rects == 0, '부품 없이 조준')
S.comps[333] = true frame() check(#rects == 0, '다른 조준경')
S.comps[111] = true check(frame() == 0 and #rects > 0, '레드도트 + 조준 → 점')
local minY, maxY, ok = 1, 0, true
for _, r in ipairs(rects) do minY = math.min(minY, r.y) maxY = math.max(maxY, r.y) ok = ok and r.x == 0.5 end
check(ok and math.abs((minY + maxY) / 2 - 0.5) < 1e-9, '정확히 가운데')
S.aim = false frame() check(#rects == 0, '조준 안 하면 안 보임')
S.drive = true frame() check(#rects > 0, '차 안 사격')
S.pause = true frame() check(#rects == 0, '일시정지 메뉴') S.pause = false
S.dead = true frame() check(#rects == 0, '쓰러짐') S.dead = false
S.weapon = 'h_weapon_unarmed' frame() check(#rects == 0, '총을 넣음')
S.weapon = 'h_weapon_microsmg' S.comps = { [222] = true } S.w, S.h = 3840, 2160 frame() check(#rects == 25 + 13, '4K 크기 맞춤')
print(('reddot: %d passed, %d failed'):format(pass, fail))

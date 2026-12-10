local QBCore = exports['qb-core']:GetCoreObject()

-- 앉을 수 있는 물건 (모델 이름 = { 종류, 높이, 방향, 좌우 폭 })
--   bench : 여러 명이 앉는 벤치 (좌우 폭 안에서 가까운 자리에 앉아요)
--   chair : 혼자 앉는 의자
--   turn  : 앉았을 때 반대쪽을 보면 0 ↔ 180 으로 바꾸세요
local SEATS = {}
local function add(kind, z, turn, width, list) for _, m in ipairs(list) do SEATS[GetHashKey(m)] = { kind = kind, z = z, turn = turn, width = width } end end

add('bench', 0.5, 180.0, 0.7, {
    'prop_bench_01a', 'prop_bench_01b', 'prop_bench_01c', 'prop_bench_02', 'prop_bench_03', 'prop_bench_04', 'prop_bench_05',
    'prop_bench_06', 'prop_bench_07', 'prop_bench_08', 'prop_bench_09', 'prop_bench_10', 'prop_bench_11', 'prop_fib_3b_bench',
    'prop_ld_bench01', 'prop_wait_bench_01', 'v_ilev_ph_bench', 'prop_rub_couch01', 'prop_rub_couch02', 'prop_rub_couch03', 'prop_rub_couch04',
})
add('bench', 0.5, 180.0, 0.8, { 'prop_busstop_02', 'prop_busstop_04', 'prop_busstop_05' })
-- 탁자 + 의자가 붙어 있는 것 (피크닉 테이블 등): 탁자 양쪽 의자 중 내가 선 쪽에 앉고 탁자를 봐요
--   y = 탁자 가운데에서 의자까지 거리
local function addTable(z, y, width, list) for _, m in ipairs(list) do SEATS[GetHashKey(m)] = { kind = 'bench', z = z, turn = 0.0, width = width, y = y, table = true } end end
addTable(0.5, 0.65, 0.6, { 'prop_picnictable_01', 'prop_picnictable_02', 'prop_picnictable_01_lod' })
addTable(0.5, 0.60, 0.3, { 'prop_table_03b_cs', 'prop_table_04', 'prop_table_05', 'prop_table_06', 'prop_patio_lounger1_table' })
add('chair', 0.5, 180.0, 0.0, {
    'prop_chair_01a', 'prop_chair_01b', 'prop_chair_02', 'prop_chair_03', 'prop_chair_04a', 'prop_chair_04b', 'prop_chair_05',
    'prop_chair_06', 'prop_chair_07', 'prop_chair_08', 'prop_chair_09', 'prop_chair_10', 'prop_chateau_chair_01',
    'prop_cs_office_chair', 'prop_off_chair_01', 'prop_off_chair_03', 'prop_off_chair_04', 'prop_off_chair_04b', 'prop_off_chair_04_s', 'prop_off_chair_05',
    'prop_old_deck_chair', 'prop_old_wood_chair', 'prop_rock_chair_01', 'prop_skid_chair_01', 'prop_skid_chair_02', 'prop_skid_chair_03',
    'prop_sol_chair', 'prop_wheelchair_01', 'prop_yacht_seat_01', 'prop_yacht_seat_02', 'prop_yacht_seat_03',
    'prop_table_01_chr_a', 'prop_table_01_chr_b', 'prop_table_02_chr', 'prop_table_03_chr', 'prop_table_03b_chr', 'prop_table_04_chr',
    'prop_table_05_chr', 'prop_table_06_chr', 'prop_bar_stool_01', 'prop_stool_01',
    'v_club_officechair', 'v_corp_bk_chair3', 'v_corp_cd_chair', 'v_corp_offchair', 'v_ilev_chair02_ped', 'v_ilev_hd_chair',
    'v_ilev_p_easychair', 'v_res_d_armchair', 'v_res_fa_chair01', 'v_res_fa_chair02', 'v_res_fh_easychair', 'v_res_mp_stripchair',
    'v_res_tre_chair', 'v_ret_gc_chair01', 'v_ret_gc_chair02', 'v_ret_gc_chair03', 'v_ret_chair', 'v_ret_chair_white',
    'hei_prop_heist_off_chair', 'prop_gc_chair02', 'v_ilev_leath_chr', 'v_corp_facebeanbag', 'v_res_jarmchair', 'v_res_m_armchair', 'v_res_mbchair', 'v_res_trev_framechair',
})

-- 게임 안에서 고친 방향 (/sitfix) 은 내 PC 에 저장돼서 다음에도 그대로예요
local function loadFixes()
    local raw = GetResourceKvpString('sit_fix')
    local ok, t = pcall(json.decode, raw or '{}')
    return (ok and type(t) == 'table') and t or {}
end
local Fixes = loadFixes()
for k, v in pairs(Fixes) do
    local s = SEATS[tonumber(k)]
    if s then s.turn = (s.turn + (v.turn or 0)) % 360; s.z = s.z + (v.z or 0) end
end

-- 앉기는 게임 시나리오로 (자세 · 방향이 정확해요)
-- 일어날 때는 시나리오를 바로 끊고 의자 앞에 세워요 (천천히 일어나게 두면 다시 앉는 버그가 있어서)
local SCENARIO = { bench = 'PROP_HUMAN_SEAT_BENCH', chair = 'PROP_HUMAN_SEAT_CHAIR_MP_PLAYER' }

local sitting = nil      -- { obj, back, since, kind }
local SIT_T, STAND_T = '[E] 앉기', '[E] 일어나기'
local Cooldown = 0   -- 일어난 직후 잠깐은 다시 앉기 안내를 안 띄워요
local function curText()
    local ok, t = pcall(function() return exports['qb-core']:CurrentText() end)
    return ok and t or nil
end
-- 다른 모드의 안내(가게 · 문 등)가 떠 있으면 앉기는 양보해요 (E 키가 겹치지 않게)
local function otherPrompt()
    local t = curText()
    return t ~= nil and t ~= SIT_T and t ~= STAND_T
end
local function showPrompt(t) if curText() ~= t then exports['qb-core']:DrawText(t, 'left') end end
local function hidePrompt()
    local t = curText()
    if t == SIT_T or t == STAND_T then exports['qb-core']:HideText(t) end
end

-- 가까운 앉을 곳 찾기
local function findSeat(pos)
    local best, bd, info = nil, 2.3, nil
    for _, obj in ipairs(GetGamePool('CObject')) do
        local s = SEATS[GetEntityModel(obj)]
        if s then
            local d = #(pos - GetEntityCoords(obj))
            if d < bd then best, bd, info = obj, d, s end
        end
    end
    return best, info
end

-- 벤치는 내가 서 있는 쪽 자리에 (다른 사람이 앉아 있으면 옆자리)
local function seatPoint(obj, s, pos)
    local x = 0.0
    local o = GetOffsetFromEntityGivenWorldCoords(obj, pos.x, pos.y, pos.z)
    if s.table then
        -- 내가 선 쪽 의자에 앉고, 탁자 가운데를 바라봐요
        local side = o.y >= 0 and 1 or -1
        x = math.max(-s.width, math.min(s.width, o.x))
        local w = GetOffsetFromEntityInWorldCoords(obj, x, side * s.y, s.z)
        return w, GetEntityHeading(obj) + (side > 0 and 180.0 or 0.0) + s.turn
    end
    if s.width > 0 then
        x = math.max(-s.width, math.min(s.width, o.x))
        x = math.floor(x / 0.6 + 0.5) * 0.6
        if math.abs(x) > s.width then x = (x > 0 and 1 or -1) * s.width end
    end
    local w = GetOffsetFromEntityInWorldCoords(obj, x, 0.0, s.z)
    return w, GetEntityHeading(obj) + s.turn
end

-- 벽 확인: a 에서 b 까지 사이에 벽(건물 · 물건)이 있는지
local function wallBetween(a, b, ignore)
    local t = StartExpensiveSynchronousShapeTestLosProbe(a.x, a.y, a.z, b.x, b.y, b.z, 1 | 16, ignore, 4)
    local _, hit, _, _, ent = GetShapeTestResult(t)
    return (hit == 1 or hit == true), ent
end

-- 앉는 방향 뒤로 벽이 있고 앞은 트여 있으면 방향을 뒤집어요
-- (의자 모델 방향이 표와 반대라서 벽을 보고 앉아 벽에 끼는 것 막기)
local function safeHeading(obj, w, h)
    local r = math.rad(h)
    local fx, fy = -math.sin(r), math.cos(r)
    local mid = vector3(w.x, w.y, w.z + 0.45)
    local back = vector3(w.x - fx * 0.55, w.y - fy * 0.55, mid.z)
    local front = vector3(w.x + fx * 0.75, w.y + fy * 0.75, mid.z)
    local hitBack, entB = wallBetween(mid, back, obj)
    local hitFront, entF = wallBetween(mid, front, obj)
    if hitBack and entB == obj then hitBack = false end
    if hitFront and entF == obj then hitFront = false end
    if hitFront and not hitBack then return (h + 180.0) % 360.0 end
    return h
end

local function sit(obj, s)
    local ped = PlayerPedId()
    local w, h = seatPoint(obj, s, GetEntityCoords(ped))
    if not s.table then h = safeHeading(obj, w, h) end
    for _, pid in ipairs(GetActivePlayers()) do
        local other = GetPlayerPed(pid)
        if other ~= ped and #(GetEntityCoords(other) - w) < 0.45 then
            return QBCore.Functions.Notify('누가 앉아 있어요.', 'error')
        end
    end
    ClearPedTasksImmediately(ped)
    sitting = { obj = obj, back = GetEntityCoords(ped), since = GetGameTimer(), kind = s.kind, seat = w, h = h }
    TaskStartScenarioAtPosition(ped, SCENARIO[s.kind] or SCENARIO.chair, w.x, w.y, w.z, h, 0, true, true)
end

local function stand()
    local ped = PlayerPedId()
    local st = sitting
    sitting = nil
    if not st then return end
    ClearPedTasksImmediately(ped)
    FreezeEntityPosition(ped, false)
    -- 의자가 바라보는 쪽으로 0.6m 앞에 세워요 (의자에 끼지 않고, 다시 앉지도 않게)
    local r = math.rad(st.h)
    local fx, fy = st.seat.x - math.sin(r) * 0.65, st.seat.y + math.cos(r) * 0.65
    local ok, gz = GetGroundZFor_3dCoord(fx, fy, st.seat.z + 1.0, false)
    -- 앞이 벽이면 (또는 바닥을 못 찾으면) 앉기 전에 서 있던 자리로 돌아가요
    local mid = vector3(st.seat.x, st.seat.y, st.seat.z + 0.45)
    if not ok or math.abs(gz - (st.back.z - 1.0)) > 1.2 or wallBetween(mid, vector3(fx, fy, mid.z), st.obj) then
        SetEntityCoords(ped, st.back.x, st.back.y, st.back.z - 1.0, false, false, false, false)
    else
        SetEntityCoords(ped, fx, fy, gz, false, false, false, false)
    end
    SetEntityHeading(ped, st.h)
    Cooldown = GetGameTimer() + 900
end

-- 가까운 앉을 곳은 0.2초마다 찾아요 (매 프레임 찾으면 무거워요)
local Near, NearInfo = nil, nil
CreateThread(function()
    while true do
        local ped = PlayerPedId()
        if not sitting and LocalPlayer.state.isLoggedIn and not IsPedInAnyVehicle(ped, false) then
            Near, NearInfo = findSeat(GetEntityCoords(ped))
        else
            Near, NearInfo = nil, nil
        end
        Wait(200)
    end
end)

CreateThread(function()
    while true do
        local sleep = 120
        local ped = PlayerPedId()
        local text = nil
        local ok = LocalPlayer.state.isLoggedIn and not IsPedInAnyVehicle(ped, false) and not IsEntityDead(ped) and not LocalPlayer.state.isDead
        if sitting and ok and IsNuiFocused() then
            sleep = 200      -- 휴대폰 등을 보는 중에는 그대로 앉아 있어요
        elseif sitting and ok then
            sleep = 0
            text = STAND_T
            -- 게임이 앉기를 끊었으면 (막혔거나 다른 동작) 앉은 상태를 풀어요
            if GetGameTimer() - sitting.since > 2500 and not IsPedUsingAnyScenario(ped) then
                sitting = nil
                text = nil
            elseif IsControlJustPressed(0, 38) or IsControlJustPressed(0, 73) or IsControlJustPressed(0, 32) or IsControlJustPressed(0, 33) or IsControlJustPressed(0, 34) or IsControlJustPressed(0, 35) then
                stand()
                text = nil
                Wait(250)
            end
        elseif sitting and not ok then
            -- 죽거나 차에 타면 고정을 풀어요
            FreezeEntityPosition(ped, false)
            sitting = nil
        elseif ok and not IsNuiFocused() and GetGameTimer() > Cooldown and Near and DoesEntityExist(Near) and not otherPrompt() then
            sleep = 0
            text = SIT_T
            if IsControlJustPressed(0, 38) then
                sit(Near, NearInfo)
                Wait(250)
            end
        end
        if text then showPrompt(text) else hidePrompt() end
        Wait(sleep)
    end
end)

-- 이상하게 앉아지는 의자 고치기: 의자 앞에 서서
--   /sitfix        → 반대 방향으로 돌리기 (180도)
--   /sitfix 90     → 90도 돌리기
--   /sitfix 0 -0.1 → 높이만 10cm 내리기
RegisterCommand('sitfix', function(_, args)
    local obj, s = findSeat(GetEntityCoords(PlayerPedId()))
    if not obj then return QBCore.Functions.Notify('가까이에 앉을 수 있는 의자가 없어요.', 'error') end
    local turn = tonumber(args[1]) or 180.0
    local dz = tonumber(args[2]) or 0.0
    s.turn = (s.turn + turn) % 360
    s.z = s.z + dz
    local key = tostring(GetEntityModel(obj))
    local f = Fixes[key] or { turn = 0, z = 0 }
    f.turn = ((f.turn or 0) + turn) % 360
    f.z = (f.z or 0) + dz
    Fixes[key] = f
    SetResourceKvp('sit_fix', json.encode(Fixes))
    QBCore.Functions.Notify(('의자 고침: 방향 %+d° · 높이 %+.2f (모델 %s)'):format(math.floor(f.turn), f.z, key), 'success')
    print(('[bnd_sit] 모델 %s → turn %+d, z %+.2f'):format(key, math.floor(f.turn), f.z))
end, false)

exports('IsSitting', function() return sitting ~= nil end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and sitting then
        FreezeEntityPosition(PlayerPedId(), false)
        ClearPedTasks(PlayerPedId())
    end
end)

Config = {}

--------------------------------------------------------------------------------
-- 선누도 물류센터 (무료 버전 · 넓은 창고)
--   바깥: 공항 옆 그리니치 파크웨이 BILGECO 건물 앞
--   안쪽: GTA 온라인 "수출입 차량 창고" 내부 (바닥이 넓게 트여 있어 지게차가 다니기 좋아요)
--   안을 선반 · 팔레트 · 작업대로 꾸며서 물류센터처럼 만들어요.
--
-- 위치 맞추기 (관리자, 처음 한 번)
--   /logiset entrance  바깥 문
--   /logiset inside    안쪽 문 (나가는 곳)
--   /logianchor        창고 바닥 한가운데에 서서, 긴 쪽(안쪽 깊은 쪽)을 바라보고 치세요
--                      → 선반 · 작업대 · 지게차 자리 전부가 그 자리 기준으로 한 번에 옮겨져요
--------------------------------------------------------------------------------
Config.Points = {
    entrance = vector4(-1087.5, -2069.5, 13.30, 135.0),
    inside   = vector4(994.59, -3002.59, -39.65, 90.0),
    anchor   = vector4(974.6, -3002.6, -39.65, 270.0),
}

-- 창고 배치 (anchor 기준: x = 오른쪽(+) / 왼쪽(-), y = 앞(+) / 뒤(-), 단위 m)
Config.Layout = {
    packers  = { { x = -5.0, y = -12.0 }, { x = 0.0, y = -12.0 }, { x = 5.0, y = -12.0 } },   -- 포장 작업대
    dispatch = { x = 0.0, y = -17.0 },        -- 출고대 (포장한 상자를 올려놓는 곳)
    truckHub = { x = -9.0, y = -17.0 },       -- 트럭 운송 담당 직원
    dock     = { x = 10.0, y = -17.0 },       -- 출고장 (트럭 운송: 지게차로 팔레트를 갖다 놓는 곳)
    forklift = { x = -6.0, y = 17.0 },        -- 지게차 나오는 곳 = 주차 자리
    inBoard  = { x = 6.0, y = 18.0 },         -- 입고 담당 (지게차 입고 일 시작)
    inArea   = { x = 1.0, y = 14.0 },         -- 입고된 팔레트가 놓이는 곳 (오른쪽으로 줄 세움)
    shelfY   = { -8.0, -3.0, 2.0, 7.0, 12.0 },-- 선반 줄 위치 (앞뒤)
    shelfX   = 12.0,                           -- 선반이 서 있는 좌우 거리 (왼쪽 -12, 오른쪽 +12)
    slotX    = 9.6,                            -- 선반 앞 팔레트 자리
}

-- 포장 작업 (작업대에서 상자 접기 → 물건 넣기 → 테이프 → 출고대)
Config.Pack = {
    Pay = { 9000, 13000 },
    XP = 15,
    Steps = { { '상자 접는 중...', 3000 }, { '물건 넣는 중...', 3000 }, { '테이프 붙이는 중...', 2500 } },
    Products = { '선누도 생수', '스마트폰', '과자 세트', '컵라면', '운동화', '전자레인지' },
    Box = 'prop_cs_cardbox_01',
}

-- 지게차 입고 (바닥의 팔레트를 오른쪽 선반 자리에 넣기)
Config.Inbound = {
    Count = 3,
    BasePay = 50000,
    PerPallet = 20000,
    XP = 40,
    Cooldown = 45,
    Pallet = 'prop_boxpile_07d',
    Forklift = 'forklift',
}

Config.Blip = { sprite = 478, colour = 5, scale = 0.85, name = '선누도 물류센터' }

-- 꾸밈 소품 모델
Config.Models = {
    shelf = 'prop_warehseshelf02',
    stock = { 'prop_boxpile_07d', 'prop_boxpile_06b', 'prop_boxpile_02b' },
    table = 'prop_table_03',
    cone = 'prop_mp_cone_02',
    light = 'prop_worklight_03b',
    boxes = 'prop_cs_cardbox_01',
}

-- anchor 기준 위치 → 실제 위치 (서버 · 게임 같이 써요)
function Config.ToWorld(anchor, off, z)
    local h = math.rad(anchor.w or 0.0)
    local fx, fy = -math.sin(h), math.cos(h)   -- 앞
    local rx, ry = math.cos(h), math.sin(h)    -- 오른쪽
    return { x = anchor.x + rx * off.x + fx * off.y, y = anchor.y + ry * off.x + fy * off.y, z = anchor.z + (z or 0.0), w = (anchor.w or 0.0) + (off.h or 0.0) }
end

-- 선반 앞 팔레트 자리 목록: side = -1 (왼쪽, 출고용) / 1 (오른쪽, 입고용)
function Config.Slots(anchor, side)
    local out = {}
    for _, y in ipairs(Config.Layout.shelfY) do
        out[#out + 1] = Config.ToWorld(anchor, { x = side * Config.Layout.slotX, y = y, h = side < 0 and 90.0 or -90.0 })
    end
    return out
end

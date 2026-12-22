Config = {}

--------------------------------------------------------------------------------
-- 선누도 카지노 (bnd_casino) — 다이아몬드 카지노 안 (bob74_ipl 실내, 맵 파일 없음)
--   칩 교환소: 현금 ↔ 카지노 칩 (아이템 casinochips)
--   블랙잭: 딜러(카지노)와 하는 게임 · 슬롯머신: 혼자
--   텍사스 홀덤: 플레이어끼리 (카지노는 수수료만)
--   모든 카드 · 돈 계산은 서버가 해요 (개발 규칙 5)
--------------------------------------------------------------------------------

Config.ChipItem = 'casinochips'    -- qb-core shared/items.lua 에 있는 칩 아이템
Config.ChipPrice = 1               -- 칩 1개 = 1원
Config.PayWith = 'cash'            -- 칩 살 때 / 팔 때 쓰는 돈 ('cash' 현금, 'bank' 통장)

-- 갱단 카지노: 관리자가 /casinoowner 갱단이름 으로 주인을 정해요 (/casinoowner none 이면 주인 없음)
Config.Owner = {
    FeePercent = 5,          -- 칩 살 때(현금 → 칩) 수수료 % · 팔 때는 없어요 → 카지노 금고에 모여요 (주인 갱단이 칩 교환소에서 받아 가요)
    ChipUnit = 10000,        -- 칩은 이 단위로만 사고팔아요 (1만, 2만 ...)
    CollectGrade = 3,        -- 금고 수익을 받을 수 있는 갱단 등급 (3 = 보스)
    PenthouseGrade = 0,      -- 카지노 펜트하우스에 들어갈 수 있는 등급 (0 = 조직원 모두, 3 = 보스만)
}

-- 카지노 바: NPC 바텐더가 팔아요 (판 돈은 주인 갱단이 있으면 카지노 금고로)
--   Stand = 손님이 서는 자리 (바텐더 쪽을 바라보고 /casinobar). ⚠️ 추정값이에요.
Config.Bar = {
    Stand = vector4(1111.0, 206.8, -49.44, 40.0),
    Ped = 's_m_y_barman_01',     -- 바텐더 모델
    PedDistance = 1.3,           -- 손님 자리에서 바텐더까지 (바라보는 방향으로)
    ToSafe = true,               -- 판매 금액을 카지노 금고로 (주인 갱단이 있을 때만)
    MaxEach = 10,                -- 한 번에 한 메뉴 최대 몇 개
    -- 편의점 화면과 같은 모양 (cat = 묶음 이름, icon = 사진이 없을 때 그림: sandwich · water · candy)
    Menu = {                     -- item = qb-core shared/items.lua 이름
        { cat = '주류', item = 'beer',         label = '맥주',        desc = '취해요',          price = 6000,  icon = 'water' },
        { cat = '주류', item = 'wine',         label = '와인',        desc = '취해요',          price = 12000, icon = 'water' },
        { cat = '주류', item = 'vodka',        label = '보드카',      desc = '많이 취해요',     price = 15000, icon = 'water' },
        { cat = '주류', item = 'whiskey',      label = '위스키',      desc = '많이 취해요',     price = 18000, icon = 'water' },
        { cat = '음료', item = 'kurkakola',    label = '콜라',        desc = '목마름 +15',       price = 4000,  icon = 'water' },
        { cat = '음료', item = 'coffee',       label = '커피',        desc = '목마름 +18',       price = 5000,  icon = 'water' },
        { cat = '음료', item = 'water_bottle', label = '물',          desc = '목마름 +15',       price = 3000,  icon = 'water' },
        { cat = '안주', item = 'sandwich',     label = '샌드위치',    desc = '배고픔 +10',       price = 7000,  icon = 'sandwich' },
        { cat = '안주', item = 'tosti',        label = '그릴드 치즈', desc = '배고픔 +12',       price = 8000,  icon = 'sandwich' },
    },
}

Config.UseDistance = 2.2           -- 테이블 · 교환소에서 [E] 가 뜨는 거리
Config.ServerDistance = 5.0        -- 서버가 허용하는 거리 (이보다 멀어지면 자리에서 일어나요)

-- 지도 표시 (카지노 정문)
Config.Blip = { pos = vector3(924.5, 46.5, 81.1), sprite = 679, colour = 4, name = '다이아몬드 카지노' }

-- 칩 교환소 (카지노 안 창구). ⚠️ 추정값이에요. 그 자리에서 창구를 바라보고 /casinocashier
Config.Cashier = vector4(1116.0, 219.9, -49.44, 70.0)
Config.CashierPed = 'u_f_m_casinocash_01'   -- 창구 직원 (없애려면 false)

-- 테이블 모양 (테이블을 놓을 때 같이 깔아요. 원래 있는 테이블을 쓰려면 /casinotable add 게임 noprop)
--   슬롯머신은 기계 번호마다 돌아가며 모양이 달라요
Config.TableProps = {
    blackjack = 'vw_prop_casino_blckjack_01',
    holdem    = 'vw_prop_casino_3cardpoker_01',
    slots     = { 'vw_prop_casino_slot_01a', 'vw_prop_casino_slot_02a', 'vw_prop_casino_slot_03a', 'vw_prop_casino_slot_04a',
                  'vw_prop_casino_slot_05a', 'vw_prop_casino_slot_06a', 'vw_prop_casino_slot_07a', 'vw_prop_casino_slot_08a' },
}
-- noprop 일 때 근처(3m)에서 찾아 쓰는 원래 테이블 모양
Config.ExistingTables = { 'vw_prop_casino_blckjack_01', 'vw_prop_casino_blckjack_01b', 'vw_prop_casino_3cardpoker_01', 'vw_prop_casino_3cardpoker_01b' }
Config.DealerPed = 's_f_y_casino_01'        -- 블랙잭 · 홀덤 딜러 (없애려면 false)

-- 의자에 앉기 (앉기 버튼을 누르면 내 자리 의자에 앉아요)
--   테이블 의자 자리는 테이블 모델의 Chair_Base_01~04 위치를 써요 (못 찾으면 테이블 앞에 반원으로)
Config.Sit = {
    Scenario = 'PROP_HUMAN_SEAT_CHAIR_MP_PLAYER',
    ChairHeight = 0.5,       -- 의자 바닥에서 엉덩이까지 높이 (공중에 뜨거나 파묻히면 조절)
    ChairBack = 0.0,         -- 의자 자리를 테이블에서 더 멀리(+) / 가까이(-)
    -- 슬롯머신 의자는 슬롯머신 모델에 붙어 있어요 (따로 된 의자가 없어요) → 기계 위치에서 잰 자리에 앉아요
    --   noprop 이면 2m 안의 원래 슬롯머신을 찾아서 그 기계에서 재요
    --   GTA 슬롯머신은 화면 · 의자 쪽이 모델의 -Y 라서 Forward 가 음수예요
    --   기계 뒤에 앉으면 Forward 부호를 바꾸고, 앞뒤로 어긋나면 크기를, 옆으로 어긋나면 Side, 파묻히거나 뜨면 Height,
    --   의자에는 맞게 앉았는데 등을 돌리고 있으면 Turn = 180
    SlotSeat = { Forward = -0.85, Side = 0.0, Height = 0.75, Turn = 0.0 },
}

-- 게임 규칙
Config.Games = {
    blackjack = {
        label = '블랙잭',
        Seats = 4,
        MinBet = 100, MaxBet = 50000,
        BetSeconds = 15,      -- 누가 처음 건 뒤 이 시간 동안 다른 사람도 걸 수 있어요
        ActSeconds = 25,      -- 히트 / 스탠드 고르는 시간 (넘기면 스탠드)
        ShowSeconds = 7,      -- 결과 보여주는 시간
        Decks = 6, CutAt = 60,
    },
    slots = {
        label = '슬롯머신',
        Seats = 1,
        MinBet = 100, MaxBet = 10000,
        SpinSeconds = 2.5,               -- 한 번 돌리고 다음까지 (릴 도는 시간)
        -- 같은 그림 3개 → pay 배, 체리 2개 → TwoCherry 배 (건 칩 포함). 기본값은 오래 돌리면 약 95.6% 를 돌려줘요
        --   777 = 잭팟 ×7777 (약 9만 4천 번에 한 번) · 💎💎💎 ×70 (약 750 번에 한 번)
        --   ⚠️ pay 나 weight 를 바꾸면 돌려주는 비율이 크게 바뀌어요. 7 의 weight 를 올리면 카지노가 크게 잃어요 (8 이면 약 436%)
        CherryId = 'cherry', TwoCherry = 2,
        Symbols = {
            { id = 'cherry',  icon = '🍒', weight = 22, pay = 6 },
            { id = 'lemon',   icon = '🍋', weight = 24, pay = 10 },
            { id = 'bell',    icon = '🔔', weight = 20, pay = 15 },
            { id = 'bar',     icon = 'BAR', weight = 13, pay = 30 },
            { id = 'seven',   icon = '7',  weight = 2,  pay = 7777, jackpot = true },
            { id = 'diamond', icon = '💎', weight = 10, pay = 70 },
        },
    },
    holdem = {
        label = '텍사스 홀덤',
        Seats = 4,                       -- 테이블 의자가 4개예요
        SmallBlind = 500, BigBlind = 1000,
        MinBuy = 2000, MaxBuy = 50000,   -- 테이블에 가지고 앉는 칩
        ActSeconds = 30,                 -- 내 차례 시간 (넘기면 체크, 못 하면 폴드)
        KickAfterTimeouts = 2,           -- 연속으로 시간을 넘기면 자리에서 일으켜요 (남은 칩은 돌려줘요)
        ShowSeconds = 8,
        NextHandSeconds = 4,
        StartDelay = 5,                  -- 두 명이 모이면 이 시간 뒤 시작
        RakePercent = 0,                 -- 카지노 수수료 % (플랍 전에 끝나면 안 받아요)
        RakeCap = 500,                   -- 한 판 수수료 최대
    },
}

-- 빠른 베팅 버튼
Config.QuickBets = { 100, 500, 1000, 5000, 10000 }
Config.QuickChips = { 10000, 50000, 100000, 500000 }   -- 칩 교환소 빠른 버튼 (ChipUnit 의 배수)

-- 소리 볼륨 (0 = 끔, 1 = 최대)
Config.Sound = {
    Slot = 0.2,      -- 슬롯머신: 릴 도는 소리 (html/sounds/slotmachine.mp3) · 릴 멈춤 · 당첨 · 꽝
    Card = 0.3,      -- 카드 소리 (sounds/card.mp3: 나눠 주기 · 히트 · 플랍 · 공개 · 폴드) · 판이 끝난 뒤 카드 섞기 (sounds/shuffle.mp3)
    Table = 0.35,    -- 칩 (sounds/chips.mp3) · 체크 톡톡 · 스탠드 · 테이블 당첨
}

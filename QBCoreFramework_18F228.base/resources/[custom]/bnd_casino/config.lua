Config = {}

--------------------------------------------------------------------------------
-- 선누도 카지노 (bnd_casino) — 다이아몬드 카지노 안 (bob74_ipl 실내, 맵 파일 없음)
--   칩 교환소: 현금 ↔ 카지노 칩 (아이템 casinochips)
--   블랙잭 · 바카라: 딜러(카지노)와 하는 게임
--   텍사스 홀덤: 플레이어끼리 (카지노는 수수료만)
--   모든 카드 · 돈 계산은 서버가 해요 (개발 규칙 5)
--------------------------------------------------------------------------------

Config.ChipItem = 'casinochips'    -- qb-core shared/items.lua 에 있는 칩 아이템
Config.ChipPrice = 1               -- 칩 1개 = 1원
Config.PayWith = 'cash'            -- 칩 살 때 / 팔 때 쓰는 돈 ('cash' 현금, 'bank' 통장)

Config.UseDistance = 2.2           -- 테이블 · 교환소에서 [E] 가 뜨는 거리
Config.ServerDistance = 5.0        -- 서버가 허용하는 거리 (이보다 멀어지면 자리에서 일어나요)

-- 지도 표시 (카지노 정문)
Config.Blip = { pos = vector3(924.5, 46.5, 81.1), sprite = 679, colour = 4, name = '다이아몬드 카지노' }

-- 칩 교환소 (카지노 안 창구). ⚠️ 추정값이에요. 그 자리에서 창구를 바라보고 /casinocashier
Config.Cashier = vector4(1116.0, 219.9, -49.44, 70.0)
Config.CashierPed = 'u_f_m_casinocash_01'   -- 창구 직원 (없애려면 false)

-- 테이블 모양 (테이블을 놓을 때 같이 깔아요. 원래 있는 테이블을 쓰려면 /casinotable add 게임 noprop)
Config.TableProps = {
    blackjack = 'vw_prop_casino_blckjack_01',
    baccarat  = 'vw_prop_casino_3cardpoker_01',
    holdem    = 'vw_prop_casino_3cardpoker_01',
}
Config.DealerPed = 's_f_y_casino_01'        -- 블랙잭 · 바카라 딜러 (없애려면 false)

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
    baccarat = {
        label = '바카라',
        Seats = 6,
        MinBet = 100, MaxBet = 50000,
        BetSeconds = 20,
        ShowSeconds = 9,
        Decks = 8, CutAt = 30,
    },
    holdem = {
        label = '텍사스 홀덤',
        Seats = 6,
        SmallBlind = 50, BigBlind = 100,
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

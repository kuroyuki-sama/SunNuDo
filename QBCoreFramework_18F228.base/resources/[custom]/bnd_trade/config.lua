Config = {}

Config.RequestRange = 3.0      -- 거래 요청: 이 거리(m) 안의 가장 가까운 사람
Config.KeepRange = 5.0         -- 거래 중 이보다 멀어지면 취소
Config.CarRange = 20.0         -- 밖에 나와 있는 차는 내 근처(m) · 아무도 안 탄 차만 (차고에 있는 차는 어디서나)
Config.InviteSeconds = 30      -- 요청 답을 기다리는 시간
Config.Countdown = 3           -- 둘 다 확정하면 이만큼(초) 뒤에 거래
Config.MaxMoney = 10000000000  -- 현금 · 은행 이체 한 번에 최대

-- 거래할 수 없는 아이템 (출근 장비 = info.bnd_duty 는 따로 막아요)
Config.Blocked = {
    id_card = true, driver_license = true, weaponlicense = true, phone = true,
}

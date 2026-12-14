Config = {}

-- 단계 (` 키를 짧게 누를 때마다 다음 단계). 거리는 미터
Config.Presets = {
    { 2,  '속삭임' },
    { 8,  '보통' },
    { 15, '크게' },
    { 30, '외침' },
}
Config.Default = 8        -- 처음 들어왔을 때 범위
Config.Min = 1            -- 휠로 줄일 수 있는 최소
Config.Max = 40           -- 휠로 늘릴 수 있는 최대
Config.Step = 1           -- 휠 한 칸에 몇 m
Config.ListenRange = 50   -- 내가 남의 목소리를 들을 수 있는 최대 거리 (m) · 내 말하는 범위와 따로예요 (확성기 거리보다 작으면 확성기 거리로)

Config.Key = 'GRAVE'      -- ` 키 (숫자 1 왼쪽). 누른 채 휠 = 세밀 조절
Config.ShowRing = true    -- 바꿀 때 발밑에 범위 원 보여 주기
Config.RingSeconds = 2.0  -- 바꾼 뒤 원이 보이는 시간

-- voice_useNativeAudio 가 켜져 있으면 게임 소리 거리가 실제보다 크게 잡혀서 줄여서 넘겨요
-- (pma-voice 기본값 기준 약 0.45). 실제로 들리는 거리가 원보다 넓거나 좁으면 이 숫자만 조절하세요
Config.NativeFactor = 0.45

-- 확성기 (megaphone 아이템): 쓰면 손에 들고 목소리가 멀리까지 들려요. 다시 쓰거나 X 를 누르면 내려요
Config.Megaphone = {
    Item = 'megaphone',
    Range = 50,               -- 들리는 거리 (m)
    Effect = true,            -- 듣는 사람에게 확성기처럼 지직거리는 소리로 들리게
    AllowInVehicle = true,    -- 차 안에서도 쓰기 (경찰차 방송 등)
    Prop = 'prop_megaphone_01',
    -- 오른손에 쥐는 자리 (손 뼈 28422 기준 · 위치 m · 회전 도). 지금 쓰는 동작(휴대폰 들고 찍는 동작)에 맞춘 값이에요
    --   그래도 어색하면 관리자가 /megafix 로 화살표 키를 눌러 맞추고 Enter 로 저장해요
    Bone = 28422,
    HandPos = { x = 0.0, y = 0.0, z = 0.0 },
    HandRot = { x = 0.0, y = 0.0, z = 80.0 },
}

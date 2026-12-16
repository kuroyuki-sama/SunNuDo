Config = {}

-- 한 사람이 만들 수 있는 캐릭터 수
Config.MaxCharacters = 3

-- 시작 화면 배경 (캐릭터가 앉아 있는 곳)
-- 관리자가 원하는 곳에 서서 /startscene 을 입력하면 그 자리로 바뀌어요. (바라보는 방향 = 캐릭터가 보는 방향)
Config.Scene = vector4(-75.0, -818.5, 327.2, 340.0) -- 메이즈 은행 옥상
Config.SceneHour = 22   -- 시작 화면 시간 (밤 10시)
Config.SceneMinute = 30

-- 스폰 포인트 선택 화면 (버스 정류장 카메라)
-- 관리자가 원하는 곳에서 카메라(시점)를 맞추고 /spawnscene 을 입력하면 그 시점으로 바뀌어요.
Config.SpawnCam = { pos = vector3(222.6, -858.1, 30.9), rot = vector3(-4.0, 0.0, 250.0) }

-- 스폰 포인트 (지역별). 관리자는 원하는 곳에 서서 /spawnhere 를 입력하면 좌표를 F8 콘솔에 보여 줘요.
Config.Spawns = {
    { region = '남부', points = {
        -- 시청: bnd_cityhall 이 켜져 있으면 그 시청 정문 앞에서 시작해요 (관리자가 /chset entrance 로 옮긴 자리)
        { id = 'cityhall',  label = '시청',             coords = vector4(236.6, -405.0, 47.9, 160.0), from = { res = 'bnd_cityhall', key = 'entrance', out = 2.5 } },
        { id = 'police',    label = '경찰서',           coords = vector4(427.6, -979.6, 30.7, 90.0) },
        { id = 'hospital',  label = '병원',             coords = vector4(295.6, -586.6, 43.1, 70.0) },
        { id = 'traffic',   label = '교통정비공사',     coords = vector4(-365.4, -131.8, 38.7, 250.0) },
        { id = 'press',     label = '운송업 / 언론',    coords = vector4(-590.4, -918.0, 23.9, 270.0) },
        { id = 'garbage',   label = '환경 미화',        coords = vector4(-321.6, -1545.9, 31.0, 0.0) },
        { id = 'build',     label = '건설업',           coords = vector4(-97.0, -1013.0, 27.3, 160.0) },
        { id = 'clean',     label = '청소업',           coords = vector4(-48.5, -1757.5, 29.4, 50.0) },
        { id = 'airport',   label = '공항',             coords = vector4(-1037.7, -2737.9, 20.17, 327.0) },
        { id = 'beach',     label = '베스푸치 해변',    coords = vector4(-1340.0, -1278.0, 4.9, 110.0) },
    } },
    { region = '북부', points = {
        { id = 'sandy',     label = '샌디 쇼어',        coords = vector4(1961.0, 3740.0, 32.3, 300.0) },
        { id = 'sandyhosp', label = '샌디 병원 · 경찰서', coords = vector4(1840.5, 3668.0, 33.7, 210.0) },
        { id = 'paleto',    label = '팔레토 베이',      coords = vector4(-138.0, 6360.0, 31.5, 45.0) },
        { id = 'paletohosp', label = '팔레토 병원',     coords = vector4(-243.0, 6324.0, 32.4, 225.0) },
    } },
}
-- 게임에 들어올 때 GTA 캐릭터 바꾸기처럼 하늘에서 내려오며 화면이 맞춰지는 효과
Config.SwitchEffect = true
Config.SwitchType = 1     -- 0 = 높이 (오래) · 1 = 중간 · 2 = 낮게 (짧게)

Config.NewDefaultSpawn = 'cityhall' -- 새 캐릭터 화면에서 처음 골라져 있는 곳

-- 스폰 제한: 누구나 시청 · 직업이 있으면 그 직업 건물 (아래 표) · 집이 있으면 우리 집 (bnd_property). 갱단은 따로 없어요.
--   관리자는 모든 곳. 마지막 접속 지역은 AllowLastSpawn 으로 켜고 꺼요.
Config.BaseSpawns = { 'cityhall' }
Config.JobSpawns = {
    police    = { 'police', 'sandyhosp' },              -- 미션 로우 · 샌디 경찰서
    ambulance = { 'hospital', 'sandyhosp', 'paletohosp' },
    traffic   = { 'traffic' },
    reporter  = { 'press' },
    trucker   = { 'press' },
}
Config.AllowLastSpawn = true

-- 처음 받는 아이템 중 빼고 싶은 것 (운전면허는 시험을 봐서 따도록)
-- 처음 시작할 때 안 주는 기본 아이템 (휴대폰은 아이템 없이도 쓰고, 신분증은 K 로 보여줘요)
Config.SkipStarterItems = { driver_license = true, phone = true, id_card = true }

-- 이름 글자 수
Config.LastNameMax = 4
Config.FirstNameMax = 6

-- 화면 글자
Config.ServerName = '선누도'
Config.CardTitle = 'SUNNUDO ID CARD'
Config.Mayor = '선누도 시장'

--------------------------------------------------------------------------------
-- ESC 메뉴
--------------------------------------------------------------------------------
Config.PauseMenu = true   -- false 면 ESC 를 누르면 GTA 기본 메뉴가 바로 떠요
Config.MapKey = 'G'       -- 전체 지도 바로 열기 키 (게임 설정 › 키 설정 › FiveM 에서 바꿀 수 있어요)

-- 이모트 탭 (dict/anim = 동작, scenario = 상황 동작, flag 49 = 걸으면서 가능)
Config.Emotes = {
    { label = '손 흔들기', icon = '👋', dict = 'friends@frj@ig_1', anim = 'wave_a', flag = 49 },
    { label = '팔짱 끼기', icon = '🙅', dict = 'amb@world_human_hang_out_street@female_arms_crossed@base', anim = 'base', flag = 49 },
    { label = '경례', icon = '🫡', dict = 'mp_player_int_uppersalute', anim = 'mp_player_int_salute', flag = 49 },
    { label = '박수', icon = '👏', dict = 'amb@world_human_cheering@male_a', anim = 'base', flag = 1 },
    { label = '엄지 척', icon = '👍', dict = 'anim@mp_player_intincarthumbs_upbodhi@ps@', anim = 'enter', flag = 48 },
    { label = '손 들기', icon = '🙌', dict = 'random@mugging3', anim = 'handsup_standing_base', flag = 49 },
    { label = '생각하기', icon = '🤔', dict = 'misscarsteal4@aliens', anim = 'rehearsal_base_idle_director', flag = 49 },
    { label = '바닥에 앉기', icon = '🧘', dict = 'amb@world_human_picnic@male@base', anim = 'base', flag = 1 },
    { label = '무릎 꿇기', icon = '🧎', dict = 'amb@medic@standing@kneel@base', anim = 'base', flag = 1 },
    { label = '벽에 기대기', icon = '🧍', scenario = 'WORLD_HUMAN_LEANING' },
    { label = '담배 피우기', icon = '🚬', scenario = 'WORLD_HUMAN_SMOKING' },
    { label = '휴대폰 보기', icon = '📱', scenario = 'WORLD_HUMAN_STAND_MOBILE' },
    { label = '누워서 쉬기', icon = '😴', scenario = 'WORLD_HUMAN_SUNBATHE_BACK' },
    { label = '춤 1', icon = '💃', dict = 'anim@amb@nightclub@mini@dance@dance_solo@male@var_a@', anim = 'high_center', flag = 1 },
    { label = '춤 2', icon = '🕺', dict = 'anim@amb@nightclub@mini@dance@dance_solo@male@var_b@', anim = 'high_center', flag = 1 },
}

-- 키 가이드 탭
Config.KeyGuide = {
    { key = 'G', desc = '전체 지도' },
    { key = 'M', desc = '휴대폰' },
    { key = 'F7', desc = '파티 창' },
    { key = 'K', desc = '신분증 보여 주기' },
    { key = 'TAB', desc = '가방 (인벤토리)' },
    { key = 'E', desc = '상호작용' },
    { key = 'L', desc = '차 문 잠그기 / 열기' },
    { key = 'Y', desc = '파티 초대 수락' },
    { key = 'N', desc = '무전 / 말하기 (설정에 따라)' },
    { key = 'F2', desc = '퀵슬롯 (차량 · 시민 행동 · 음식 · 직업)' },
    { key = 'F', desc = '차 타기 / 내리기' },
    { key = 'B', desc = '안전벨트' },
    { key = 'F5', desc = '업무 종료' },
    { key = 'ESC', desc = '이 메뉴' },
}

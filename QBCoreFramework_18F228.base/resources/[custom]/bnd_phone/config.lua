Config = {}

-- 휴대폰 여는 키 (게임 설정 > 키 설정 > FiveM 에서 바꿀 수 있어요)
Config.OpenKey = 'M'

-- 휴대폰 아이템이 있어야 열리게 할지 (QBCore 기본 아이템 이름: phone)
Config.RequireItem = false   -- true 로 바꾸면 가방에 휴대폰(phone)이 있어야 쓸 수 있어요
Config.ItemName = 'phone'

-- 카메라 사진 업로드
-- 사진은 게임 안에 저장할 수 없어서 인터넷 사진 저장소에 올려야 해요.
--   'fivemanage' : https://fivemanage.com 무료 가입 → API 키를 아래에 넣기 (추천, 사진 주소가 사라지지 않음)
--   'discord'    : 디스코드 채널 웹훅 주소를 넣기 (사진 주소가 하루쯤 지나면 안 열릴 수 있어요)
--   ''           : 사용 안 함 (카메라 대신 갤러리에서 사진 주소를 붙여 넣을 수만 있어요)
Config.Camera = {
    Provider = '',
    FivemanageKey = '',
    DiscordWebhook = '',
    VideoSeconds = 15,   -- 동영상 최대 길이(초). 길수록 파일이 커져서 올리는 데 오래 걸려요
}

-- 은행 송금
Config.Bank = {
    MaxTransfer = 1000000000, -- 한 번에 보낼 수 있는 최대 금액
    MinTransfer = 1,
}

-- 통합 서비스 앱 (호출)
-- 기관마다 호출 사유를 고르면, 근무 중인 직원에게 호출이 가고 직원이 '수락'하면 배정돼요.
--   jobs    : 이 기관 직원으로 볼 QBCore 직업 이름들
--   reasons : 호출 사유. 사유에 jobs 를 따로 적으면 그 직업만 호출을 받아요 (예: 택시는 traffic 직업만)
--   kind    : 'call' 이면 상태가 '통화 가능', 'service' 면 '서비스 가능' 으로 보여요
--   done    : 자동 완료 조건 (사유마다)  'arrive' = 직원이 호출 위치에 도착하면 (기본) · 'board' = 호출한 사람이 직원 차에 타면 · 'manual' = 직원이 직접 완료
Config.Services = {
    { id = 'police', label = '경찰', sub = '범죄 신고 · 긴급 출동 요청', icon = '🚓', color = '#1f4fa8', kind = 'call', jobs = { 'police' },
        reasons = {
            { id = 'crime',    label = '범죄 신고',     icon = '🚨' },
            { id = 'accident', label = '교통사고 신고', icon = '💥' },
            { id = 'protect',  label = '신변 보호 요청', icon = '🛡️' },
        } },
    { id = 'ems', label = 'EMS', sub = '응급 · 구조 · 의료 지원 요청', icon = '🚑', color = '#d93636', kind = 'call', jobs = { 'ambulance' },
        reasons = {
            { id = 'injury',   label = '부상자 구조', icon = '🩹' },
            { id = 'medical',  label = '의료 지원',   icon = '💊' },
            { id = 'transfer', label = '병원 이송',   icon = '🏥' },
        } },
    { id = 'press', label = '언론', sub = '제보 · 취재 요청', icon = '🎥', color = '#333333', kind = 'call', jobs = { 'reporter' },
        reasons = {
            { id = 'tip',       label = '사건 제보', icon = '📰' },
            { id = 'interview', label = '취재 요청', icon = '🎤' },
        } },
    { id = 'traffic', label = '교통정비공사', sub = '도로 및 차량 지원 요청', icon = '🛠️', color = '#c0392b', kind = 'call', jobs = { 'traffic' },
        reasons = {
            { id = 'taxi',   label = '택시 서비스', icon = '🚕', jobs = { 'traffic' }, done = 'board' },   -- 택시 기사 = 교통정비공사 (bnd_taxi) · 손님이 기사 차에 타면 완료
            { id = 'repair', label = '차량 수리',   icon = '🔧', jobs = { 'traffic' }, done = 'manual', hint = '손님 차를 고치면 자동으로 완료돼요' },   -- 수리기사가 차를 고치면 완료 (bnd_mechanic)
        } },
    { id = 'cityhall', label = '시청', sub = '민원 접수 및 운영 문의', icon = '🏛️', color = '#2e8b57', kind = 'service', jobs = { 'cityhall' },
        reasons = {
            { id = 'civil',  label = '민원 접수', icon = '📝' },
            { id = 'ask',    label = '운영 문의', icon = '❓' },
            { id = 'report', label = '불편 신고', icon = '📢' },
        } },
}
Config.ServiceCooldown = 60      -- 메시지를 다시 보내려면 기다려야 하는 초
Config.ServiceExpire = 15 * 60   -- 아무도 수락하지 않은 호출이 저절로 취소되는 시간(초)

-- 톡톡 그룹 채팅
Config.Talk = {
    MaxMembers = 20,
    MaxGroups = 30, -- 한 사람이 들어가 있을 수 있는 방 수
}

-- 선스타그램
Config.Insta = {
    FeedSize = 40,
    CaptionMax = 300,
    CommentMax = 150,
}

-- 글자 수 제한
Config.MessageMax = 300
Config.NoteMax = 2000

-- 선포티파이 (음악 앱)
-- 라디오: GTA5 안에 있는 라디오 방송국을 걸어 다니면서도 들을 수 있어요. (나만 들려요)
-- 이름이 없는 방송국은 서버 게임 버전(sv_enforceGameBuild)이 낮으면 안 나올 수 있어요.
Config.Radio = {
    { id = 'RADIO_02_POP',           label = 'Non-Stop-Pop FM',        genre = '팝' },
    { id = 'RADIO_01_CLASS_ROCK',    label = 'Los Santos Rock Radio',  genre = '클래식 록' },
    { id = 'RADIO_03_HIPHOP_NEW',    label = 'Radio Los Santos',       genre = '힙합' },
    { id = 'RADIO_09_HIPHOP_OLD',    label = 'West Coast Classics',    genre = '올드 힙합' },
    { id = 'RADIO_07_DANCE_01',      label = 'Soulwax FM',             genre = '일렉트로닉' },
    { id = 'RADIO_14_DANCE_02',      label = 'FlyLo FM',               genre = '일렉트로닉' },
    { id = 'RADIO_16_SILVERLAKE',    label = 'Radio Mirror Park',      genre = '인디' },
    { id = 'RADIO_18_90S_ROCK',      label = 'Vinewood Boulevard',     genre = '록' },
    { id = 'RADIO_04_PUNK',          label = 'Channel X',              genre = '펑크' },
    { id = 'RADIO_06_COUNTRY',       label = 'Rebel Radio',            genre = '컨트리' },
    { id = 'RADIO_08_MEXICAN',       label = 'East Los FM',            genre = '라틴' },
    { id = 'RADIO_12_REGGAE',        label = 'Blue Ark',               genre = '레게' },
    { id = 'RADIO_13_JAZZ',          label = 'WorldWide FM',           genre = '재즈 · 월드' },
    { id = 'RADIO_15_MOTOWN',        label = 'The Lowdown 91.1',       genre = '소울' },
    { id = 'RADIO_17_FUNK',          label = 'Space 103.2',            genre = '펑크(Funk)' },
    { id = 'RADIO_20_THELAB',        label = 'The Lab',                genre = '힙합' },
    { id = 'RADIO_21_DLC_XM17',      label = 'Blonded Los Santos',     genre = 'R&B' },
    { id = 'RADIO_22_DLC_BATTLE_MIX1_RADIO', label = 'LS Underground Radio', genre = '클럽' },
    { id = 'RADIO_23_DLC_XM19_RADIO', label = 'iFruit Radio',          genre = '힙합 · 팝' },
    { id = 'RADIO_05_TALK_01',       label = 'WCTR',                   genre = '토크' },
    { id = 'RADIO_11_TALK_02',       label = 'Blaine County Radio',    genre = '토크' },
}

-- 내 음악: 인터넷 음악 파일 주소(https://...mp3 등)를 넣어서 들을 수 있어요. (나만 들려요)
-- 저작권이 있는 노래는 서버에서 틀면 문제가 될 수 있어요. 무료 음원이나 직접 만든 음악을 쓰세요.
Config.Music = {
    MaxTracks = 100,      -- 한 사람이 저장할 수 있는 곡 수
    Speaker = true,       -- 📢 주변에 틀기 (근처 사람도 같은 곡을 같이 들어요)
    SpeakerRange = 20.0,  -- 주변에 틀 때 들리는 거리 (m). 가까울수록 크게 들려요
    -- 음악 올리기: 휴대폰 › 선포티파이 › 내 음악 › + › 내 PC 에서 올리기 (코드 6자리 → PC 브라우저로 파일 올리기)
    --   파일은 이 서버 bnd_phone/uploads 에 저장돼요 (GitHub 에는 안 올라가요). 자동으로 지우는 건 없고, 관리자 /musicclean = 지운 캐릭터 곡 정리
    --   올리는 페이지는 http://<서버 IP:포트>/bnd_phone/upload (휴대폰이 접속한 서버 주소로 알려 줘요). 다른 주소를 쓰려면 BaseUrl
    --   듣는 건 게임 연결로 보내고 (SendKBps: 한 사람에게 초당 몇 KB), 받은 곡은 그 사람 PC 에 저장돼서 다음부턴 바로 나와요
    Upload = { Enabled = true, MaxMB = 15, MaxPerPlayer = 30, CodeMinutes = 10, BaseUrl = '', SendKBps = 1024 },

    -- 선누도 음악 (서버 공용 곡): 모든 사람이 선포티파이 › 선누도 탭에서 틀 수 있어요
    --   1) 음원 파일(mp3 · ogg · m4a)을 bnd_phone/html/music/ 폴더에 넣고
    --   2) 아래에 { title = '곡 이름', artist = '부른 사람', file = '파일 이름.mp3' } 로 적어요
    --   파일은 접속하는 사람 PC로 내려받아져요. 곡당 몇 MB 정도로 가볍게, 저작권 문제가 없는 곡만 넣어 주세요.
    Library = {
        -- { title = '선누도 테마', artist = '선누도', file = 'sunnudo_theme.mp3' },
        -- 음원 파일은 GitHub 에 올라가지 않아요 (.gitignore). 서버 PC 의 html/music 폴더에 직접 넣어 두세요.
        --   file 은 html/music 폴더에 있는 파일 이름과 똑같이 (띄어쓰기 · 대소문자 포함) 적어요
        --   alt = { ... } 에 다른 이름을 더 적어 두면, file 이 없을 때 그 이름들도 찾아봐요
        { title = 'All I Want for Christmas Is You', artist = 'Toad', file = 'toad_christmas.mp3', alt = { 'All I want for Christmas is you - Toad.mp3' } },
        { title = 'Sunshine', artist = 'OneRepublic', file = 'onerepublic_sunshine.mp3', alt = { 'OneRepublic - Sunshine.mp3' } },
    },
}

-- 배경화면 (설정 앱에서 고를 수 있어요)
Config.Wallpapers = {
    { id = 'mint',   label = '민트',   css = 'linear-gradient(160deg,#9fe3b5 0%,#3fa86b 55%,#1f6e48 100%)' },
    { id = 'sky',    label = '하늘',   css = 'linear-gradient(160deg,#a8d8ff 0%,#4b8be0 60%,#2a4fa8 100%)' },
    { id = 'sunset', label = '노을',   css = 'linear-gradient(160deg,#ffd3a5 0%,#fd6585 60%,#8b3a8f 100%)' },
    { id = 'night',  label = '밤',     css = 'linear-gradient(160deg,#41436a 0%,#1e1f3b 60%,#0b0c18 100%)' },
    { id = 'peach',  label = '복숭아', css = 'linear-gradient(160deg,#ffe5d9 0%,#ffb4a2 60%,#e5989b 100%)' },
}

-- 전화가 울리는 시간(초). 이 시간 안에 안 받으면 끊기고, 받는 사람에게는 부재중 전화로 남아요
Config.RingSeconds = 20
Config.ServiceArriveRadius = 25.0  -- 서비스 호출: 직원이 이 거리(m) 안에 오면 '도착' 으로 보고 자동 완료
Config.UnstuckCooldown = 180      -- 끼임 탈출 앱을 다시 쓸 수 있을 때까지 (초)
Config.UnstuckWait = 3            -- 끼임 탈출: 이 시간(초) 동안 가만히 있으면 빠져나와요
Config.SpeakerRange = 3.0        -- 스피커폰을 켜면 이 거리(m) 안 사람도 통화를 듣고 말할 수 있어요

-- 경찰 업무 앱 (경찰만 보여요): 출동 · 인원 위치 · 청장은 전체 경찰 상세 조회
Config.PoliceApp = {
    Job = 'police',
    ChiefGrade = 4,          -- 이 계급(grade) 이상이거나 boss 면 청장 화면 (qb 기본 police: 4 = Chief)
    ShowOffDutyToAll = false, -- true 면 일반 경찰도 퇴근한 동료까지 봐요
    WantedMinutes = { 10, 30, 60, 120 },   -- 수배 요청 때 고를 수 있는 시간 (bnd_police Config.Wanted.Minutes 와 같게)

    -- 벌금 (경찰청 MDT › 벌금): 가까이 있는 사람에게 사유와 금액을 정해 물려요
    --   계좌에서 바로 빠져요 (잔고가 모자라면 계좌가 마이너스가 돼요)
    Fine = {
        Max = 5000000,          -- 한 번에 물릴 수 있는 최대 금액 (원)
        Range = 15.0,           -- 이 거리(m) 안에 있는 사람에게만
        OfficerCut = 100,       -- 벌금의 몇 %를 물린 경찰에게 줄지 (계좌) · 100 = 벌금 전부가 징수한 경찰에게
        Presets = {             -- 빠른 선택 (사유 · 금액)
            { reason = '신호 위반', amount = 100000 },
            { reason = '과속', amount = 200000 },
            { reason = '난폭 운전', amount = 300000 },
            { reason = '음주 운전', amount = 1000000 },
            { reason = '무면허 운전', amount = 500000 },
            { reason = '공무 집행 방해', amount = 1000000 },
            { reason = '폭행', amount = 1500000 },
            { reason = '불법 무기 소지', amount = 2000000 },
        },
    },
}

-- 뉴스 라이브: 방송국 사람이 뉴스 앱에서 라이브를 켜면, 시청자는 뉴스 앱에서 [시청하기] 로 기자 카메라 화면과 목소리를 실시간으로 봐요
--   방송국 전체에서 라이브는 한 번에 하나만 돼요
Config.Live = {
    Enabled = true,
    Jobs = { 'reporter' },     -- 라이브를 켤 수 있는 직업
    MaxMinutes = 60,           -- 한 번 라이브 최대 시간 (분) · 0 이면 제한 없음
    Volume = 1.0,              -- 시청자에게 들리는 기자 목소리 크기 (0.0 ~ 1.0)
    CullRadius = 5000.0,       -- 시청하는 동안 멀리 있는 사람 · 차도 보이게 받는 거리 (m)
    Prop = 'prop_v_cam_01',    -- 기자가 어깨에 메는 방송 카메라
    AnimDict = 'missfinale_c2mcs_1', Anim = 'fin_c2_mcs_1_camman',
    PhoneFrame = true,         -- 시청 화면을 가로로 눕힌 휴대폰 안에 보여줘요 (Space 로 전체 화면 ↔ 휴대폰)
    PhoneWidth = 0.72,
    Chat = { Enabled = true, MaxLength = 80, Cooldown = 1500, Keep = 40 },   -- 실시간 댓글 (Enter 로 쓰기) · 글자 수 · 연속 작성 간격(ms) · 화면에 남는 개수         -- 가로 휴대폰 너비 (화면 너비 비율) · html/style.css 의 --lwp 와 같게
}

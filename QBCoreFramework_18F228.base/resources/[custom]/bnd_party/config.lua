Config = {}

Config.MaxSize = 4            -- 파티 최대 인원
Config.InviteTimeout = 30     -- 초대 유효 시간 (초)
Config.InviteDistance = 0     -- 0이면 거리 상관없이 초대, 숫자를 넣으면 그 거리(m) 안에서만 초대
Config.NearbyDistance = 10.0  -- 파티 창 '근처 플레이어' 목록에 보일 거리 (m)
Config.ShowIdsWhenOpen = true -- 파티 창을 열면 근처 사람 머리 위에 플레이어 번호 표시

-- 키 (게임 설정 > 키 설정 > FiveM 에서 각자 바꿀 수도 있어요)
Config.MenuKey = 'F7'         -- 파티 창 열기
Config.AcceptKey = 'Y'        -- 초대 수락
Config.DeclineKey = 'BACK'    -- 초대 거절 (BACK = 백스페이스)

Config.ShowMemberBlips = true -- 파티원 위치를 지도에 표시
Config.BlipInterval = 2       -- 지도 위치 새로 고침 간격 (초)
Config.PartyChat = true       -- /p 내용 으로 파티 채팅

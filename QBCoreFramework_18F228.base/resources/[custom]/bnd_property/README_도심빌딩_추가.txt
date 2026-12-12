선누도 부동산 — 진짜 집처럼 (12-12)

모든 집이 밖 건물 = 안 내부, 그리고 본 세상 그대로예요 (인스턴스 없음). 집주인 · 손님이 같은 공간에 있어요.
- 스틸트 하우스 8채: 현관 [E] 문 → 그 집 안으로 (GTA 온라인처럼 현관이 가짜라서 순간이동)
- 아파트 · 펜트하우스 10곳: 로비 [E] 엘리베이터 → 층(집) 고르기 → 그 집 안 / 집 안 [E] 엘리베이터 (로비로)
- 스토리 집 6채 (프랭클린 · 마이클 · 트레버 트레일러 · 프랭클린 이모 · 플로이드 · 레스터): 현관 [E] → 그 집 안
  진짜 현관문이 있어서 그냥 걸어 들어오지 못하게 qb-doorlock 으로 잠가 둬요 (아래 4번)
가격은 원 단위.

처음 세팅 (관리자, 순서대로)
1. PR 머지 → 서버 PC 에서 update.bat → 서버 재시작
2. 입구 맞추기: 매물마다 진짜 현관(아파트는 로비 문) 앞에서, 나올 때 볼 방향을 보고
     /propertypoint 매물이름 entrance
   같은 건물 집들(이클립스 4곳 · Integrity Way 2곳 · Del Perro 2곳)은 모두 같은 자리에서 해야 엘리베이터 하나로 묶여요
3. 집 안 도착 자리(= 나가기 자리) 맞추기: [E] 로 들어가서 원하는 자리(아파트는 집 현관 쪽)에서
     /propertyinside
4. 스토리 집 진짜 현관문 잠그기 (qb-doorlock, god 권한)
     /newdoor → 메뉴에서
       문 종류: door (양문이면 double)   설정 파일 이름: sunnudo_houses
       잠김(locked) 켜기 · 잠금 해제 불가(cantunlock) 켜기 · 직업/갱/아이템 비우기
     → 안내에 따라 문을 조준해서 고르기
   할 문: 프랭클린 집 현관 · 마이클 집 현관(+ 정원 쪽 문) · 트레버 트레일러 문 · 프랭클린 이모 집 현관 · 플로이드 집 현관 · 레스터 집 현관
   만든 문은 서버 PC 의 qb-doorlock/configs/sunnudo_houses.lua 에 저장돼요 (GitHub 에는 안 올라가요, update.bat 도 안 막아요)
   그 파일을 보내 주면 저장소에 넣어 둘 수 있어요

매물 이름 (/propertypoint 에 쓰는 이름)
  wild_oats_estate · north_conker_2044 · north_conker_2045 · hillcrest_2862 · hillcrest_2868 · hillcrest_2874
  whispymound_estate · mad_wayne_estate · vinewood_residence(프랭클린) · rockford_mansion(마이클)
  eclipse_penthouse_1~3 · eclipse_apt_3 · integrity_apt_28 · integrity_apt_30 · delperro_apt_4 · delperro_apt_7
  majestic_apt_2 · tinsel_apt_42 · forum_bungalow(프랭클린 이모) · vespucci_apartment(플로이드) · sandy_trailer(트레버) · lester_house

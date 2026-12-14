선누도 습격 1단계 — 에이전시 본부 털기 (bnd_raid)

흐름
1. 거점(지상 범죄자 소굴) 작전 목록 → '에이전시 본부 털기' (크루 = 파티 1~4명)
2. GPS 건물 앞 → [E] 건물에 잠입하기 → 크루만 있는 공간(인스턴스)
3. 사무실 층 · 지하 주차장 곳곳 [E] 뒤지기 (기밀 자리에서 노트북), 지하 금고는 드릴로 뚫고 비우기, 경비가 지켜요
4. [E] 건물 밖으로 나가기 → 장물을 들고 있으면 경찰에 신고 + 10분 위치 추적
5. 거점 [E] 장물 넘기기 → 검은돈 + 평판 -20 → 크루가 다 넘기면 작전 성공
실패: 30분 넘김 · 안에서 크루 전원 쓰러짐 · 관리자 /raidstop

처음 세팅 (관리자) — 자리는 points.json 에 저장돼요
1. /raidshow  : 지금 자리들을 화면에 표시 (다시 치면 끔)
2. 건물 앞 길에서            /raidpoint street
3. /raidgo inside 로 사무실 층에 가서 도착 · 나가는 문 자리에서   /raidpoint inside
   지하로 내려가는 곳(엘리베이터 · 계단)에서                    /raidpoint down
4. /raidgo garage 로 지하에 가서 도착 · 올라가는 곳에서          /raidpoint garage  그리고  /raidpoint up
   금고 앞에서                                                  /raidpoint vault
5. 털 자리 (서랍 · 금고 · 책상) 마다                            /raidpoint loot   (기밀 노트북 자리는 /raidpoint loot quest)
6. 경비 자리마다 (바라보는 방향 그대로)                          /raidpoint guard
   잘못 찍으면 /raidpoint undo loot · /raidpoint undo guard · 전부 지우기 /raidpoint clear loot
7. 거점 장물 넘기는 곳 (기본: 소굴 작전관 옆)                    /raidpoint handin
8. 테스트: /raidstart (내 파티로 바로 시작, 쿨다운 무시) · /raidstop

설정: config.lua (시간 · 쿨다운 · 드릴 필요 · 장물 값 · 평판 · 경비 무기/체력)

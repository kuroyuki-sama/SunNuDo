선누도 맵 폴더 [maps]
=====================
GitHub 저장소에 들어 있어요. update.bat 으로 받으면 같이 와요.

위치: QBCoreFramework_18F228.base\resources\[maps]\
server.cfg 에 한 줄:  ensure [maps]     ([defaultmaps] 줄 아래)

들어 있는 것 (헬스장 맵, bnd_gym 2번)
- lks_gym    Pump & Run GYM (Lokas, GTA5-Mods)          모닝우드  -1258.9, -360.8, 37.3

식당 (bnd_work 요리 일터)
- uniqx_burgershot  BURGERSHOT 2023 (uNiqx, GTA5-Mods)   베스푸치 -1207.5, -905.0
  ⚠️ 베스푸치 vb_03 구역 원래 파일 15개(충돌 · 가림 · 길 소품 · 밤 불빛)를 바꿔요.
     근처에 건물이 사라지거나 비쳐 보이면 txAdmin 콘솔에서 stop uniqx_burgershot 하고 재접속

주의
- lks_gym 은 [defaultmaps]/dealer_map (차량 판매점, qb-vehicleshop 용) 과 같은 건물을 바꿔요.
  qb-vehicleshop 이 꺼져 있어서 dealer_map 은 [off] 로 옮겼어요. 다시 켜면 둘 중 하나가 깨져요.
- uniqx_burgershot  Burgershot 2023 (uNiqx, GTA5-Mods)    베스푸치 -1207.5, -905.0, 12.9  (식당 · 주방 → bnd_cook 요리 자리)
  ※ 원래 GTA 파일 15개를 바꿔요 (vb_03 블록 · 가림 파일 vb_occl_01 포함). 주변 건물이 사라지거나 깨지면 stop uniqx_burgershot

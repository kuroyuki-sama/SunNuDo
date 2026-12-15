선누도 맵 폴더 [maps]
=====================
GitHub 저장소에 들어 있어요. update.bat 으로 받으면 같이 와요.

위치: QBCoreFramework_18F228.base\resources\[maps]\
server.cfg 에 한 줄:  ensure [maps]     ([defaultmaps] 줄 아래)

들어 있는 것 (헬스장 맵, bnd_gym 2번)
- lks_gym    Pump & Run GYM (Lokas, GTA5-Mods)          모닝우드  -1258.9, -360.8, 37.3
- vw_upna    Up-n-Atom 버거 실내 v1.1 (frdfare, GTA5-Mods · Legacy 용)  바인우드  80.76, 273.01, 110.21  · bnd_cook 3번 식당
- moreo_taco  Taco Restaurant MLO (Moreo Design, GTA5-Mods)  베스푸치  -1160.2, -1255.9, 6  · bnd_cook 4번 식당
    베스푸치 vb_22 블록 겉모습 · 지형 · 충돌 파일(vb_22_b1.ydr, vb_22_terrain.ydr, vb_22_0.ybn 등)도 바꿔요. 같은 블록을 바꾸는 다른 맵과 같이 쓰면 깨져요.
- sunnudo_church  선누도 성당 MLO (Church Interior 1.0, Bobo Boss, GTA5-Mods)  시너 스트리트 370.6, -926.0, 28.4
    다운타운 dt1_16 건물 겉모습 파일(dt1_16_build4.ydr 등)도 바꿔요. 같은 건물을 바꾸는 다른 맵과 같이 쓰면 깨져요.

주의
- lks_gym 은 [defaultmaps]/dealer_map (차량 판매점, qb-vehicleshop 용) 과 같은 건물을 바꿔요.
  qb-vehicleshop 이 꺼져 있어서 dealer_map 은 [off] 로 옮겼어요. 다시 켜면 둘 중 하나가 깨져요.

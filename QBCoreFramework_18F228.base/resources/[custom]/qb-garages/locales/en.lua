local Translations = {
    error = {
        no_vehicles = '여기 넣어 둔 차가 없어요.',
        not_depot = '차가 견인소에 없어요.',
        not_owned = '이 차는 넣을 수 없어요.',
        not_correct_type = '여기엔 이 종류의 차를 넣을 수 없어요.',
        not_enough = '돈이 모자라요.',
        no_garage = '없음',
        vehicle_occupied = '차 안에 사람이 있어서 넣을 수 없어요.',
        vehicle_not_tracked = '차 위치를 찾지 못했어요.',
        no_spawn = '주변이 막혀 있어서 꺼낼 수 없어요.'
    },
    success = {
        vehicle_parked = '차를 넣었어요.',
        vehicle_tracked = '차 위치를 지도에 표시했어요.',
    },
    status = {
        out = '꺼내 둠',
        garaged = '보관 중',
        impound = '경찰 압수',
        house = '집',
    },
    info = {
        car_e = '[E] 공영 주차장',
        sea_e = '[E] 보트 보관소',
        air_e = '[E] 격납고',
        rig_e = '[E] 트럭 주차장',
        depot_e = '[E] 견인소',
        house_garage = '[E] 집 차고',
    }
}

Lang = Lang or Locale:new({
    phrases = Translations,
    warnOnMissing = true
})
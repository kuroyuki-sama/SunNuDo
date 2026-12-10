-- shared/utils.lua
-- 클라이언트 & 서버 양쪽에서 공용으로 사용하는 유틸리티 함수들
-- (WorkPlace · WorkJosa · WorkFindJob 은 config.lua 에 있어요. 같은 함수를 두 번 만들지 않기)

function WorkDist(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, (a.z or 0) - (b.z or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function WorkDist2D(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

function WorkRand(range)
    if type(range) == 'table' then
        return math.random(range[1], range[2])
    end
    return math.random(1, range)
end
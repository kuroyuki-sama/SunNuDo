-- shared/utils.lua
-- 클라이언트 & 서버 양쪽에서 공용으로 사용하는 유틸리티 함수들

function WorkJosa(word, withFinal, withoutFinal)
    local last = nil
    for _, code in utf8.codes(word) do last = code end
    if last and last >= 0xAC00 and last <= 0xD7A3 and (last - 0xAC00) % 28 ~= 0 then
        return word .. withFinal
    end
    return word .. withoutFinal
end

function WorkFindJob(arg)
    if not arg then return nil end
    if Config.Jobs[arg] then return arg end
    for id, job in pairs(Config.Jobs) do
        if job.label == arg then return id end
    end
    return nil
end

function WorkPlace(jobId)
    local job = Config.Jobs[jobId]
    if not job then return nil end
    local o = WorkOverrides[jobId] or {}
    local hub = o.hub
    if not hub and job.hub then hub = { x = job.hub.x, y = job.hub.y, z = job.hub.z, h = job.hub.w } end
    local center = o.center
    if not center and job.center then center = { x = job.center.x, y = job.center.y, z = job.center.z } end
    return { hub = hub, center = center or hub }
end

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
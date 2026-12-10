--[[
    선누도 설정 동기화 (각 모드의 fxmanifest 에서 config.lua 다음에 불러와요)
        shared_script '@bnd_dev/cfgsync.lua'

    · 서버: 이 모드의 Config 를 훑어서 고칠 수 있는 값(숫자 · 글자 · 켜기/끄기 · 좌표) 목록을 bnd_dev 에 알려요.
            bnd_dev 에 저장된 바뀐 값을 받아서 Config 에 덮어써요.
    · 게임: 접속하면 바뀐 값을 받아서 Config 에 덮어쓰고, 관리자가 고치면 바로 따라 바꿔요.
    · bnd_dev 가 꺼져 있으면 아무것도 안 해요 (config.lua 값 그대로).
]]
if type(Config) ~= 'table' then return end

local RES = GetCurrentResourceName()
local SERVER = IsDuplicityVersion()
local SECRET = { 'key', 'webhook', 'token', 'password', 'secret' }

local function isSecret(path)
    local p = path:lower()
    for _, w in ipairs(SECRET) do if p:find(w, 1, true) then return true end end
    return false
end

local function split(path)
    local out = {}
    for seg in path:gmatch('[^%.]+') do out[#out + 1] = tonumber(seg) or seg end
    return out
end

-- 값 하나 바꾸기 (좌표는 {x,y,z,w} 로 와요)
local function setPath(path, v)
    local keys = split(path)
    local t = Config
    for i = 1, #keys - 1 do
        t = t[keys[i]]
        if type(t) ~= 'table' then return false end
    end
    local last = keys[#keys]
    local old = t[last]
    local ot = type(old)
    if ot == 'vector3' and type(v) == 'table' then v = vector3(v.x + 0.0, v.y + 0.0, v.z + 0.0)
    elseif ot == 'vector4' and type(v) == 'table' then v = vector4(v.x + 0.0, v.y + 0.0, v.z + 0.0, (v.w or 0) + 0.0)
    elseif ot == 'vector2' and type(v) == 'table' then v = vector2(v.x + 0.0, v.y + 0.0)
    elseif ot == 'number' then v = tonumber(v) if not v then return false end
    elseif ot == 'boolean' then v = v == true or v == 'true'
    elseif ot == 'string' then v = tostring(v)
    elseif old ~= nil then return false end
    t[last] = v
    return true
end

if SERVER then
    -- 고칠 수 있는 값 목록 만들기
    local function enc(v)
        local t = type(v)
        if t == 'vector3' then return { x = v.x, y = v.y, z = v.z }, 'vec3' end
        if t == 'vector4' then return { x = v.x, y = v.y, z = v.z, w = v.w }, 'vec4' end
        if t == 'vector2' then return { x = v.x, y = v.y }, 'vec2' end
        if t == 'number' or t == 'string' or t == 'boolean' then return v, t end
    end
    local function nameOf(tbl)
        if type(tbl) ~= 'table' then return nil end
        return tbl.label or tbl.name or tbl.title or tbl.Name or tbl.Label
    end
    local function flatten()
        local list = {}
        local function walk(t, path, nice, depth)
            if depth > 5 or #list >= 600 then return end
            local keys = {}
            for k in pairs(t) do if type(k) == 'string' or type(k) == 'number' then keys[#keys + 1] = k end end
            table.sort(keys, function(a, b)
                if type(a) == type(b) then return a < b end
                return type(a) == 'number'
            end)
            for _, k in ipairs(keys) do
                local v = t[k]
                if type(k) == 'string' and k:sub(1, 1) == '_' then goto continue end
                local p = path == '' and tostring(k) or (path .. '.' .. tostring(k))
                local label = type(k) == 'number' and (nameOf(v) and (tostring(k) .. ' ' .. tostring(nameOf(v))) or ('#' .. k)) or tostring(k)
                local n = nice == '' and label or (nice .. ' › ' .. label)
                if type(v) == 'table' then
                    walk(v, p, n, depth + 1)
                else
                    local val, kind = enc(v)
                    if kind then list[#list + 1] = { path = p, nice = n, kind = kind, value = val, key = tostring(k), secret = isSecret(p) } end
                end
                ::continue::
            end
        end
        walk(Config, '', '', 1)
        return list
    end

    -- config.lua 의 줄 끝 설명 (-- ...) 을 설정 창에 보여 줘요
    local function comments()
        local src = LoadResourceFile(RES, 'config.lua') or ''
        local out = {}
        for line in src:gmatch('[^\r\n]+') do
            local k, c = line:match('^%s*[%w_%.%[%]\'"]-([%w_]+)%s*=.-%-%-%s*(.-)%s*$')
            if k and c and c ~= '' and not out[k] then out[k] = c end
        end
        return out
    end

    local registered = false
    local function register()
        if GetResourceState('bnd_dev') ~= 'started' then return end
        local ok, overrides = pcall(function()
            return exports.bnd_dev:CfgRegister(RES, flatten(), comments(), GetResourceMetadata(RES, 'description', 0) or '')
        end)
        if ok and type(overrides) == 'table' then
            for path, v in pairs(overrides) do setPath(path, v) end
            registered = true
        end
    end

    CreateThread(function()
        Wait(500)
        local tries = 0
        while not registered and tries < 30 do register() tries = tries + 1 if not registered then Wait(2000) end end
    end)
    AddEventHandler('bnd_cfg:hello', function() register() end)      -- bnd_dev 가 나중에 켜졌을 때
    AddEventHandler('bnd_cfg:set', function(res, path, v) if res == RES then setPath(path, v) end end)
else
    RegisterNetEvent('bnd_cfg:set', function(res, path, v) if res == RES then setPath(path, v) end end)
    RegisterNetEvent('bnd_cfg:all', function(res, all)
        if res ~= RES or type(all) ~= 'table' then return end
        for path, v in pairs(all) do setPath(path, v) end
    end)
    RegisterNetEvent('bnd_cfg:helloC', function() TriggerServerEvent('bnd_cfg:pull', RES) end)
    CreateThread(function()
        Wait(1500)
        TriggerServerEvent('bnd_cfg:pull', RES)
    end)
end

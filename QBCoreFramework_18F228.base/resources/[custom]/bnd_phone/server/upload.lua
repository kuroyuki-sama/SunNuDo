-- ─────────────────────────────────────────────────────────────
-- 선포티파이 음악 올리기 (내 PC 브라우저 → 이 서버)
--   휴대폰 › 선포티파이 › 내 음악 › + › 내 PC 에서 올리기 → 주소 + 6자리 코드
--   PC 브라우저로 주소를 열고 코드 · 곡 이름 · 파일을 고르면, 이 서버 bnd_phone/uploads 에 저장하고
--   그 사람 '내 음악' 에 들어가요. 곡은 https://<서버 주소>/bnd_phone/music/<파일> 로 들려줘요.
--   (FiveM 서버가 주는 https 주소: web_baseUrl. 없으면 Config.Music.Upload.BaseUrl)
--   DB 에는 'up:<파일>' 로 적고, 휴대폰에 줄 때 지금 서버 주소로 바꿔요.
-- ─────────────────────────────────────────────────────────────
local QBCore = exports['qb-core']:GetCoreObject()
local RES = GetCurrentResourceName()
local U = Config.Music.Upload or {}
local DIR = (GetResourcePath(RES) or '.') .. '/uploads/'
local CHUNK = 256 * 1024   -- 한 번에 보내는 크기 (바이트)

local Codes = {}   -- [코드] = { cid, untilAt }
local Jobs = {}    -- [토큰] = { cid, title, size, ext, parts, got, at }

local function maxBytes() return math.floor((tonumber(U.MaxMB) or 15) * 1024 * 1024) end

function UploadBase()
    local b = tostring(U.BaseUrl or '')
    if b == '' then b = GetConvar('web_baseUrl', '') end
    -- FiveM 의 *.users.cfx.re 주소는 2026년에 없어졌어요 ('deprecated-…' 로 나와요) → 못 써요
    if b == '' or b:find('deprecated', 1, true) or b:find('users.cfx.re', 1, true) then return nil end
    if not b:match('^https?://') then b = 'https://' .. b end
    return (b:gsub('/+$', ''))
end

-- 'up:<파일>' → 들을 수 있는 주소 (다른 주소는 그대로)
function UploadUrl(u)
    local name = type(u) == 'string' and u:match('^up:([%w]+%.%w+)$')
    if not name then return u end
    local base = UploadBase()
    return base and (base .. '/' .. RES .. '/music/' .. name) or u
end

local function hex(n)
    local t = {}
    for i = 1, n do t[i] = ('%x'):format(math.random(0, 15)) end
    return table.concat(t)
end

-- base64 → 바이트 (브라우저가 조각을 base64 로 보내요)
local B64 = {}
do
    local a = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
    for i = 1, #a do B64[a:byte(i)] = i - 1 end
end
function UploadB64(s)
    s = tostring(s or ''):gsub('[^%w%+/=]', '')
    local out, n = {}, 0
    for i = 1, #s, 4 do
        local a, b, c, d = B64[s:byte(i)], B64[s:byte(i + 1)], B64[s:byte(i + 2)], B64[s:byte(i + 3)]
        if not a or not b then break end
        local v = (a << 18) | (b << 12) | ((c or 0) << 6) | (d or 0)
        n = n + 1
        if c and d then out[n] = string.char((v >> 16) & 255, (v >> 8) & 255, v & 255)
        elseif c then out[n] = string.char((v >> 16) & 255, (v >> 8) & 255)
        else out[n] = string.char((v >> 16) & 255) end
    end
    return table.concat(out)
end

-- 진짜 음악 파일인지 (앞 몇 바이트)
function UploadKind(data)
    if #data < 16 then return nil end
    if data:sub(1, 3) == 'ID3' then return 'mp3' end
    local b1, b2 = data:byte(1, 2)
    if b1 == 0xFF and (b2 & 0xE0) == 0xE0 then return 'mp3' end
    if data:sub(1, 4) == 'OggS' then return 'ogg' end
    if data:sub(5, 8) == 'ftyp' then return 'm4a' end
    return nil
end

local function countUploads(cid)
    return MySQL.scalar.await("SELECT COUNT(*) FROM bnd_phone_music WHERE citizenid = ? AND url LIKE 'up:%'", { cid }) or 0
end

-- 휴대폰: 올리기 코드 받기
PhoneH['music.uploadCode'] = function(src, P)
    if U.Enabled == false then return { ok = false, error = '음악 올리기가 꺼져 있어요.' } end
    local base = UploadBase()
    if not base then return { ok = false, error = '음악 올리기 서버 주소가 아직 없어요. 관리자가 config.lua 의 Config.Music.Upload.BaseUrl 에 https 주소를 적어야 해요.' } end
    local cid = P.PlayerData.citizenid
    if countUploads(cid) >= (tonumber(U.MaxPerPlayer) or 30) then
        return { ok = false, error = ('올린 곡은 %d개까지예요. 내 음악에서 지우고 다시 올려 주세요.'):format(tonumber(U.MaxPerPlayer) or 30) }
    end
    for c, v in pairs(Codes) do if v.cid == cid or v.untilAt < os.time() then Codes[c] = nil end end
    local code
    repeat code = ('%06d'):format(math.random(0, 999999)) until not Codes[code]
    Codes[code] = { cid = cid, untilAt = os.time() + 60 * (tonumber(U.CodeMinutes) or 10) }
    return { ok = true, url = base .. '/' .. RES .. '/upload', code = code, minutes = tonumber(U.CodeMinutes) or 10, maxMB = tonumber(U.MaxMB) or 15 }
end

-- 지운 곡 파일: 다른 사람이 같은 곡(보내기로 받은 것)을 안 갖고 있으면 파일도 지워요
function UploadForget(url)
    local name = type(url) == 'string' and url:match('^up:([%w]+%.%w+)$')
    if not name then return end
    local left = MySQL.scalar.await('SELECT COUNT(*) FROM bnd_phone_music WHERE url = ?', { url }) or 0
    if left == 0 then pcall(os.remove, DIR .. name) end
end

local PAGE = [[<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>선포티파이 음악 올리기</title>
<style>body{font-family:system-ui,'Malgun Gothic',sans-serif;background:#121214;color:#f2f2f2;display:flex;justify-content:center;padding:40px 16px;margin:0}
.c{width:100%;max-width:420px;background:#1c1c1f;border-radius:18px;padding:26px}h1{font-size:22px;margin:0 0 4px}p{color:#9a9aa0;font-size:14px;line-height:1.5;margin:0 0 18px}
label{display:block;font-size:13px;color:#b9b9c0;margin:14px 0 6px}input{width:100%;box-sizing:border-box;padding:12px;border-radius:10px;border:1px solid #3a3a3e;background:#111;color:#fff;font-size:16px}
#code{letter-spacing:6px;font-size:22px;text-align:center}button{width:100%;margin-top:20px;padding:14px;border:0;border-radius:12px;background:#8e44ff;color:#fff;font-size:16px;font-weight:700;cursor:pointer}
button:disabled{opacity:.5}.bar{height:8px;background:#2a2a2e;border-radius:4px;margin-top:16px;overflow:hidden}.bar i{display:block;height:100%;width:0;background:#8e44ff;transition:width .2s}
#msg{margin-top:12px;font-size:14px;min-height:20px}.ok{color:#30d158}.err{color:#ff453a}</style></head><body><div class="c">
<h1>🎵 선포티파이 음악 올리기</h1><p>휴대폰 › 선포티파이 › 내 음악 › + › <b>내 PC 에서 올리기</b> 에 나온 6자리 코드를 넣어요. 올린 곡은 내 음악에 바로 들어가요.</p>
<label>코드 (6자리)</label><input id="code" maxlength="6" inputmode="numeric" autocomplete="off">
<label>곡 이름</label><input id="title" maxlength="40" placeholder="예) 드라이브 음악">
<label>음악 파일 (mp3 · ogg · m4a, %MAX%MB 까지)</label><input id="file" type="file" accept=".mp3,.ogg,.m4a,audio/*">
<button id="go">올리기</button><div class="bar"><i id="pg"></i></div><div id="msg"></div></div>
<script>
const $=id=>document.getElementById(id),MAX=%MAX%*1024*1024,CH=%CHUNK%;
$('file').onchange=()=>{const f=$('file').files[0];if(f&&!$('title').value)$('title').value=f.name.replace(/\.[^.]+$/,'').slice(0,40);};
const msg=(t,c)=>{$('msg').textContent=t;$('msg').className=c||'';};
async function post(p,b){const r=await fetch(p,{method:'POST',headers:{'Content-Type':'text/plain'},body:b});return r.json();}
function b64(buf){let s='';const a=new Uint8Array(buf);for(let i=0;i<a.length;i+=8192)s+=String.fromCharCode.apply(null,a.subarray(i,i+8192));return btoa(s);}
$('go').onclick=async()=>{const f=$('file').files[0],code=$('code').value.trim(),title=$('title').value.trim();
 if(!/^\d{6}$/.test(code))return msg('코드 6자리를 넣어 주세요.','err');if(!title)return msg('곡 이름을 넣어 주세요.','err');if(!f)return msg('파일을 골라 주세요.','err');
 if(f.size>MAX)return msg('파일이 너무 커요 (%MAX%MB 까지).','err');
 $('go').disabled=true;msg('올리는 중…');
 try{const s=await post('upload/start',JSON.stringify({code,title,size:f.size}));if(!s.ok)throw s.error;
  const n=Math.ceil(f.size/CH);for(let i=0;i<n;i++){const part=await f.slice(i*CH,(i+1)*CH).arrayBuffer();const r=await post('upload/chunk?t='+s.token+'&i='+(i+1),b64(part));if(!r.ok)throw r.error;$('pg').style.width=((i+1)/n*100)+'%';}
  const d=await post('upload/finish?t='+s.token,'');if(!d.ok)throw d.error;msg('✓ 올렸어요! 휴대폰 내 음악을 확인하세요. (코드가 살아 있는 동안 더 올릴 수 있어요)','ok');$('file').value='';$('title').value='';}
 catch(e){msg(typeof e==='string'?e:'올리지 못했어요. 다시 해 주세요.','err');}
 $('go').disabled=false;};
</script></body></html>]]

local TYPES = { mp3 = 'audio/mpeg', ogg = 'audio/ogg', m4a = 'audio/mp4' }

local function reply(res, t)
    res.writeHead(200, { ['Content-Type'] = 'application/json; charset=utf-8' })
    res.send(json.encode(t))
end

local function readBody(req, cb)
    if req.setDataHandler then req.setDataHandler(function(body) cb(body or '') end) else cb('') end
end

local function cleanJobs()
    for t, j in pairs(Jobs) do if os.time() - j.at > 600 then Jobs[t] = nil end end
end

local function onlineByCid(cid)
    for src, P in pairs(QBCore.Functions.GetQBPlayers()) do
        if P.PlayerData.citizenid == cid then return src end
    end
end

-- 곡 파일 들려주기 (탐색할 수 있게 Range 도 받아요)
local function serveMusic(req, res, name)
    local ext = name:match('^[%w]+%.(%w+)$')
    if not ext or not TYPES[ext] then res.writeHead(404) return res.send('') end
    local f = io.open(DIR .. name, 'rb')
    if not f then res.writeHead(404) return res.send('') end
    local total = f:seek('end')
    local h = req.headers or {}
    local range = h.Range or h.range
    local a, b = 0, total - 1
    local status = 200
    if type(range) == 'string' then
        local s, e = range:match('bytes=(%d*)%-(%d*)')
        if s and s ~= '' then a = tonumber(s) end
        if e and e ~= '' then b = math.min(tonumber(e), total - 1) end
        if s == '' and e ~= '' then a = math.max(0, total - tonumber(e)) b = total - 1 end
        status = 206
    end
    if a > b or a >= total then f:close() res.writeHead(416, { ['Content-Range'] = 'bytes */' .. total }) return res.send('') end
    f:seek('set', a)
    local data = f:read(b - a + 1) or ''
    f:close()
    local headers = { ['Content-Type'] = TYPES[ext], ['Accept-Ranges'] = 'bytes', ['Content-Length'] = tostring(#data), ['Cache-Control'] = 'public, max-age=86400', ['Access-Control-Allow-Origin'] = '*' }
    if status == 206 then headers['Content-Range'] = ('bytes %d-%d/%d'):format(a, a + #data - 1, total) end
    res.writeHead(status, headers)
    res.send(data)
end

SetHttpHandler(function(req, res)
    local path = (req.path or '/'):gsub('%?.*$', '')
    local q = {}
    for k, v in (req.path or ''):gmatch('[%?&]([%w_]+)=([^&]*)') do q[k] = v end

    local name = path:match('^/music/([%w]+%.%w+)$')
    if name and req.method == 'GET' then return serveMusic(req, res, name) end

    if path == '/upload' and req.method == 'GET' then
        res.writeHead(200, { ['Content-Type'] = 'text/html; charset=utf-8' })
        return res.send((PAGE:gsub('%%MAX%%', tostring(tonumber(U.MaxMB) or 15)):gsub('%%CHUNK%%', tostring(CHUNK))))
    end
    if req.method ~= 'POST' or U.Enabled == false then res.writeHead(404) return res.send('') end

    if path == '/upload/start' then
        return readBody(req, function(body)
            local ok, d = pcall(json.decode, body)
            if not ok or type(d) ~= 'table' then return reply(res, { ok = false, error = '잘못된 요청이에요.' }) end
            local c = Codes[tostring(d.code or '')]
            if not c or c.untilAt < os.time() then return reply(res, { ok = false, error = '코드가 틀렸거나 시간이 지났어요. 휴대폰에서 새 코드를 받아 주세요.' }) end
            local title = (tostring(d.title or ''):gsub('[%c<>]', ''):gsub('^%s+', ''):gsub('%s+$', ''))
            local tl = utf8.len(title)
            if not tl or tl == 0 then return reply(res, { ok = false, error = '곡 이름을 넣어 주세요.' }) end
            if tl > 40 then title = title:sub(1, utf8.offset(title, 41) - 1) end
            local size = math.floor(tonumber(d.size) or 0)
            if size < 1024 or size > maxBytes() then return reply(res, { ok = false, error = ('파일은 %dMB 까지예요.'):format(tonumber(U.MaxMB) or 15) }) end
            if countUploads(c.cid) >= (tonumber(U.MaxPerPlayer) or 30) then return reply(res, { ok = false, error = '올릴 수 있는 곡 수를 다 썼어요.' }) end
            cleanJobs()
            for t, j in pairs(Jobs) do if j.cid == c.cid then Jobs[t] = nil end end   -- 한 사람 한 번에 하나
            local token = hex(24)
            Jobs[token] = { cid = c.cid, title = title, size = size, parts = {}, got = 0, at = os.time() }
            reply(res, { ok = true, token = token })
        end)
    end

    local job = Jobs[q.t or '']
    if path == '/upload/chunk' then
        return readBody(req, function(body)
            local i = math.floor(tonumber(q.i) or 0)
            if not job or i < 1 or i > math.ceil(job.size / CHUNK) then return reply(res, { ok = false, error = '올리기가 끊겼어요. 다시 해 주세요.' }) end
            local bytes = UploadB64(body)
            if job.parts[i] then job.got = job.got - #job.parts[i] end
            job.parts[i] = bytes
            job.got = job.got + #bytes
            job.at = os.time()
            if job.got > job.size then Jobs[q.t] = nil return reply(res, { ok = false, error = '파일 크기가 맞지 않아요.' }) end
            reply(res, { ok = true })
        end)
    end

    if path == '/upload/finish' then
        return readBody(req, function()
            if not job then return reply(res, { ok = false, error = '올리기가 끊겼어요. 다시 해 주세요.' }) end
            Jobs[q.t] = nil
            local data = table.concat(job.parts)
            if #data ~= job.size then return reply(res, { ok = false, error = '파일이 다 오지 않았어요. 다시 해 주세요.' }) end
            local kind = UploadKind(data)
            if not kind then return reply(res, { ok = false, error = 'mp3 · ogg · m4a 음악 파일만 올릴 수 있어요.' }) end
            local name = hex(16) .. '.' .. kind
            local f = io.open(DIR .. name, 'wb')
            if not f then return reply(res, { ok = false, error = '서버에 저장하지 못했어요. (bnd_phone/uploads 폴더 확인)' }) end
            f:write(data)
            f:close()
            MySQL.insert.await('INSERT INTO bnd_phone_music (citizenid, title, url, created) VALUES (?, ?, ?, ?)', { job.cid, job.title, 'up:' .. name, os.time() })
            local src = onlineByCid(job.cid)
            if src then TriggerClientEvent('bnd_phone:client:push', src, 'musicUploaded', { title = job.title }) end
            print(('^2[bnd_phone] 음악 올림: %s · %s (%.1fMB)^7'):format(job.cid, job.title, #data / 1048576))
            reply(res, { ok = true })
        end)
    end

    res.writeHead(404)
    res.send('')
end)

-- 관리자: 지운 캐릭터가 올린 곡 정리 (자동으로는 아무것도 안 지워요)
QBCore.Commands.Add('musicclean', '지운 캐릭터가 올린 선포티파이 곡 지우기 (관리자)', {}, false, function(src)
    local rows = MySQL.query.await([[SELECT m.id, m.url FROM bnd_phone_music m LEFT JOIN players p ON p.citizenid = m.citizenid
        WHERE m.url LIKE 'up:%' AND p.citizenid IS NULL]]) or {}
    for _, r in ipairs(rows) do
        MySQL.update.await('DELETE FROM bnd_phone_music WHERE id = ?', { r.id })
        UploadForget(r.url)
    end
    TriggerClientEvent('QBCore:Notify', src, ('지운 캐릭터 곡 %d개를 정리했어요.'):format(#rows), 'success')
end, 'admin')

CreateThread(function()
    Wait(2000)
    local base = UploadBase()
    print(base and ('^2[bnd_phone] 음악 올리기 주소: %s/%s/upload^7'):format(base, RES)
        or '^3[bnd_phone] 음악 올리기: 쓸 수 있는 https 서버 주소가 없어요 (FiveM users.cfx.re 주소는 없어졌어요). config.lua 의 Config.Music.Upload.BaseUrl 에 https 주소를 적어 주세요^7')
end)

-- 선포티파이 음악 올리기 (bnd_phone/server/upload.lua). [custom] 에서 lua5.4 ../../../tests/music_upload_test.lua
dofile('bnd_phone/config.lua')
local ROOT = os.getenv('UPRES') or '/tmp/upres'
local handler, rows, sent, cmds = nil, {}, {}, {}
PhoneH = {}
local P = { PlayerData = { citizenid = 'C1', source = 1 } }
local QB = { Functions = { GetQBPlayers = function() return { [1] = P } end }, Commands = { Add = function(n, _, _, _, f) cmds[n] = f end } }
exports = setmetatable({}, { __index = function() return { GetCoreObject = function() return QB end } end })
function GetCurrentResourceName() return 'bnd_phone' end
function GetResourcePath() return ROOT end
function GetConvar(k, d) if k == 'web_baseUrl' then return 'test.server.example.com' end return d end
function SetHttpHandler(f) handler = f end
THREADS = {} function CreateThread(f) THREADS[#THREADS + 1] = f end
NET = {} function RegisterNetEvent(n, f) NET[n] = f end function AddEventHandler() end function Wait() end
function TriggerClientEvent(n, s, k, d) sent[#sent + 1] = { n = n, s = s, k = k, d = d } end
MySQL = { scalar = { await = function(q, a) if q:find('COUNT') then local n = 0 for _, r in ipairs(rows) do if (a[1] == r.citizenid and r.url:sub(1, 3) == 'up:') or a[1] == r.url then n = n + 1 end end return n end end },
  insert = { await = function(_, a) rows[#rows + 1] = { citizenid = a[1], title = a[2], url = a[3] } return #rows end },
  query = { await = function() return {} end }, update = { await = function() end } }
-- 아주 작은 json (테스트용)
json = { encode = function(t) local p = {} for k, v in pairs(t) do p[#p + 1] = ('"%s":%s'):format(k, type(v) == 'string' and ('"' .. v .. '"') or tostring(v)) end return '{' .. table.concat(p, ',') .. '}' end,
  decode = function(s) local t = {} for k, v in s:gmatch('"(%w+)":"?([^",}]*)"?') do if v == "true" then v = true elseif v == "false" then v = false end t[k] = tonumber(v) or v end return t end }
dofile('bnd_phone/server/upload.lua')
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function call(method, path, body, headers)
  local out = {}
  handler({ method = method, path = path, headers = headers or {}, setDataHandler = function(cb) cb(body or '') end },
    { writeHead = function(st, h) out.status = st out.h = h end, send = function(b) out.body = b end })
  local t = THREADS THREADS = {} for _, f in ipairs(t) do f() end
  return out
end
-- base64 (lua 쪽 확인용 인코더)
local A = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local function enc(s) return ((s:gsub('.', function(x) local r, b = '', x:byte() for i = 8, 1, -1 do r = r .. (b % 2 ^ i - b % 2 ^ (i - 1) > 0 and '1' or '0') end return r end) .. '0000'):gsub('%d%d%d?%d?%d?%d?', function(x)
  if #x < 6 then return '' end local c = 0 for i = 1, 6 do c = c + (x:sub(i, i) == '1' and 2 ^ (6 - i) or 0) end return A:sub(c + 1, c + 1) end) .. ({ '', '==', '=' })[#s % 3 + 1]) end
for _, s in ipairs({ 'a', 'ab', 'abc', 'abcd', '\0\255\1binary' }) do check(UploadB64(enc(s)) == s, 'base64 ' .. #s) end
check(UploadKind('ID3' .. ('x'):rep(20)) == 'mp3' and UploadKind('OggS' .. ('x'):rep(20)) == 'ogg' and UploadKind('<html>' .. ('x'):rep(20)) == nil, '파일 종류')
local r = PhoneH['music.uploadCode'](1, P)
check(r.ok and #r.code == 6 and r.url:find('/bnd_phone/upload') and r.path == '/bnd_phone/upload', '코드 받기')
check(call('GET', '/upload').body:find('선포티파이'), '올리기 페이지')
local s = json.decode(call('POST', '/upload/start', ('{"code":"000000","title":"t","size":%d}'):format(5000)).body)
check(s.ok == false, '틀린 코드 거절')
local data = 'ID3' .. string.rep('\1\2\3\0\255', 100000)   -- 약 500KB → 조각 2개
local st = json.decode(call('POST', '/upload/start', ('{"code":"%s","title":"드라이브","size":%d}'):format(r.code, #data)).body)
check(st.ok == true and st.token, '시작')
local CH = 256 * 1024
for i = 1, math.ceil(#data / CH) do
  local c = json.decode(call('POST', ('/upload/chunk?t=%s&i=%d'):format(st.token, i), enc(data:sub((i - 1) * CH + 1, i * CH))).body)
  check(c.ok == true, '조각 ' .. i)
end
local fin = json.decode(call('POST', '/upload/finish?t=' .. st.token, '{}').body)
check(fin.ok == true and #rows == 1 and rows[1].title == '드라이브' and rows[1].url:match('^up:%x+%.mp3$'), '저장 + DB')
check(sent[1] and sent[1].k == 'musicUploaded', '휴대폰에 알림')
local name = rows[1].url:sub(4)
do   -- 서버 안에서 에러가 나도 페이지에 답이 가요 (멈춤 방지)
  local st2 = json.decode(call('POST', '/upload/start', ('{"code":"%s","title":"x","size":%d}'):format(r.code, #data)).body)
  for i = 1, 2 do call('POST', ('/upload/chunk?t=%s&i=%d'):format(st2.token, i), enc(data:sub((i - 1) * CH + 1, i * CH))) end
  local old = MySQL.insert.await MySQL.insert.await = function() error('db down') end
  local e = call('POST', '/upload/finish?t=' .. st2.token, '{}')
  MySQL.insert.await = old
  check(e.body and json.decode(e.body).ok == false, '에러가 나도 답함')
end
-- 듣기: 게임 연결로 조각 보내기
check(UploadName('up:' .. name) == name and UploadName('up:nope.mp3') == nil and UploadName('https://x/y.mp3') == nil, '올린 곡 이름 확인')
local got, n = {}, 0
TriggerLatentClientEvent = function(ev, s, bps, nm, i, total, piece) if ev == 'bnd_phone:client:upPart' then got[i] = piece n = total end end
GetPlayerName = function() return 'p' end
_G.source = 1; NET['bnd_phone:server:upGet'](name)
do local t = THREADS THREADS = {} for _, f in ipairs(t) do f() end end
check(n == math.ceil(#data / (256 * 1024)) and table.concat(got) == data, '게임 연결로 곡 보내기 (조각 합치면 같은 파일)')
sent = {}; NET['bnd_phone:server:upGet']('../../server.cfg')
check(sent[1] and sent[1].n == 'bnd_phone:client:upFail', '이상한 이름은 거절')
local bad = json.decode(call('POST', '/upload/start', ('{"code":"%s","title":"x","size":2000}'):format(r.code)).body)
call('POST', ('/upload/chunk?t=%s&i=1'):format(bad.token), enc('<html>' .. ('x'):rep(1994)))
check(json.decode(call('POST', '/upload/finish?t=' .. bad.token, '{}').body).ok == false, '음악 파일 아니면 거절')
rows[1].citizenid = 'OTHER'; UploadForget(rows[1].url)   -- 아직 DB 에 있으면 안 지워요
check(io.open(ROOT .. '/uploads/' .. name, 'rb') ~= nil, '누가 갖고 있으면 파일 남김')
table.remove(rows, 1); UploadForget('up:' .. name)
check(io.open(ROOT .. '/uploads/' .. name, 'rb') == nil, '아무도 안 가지면 파일 지움')
GetConvar = function(k, d) if k == 'web_baseUrl' then return 'deprecated-bd94qyl.users.cfx.re' end return d end
do local c = PhoneH['music.uploadCode'](1, P) check(UploadBase() == nil and c.ok and c.url == nil and c.path == '/bnd_phone/upload', '없어진 users.cfx.re 주소는 안 쓰고 휴대폰이 IP:포트로') end
print(('music_upload_test: %d pass, %d fail'):format(pass, fail))
os.exit(fail == 0 and 0 or 1)

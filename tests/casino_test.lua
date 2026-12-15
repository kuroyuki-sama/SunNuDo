-- lua5.4 tests/casino_test.lua   (저장소 맨 위 폴더에서)
package.path = './QBCoreFramework_18F228.base/resources/[custom]/bnd_casino/server/?.lua;' .. package.path
local G = dofile('QBCoreFramework_18F228.base/resources/[custom]/bnd_casino/server/games.lua')

local pass, fail = 0, 0
local function ok(cond, name)
    if cond then pass = pass + 1 else fail = fail + 1 print('FAIL: ' .. name) end
end

local S = { s = 1, h = 2, d = 3, c = 4 }
local R = { T = 10, J = 11, Q = 12, K = 13, A = 14 }
local function C(str) -- "As Kd 7h"
    local out = {}
    for tok in str:gmatch('%S+') do
        local r, s = tok:sub(1, -2), tok:sub(-1)
        out[#out + 1] = { r = R[r] or tonumber(r), s = S[s] }
    end
    return out
end
local function score(str) return G.best(C(str)) end

-- 족보
ok(G.handName(score('As Ks Qs Js Ts 2d 3c')) == '로열 플러시', 'royal flush')
ok(score('As 2s 3s 4s 5s Kd Kc')[1] == 8 and score('As 2s 3s 4s 5s Kd Kc')[2] == 5, 'wheel straight flush')
ok(G.cmp(score('9h 9d 9s 9c 2d 3c 4h'), score('Ah Ad As Kc Kd 2c 3h')) > 0, 'quads > full house')
ok(G.cmp(score('2h 7h 9h Jh Kh 3c 4d'), score('9c Td Jh Qs Kd 2c 3h')) > 0, 'flush > straight')
ok(G.cmp(score('As 2d 3c 4h 5s 9d Jc'), score('6s 2d 3c 4h 5s 9d Jc')) < 0, 'wheel < 6-high straight')
ok(G.cmp(score('Kh Kd 8s 8c Ad 2c 3h'), score('Kh Kd 8s 8c Qd 2c 3h')) > 0, 'two pair kicker')
ok(G.cmp(score('Ah Kd 8s 8c 5d 2c 3h'), score('As Kc 8h 8d 5c 2s 3d')) == 0, 'exact tie')
ok(score('2h 2d 2s 3c 3d 3h 9c')[1] == 6 and score('2h 2d 2s 3c 3d 3h 9c')[2] == 3, 'two trips -> full house 3s full')

-- 블랙잭 점수
ok(G.bjValue(C('Ah Kd')) == 21, 'bj 21')
local v, soft = G.bjValue(C('Ah 6d'))
ok(v == 17 and soft, 'soft 17')
ok(G.bjValue(C('Ah Ad 9c')) == 21, 'A A 9 = 21')
ok(G.bjValue(C('Kh Qd 5c')) == 25, 'bust 25')

-- 블랙잭 한 판
local bjcfg = { Seats = 3, MinBet = 10, MaxBet = 1000, BetSeconds = 10, ActSeconds = 20, ShowSeconds = 5, Decks = 1 }
local t = G.new('blackjack', bjcfg)
G.sit(t, 1, { src = 1, cid = 'A', name = 'A' })
ok(G.bjBet(t, 1, 100, 0), 'bj bet ok')
ok(not G.bjBet(t, 1, 5000, 0), 'bj max bet')
-- 정해진 카드: 뽑기는 table.remove (맨 뒤부터). P1 10,7 / 딜러 9, 6 → 딜러 15 → 10 → 25 버스트
t.shoe = C('2c 2c 2c 2c 2c 2c 2c 2c 2c 2c 2c 2c 2c 2c 2c 2c Th 7d 6s 7c 9d Kc')
t.cutAt = 0
G.tick(t, 11)
ok(t.phase == 'play' and G.bjValue(t.seats[1].hand) == 17, 'bj dealt 17 ' .. tostring(G.bjValue(t.seats[1].hand)))
local view = G.view(t, 1, 11)
ok(view.dealer[2].r == 0, 'dealer hole hidden')
ok(G.bjAct(t, 1, 'stand', 12), 'stand')
ok(t.phase == 'done' and #t.out == 1 and t.out[1].amount == 200, 'bj dealer bust pays 2x')
G.tick(t, 30)
ok(t.phase == 'idle' and t.seats[1].bet == 0, 'bj reset')

-- 블랙잭: 베팅 시간에 일어나면 돌려줘요
t = G.new('blackjack', bjcfg) t.out = {}
G.sit(t, 2, { src = 2, cid = 'B', name = 'B' })
G.bjBet(t, 2, 50, 0)
G.leave(t, 2, 1)
ok(#t.out == 1 and t.out[1].amount == 50 and t.phase == 'idle' and not t.seats[2], 'bj refund on leave during bet')

-- 슬롯머신
-- 진짜 config 의 슬롯 값으로 시험해요
function vector3(x, y, z) return { x = x, y = y, z = z } end
function vector4(x, y, z, w) return { x = x, y = y, z = z, w = w } end
Config = {} dofile('QBCoreFramework_18F228.base/resources/[custom]/bnd_casino/config.lua')
local scfg = Config.Games.slots
t = G.new('slots', scfg)
ok(not G.slotSpin(t, 1, 100, 0), 'slot needs seat')
G.sit(t, nil, { src = 9, cid = 'S', name = 'S' })
ok(not G.slotSpin(t, 1, 50, 0), 'slot min bet')
ok(G.slotSpin(t, 1, 100, 0, { 'seven', 'seven', 'seven' }) and t.out[1].amount == 777700, '777 jackpot 7777x')
t.out = {} t.nextSpin = 0
ok(G.slotSpin(t, 1, 100, 0, { 'diamond', 'diamond', 'diamond' }) and t.out[1].amount == 7000, 'three diamonds 70x')
ok(not G.slotSpin(t, 1, 100, 1), 'slot spin cooldown')
t.out = {}
ok(G.slotSpin(t, 1, 100, 3, { 'cherry', 'bar', 'cherry' }) and t.out[1].amount == 200, 'two cherries 2x')
t.out = {}
ok(G.slotSpin(t, 1, 100, 6, { 'cherry', 'cherry', 'cherry' }) and t.out[1].amount == 600, 'three cherries 6x (not 2x)')
t.out = {}
ok(G.slotSpin(t, 1, 100, 9, { 'bar', 'bell', 'lemon' }) and #t.out == 0 and t.seats[1].result == '-100', 'lose')
-- 돌려주는 비율 (정확히 계산): 약 95.6% · 잭팟이 아주 드물어서 돌려 보는 평균은 흔들려요
local T, rtp = 0, 0
for _, s in ipairs(scfg.Symbols) do T = T + s.weight end
for _, s in ipairs(scfg.Symbols) do rtp = rtp + (s.weight / T) ^ 3 * s.pay end
for _, s in ipairs(scfg.Symbols) do if s.id == scfg.CherryId then local q = s.weight / T rtp = rtp + 3 * q * q * (1 - q) * scfg.TwoCherry end end
ok(rtp > 0.93 and rtp < 0.97, ('slot RTP %.4f (exact)'):format(rtp))
print(('  slot RTP %.4f (exact)'):format(rtp))
-- 지는 판이 G.slotMultiplier 와 같은지 (돌려 보는 것도 그대로 확인)
math.randomseed(11)
local spent, back = 0, 0
local tt = G.new('slots', scfg) G.sit(tt, nil, { src = 1, cid = 'X', name = 'X' })
for k = 1, 300000 do G.slotSpin(tt, 1, 100, k * 10) spent = spent + 100 end
for _, o in ipairs(tt.out) do back = back + o.amount end
print(('  slot simulated %.4f (300,000 spins, jackpot makes this noisy)'):format(back / spent))

-- 홀덤 사이드팟: A 100 올인, B 300 올인, C 500
local hcfg = { Seats = 6, MinBuy = 50, MaxBuy = 10000, SmallBlind = 5, BigBlind = 10, ActSeconds = 25, ShowSeconds = 6,
               NextHandSeconds = 4, StartDelay = 3, RakePercent = 0, KickAfterTimeouts = 2 }
t = G.new('holdem', hcfg)
G.heSit(t, 1, { src = 1, cid = 'A', name = 'A' }, 100, 0)
G.heSit(t, 2, { src = 2, cid = 'B', name = 'B' }, 300, 0)
G.heSit(t, 3, { src = 3, cid = 'C', name = 'C' }, 500, 0)
-- 덱 고정: 뒤에서부터 뽑아요. 홀 카드 SB(2)부터 두 바퀴: B, C, A, B, C, A → 보드 5장
t.button = 0
local deck = C('2c 3d 4h 9s Jd  Ah 2d 3h  Ad 7c 8s')
-- 뽑는 순서 (뒤부터): 8s(B) 7c(C) Ad(A) 3h(B) 2d(C) Ah(A) Jd 9s 4h 3d 2c
local orig = G.newShoe
G.newShoe = function() local d = {} for k, c in ipairs(deck) do d[k] = c end return d end
ok(G.heStart(t, 10), 'holdem start')
G.newShoe = orig
ok(t.button == 1 and t.sb == 2 and t.bb == 3 and t.toAct == 1, 'blinds/button order 3-handed')
ok(G.heAct(t, 1, 'allin', 0, 10), 'A allin')
ok(G.heAct(t, 2, 'allin', 0, 10), 'B allin')
ok(G.heAct(t, 3, 'call', 0, 10), 'C call')
ok(t.phase == 'done', 'ran out to showdown')
-- A: AA (보드 2c 3d 4h 9s Jd → A 원페어) ; B: 8 3 → 3 페어 ; C: 7 2 → 2 페어  → A 가 메인팟 300, B 가 사이드 400, C 는 200 돌려받음
ok(t.seats[1].stack == 300, 'A wins main 300 got ' .. t.seats[1].stack)
ok(t.seats[2].stack == 400, 'B wins side 400 got ' .. t.seats[2].stack)
ok(t.seats[3].stack == 200, 'C keeps uncalled 200 got ' .. t.seats[3].stack)

-- 홀덤 헤즈업: 버튼이 스몰 블라인드, 프리플랍 먼저
t = G.new('holdem', hcfg)
G.heSit(t, 2, { src = 2, cid = 'B', name = 'B' }, 500, 0)
G.heSit(t, 5, { src = 5, cid = 'E', name = 'E' }, 500, 0)
G.heTick(t, 5)
ok(t.phase == 'hand' and t.button == 2 and t.sb == 2 and t.bb == 5 and t.toAct == 2, 'heads-up order')
ok(not G.heAct(t, 2, 'check', 0, 5), 'sb cannot check preflop')
ok(not G.heAct(t, 2, 'raise', 15, 5), 'min raise enforced')
ok(G.heAct(t, 2, 'call', 0, 5), 'sb call')
ok(t.toAct == 5 and G.heAct(t, 5, 'check', 0, 5), 'bb option check')
ok(#t.board == 3 and t.toAct == 5, 'flop, bb first postflop')
-- 시간 초과 → 체크, 두 번 → kick
G.heTick(t, 100)
ok(t.toAct == 2 and t.seats[5].timeouts == 1, 'timeout check')
-- 일어나기 (차례 아닌데) → 접고 남은 칩 지급
t.out = {}
G.heLeave(t, 5, 101)
ok(t.phase == 'done' and t.out[1].amount == 490 and t.seats[2].stack == 510, 'leave folds and cashes out')

-- 무작위 대량 시험: 칩이 생기거나 사라지지 않아요
math.randomseed(7)
local bad = 0
for round = 1, 300 do
    local cfg = {}
    for k, v2 in pairs(hcfg) do cfg[k] = v2 end
    cfg.RakePercent = (round % 3 == 0) and 5 or 0
    cfg.RakeCap = 30
    t = G.new('holdem', cfg)
    local total = 0
    local n = math.random(2, 6)
    for i = 1, n do local b = math.random(50, 2000) total = total + b G.heSit(t, i, { src = i, cid = 'c' .. i, name = 'p' .. i }, b, 0) end
    local now, paidOut, raked, counted = 10, 0, 0, -1
    for _ = 1, 30 do
        local guard = 0
        G.heTick(t, now)
        while t.phase == 'hand' and guard < 200 do
            guard = guard + 1
            local i = t.toAct
            local p = t.seats[i]
            local roll = math.random()
            if roll < 0.03 then G.heLeave(t, i, now)
            elseif roll < 0.15 then G.heAct(t, i, 'fold', 0, now)
            elseif roll < 0.6 then if not G.heAct(t, i, 'check', 0, now) then G.heAct(t, i, 'call', 0, now) end
            elseif roll < 0.85 then
                local v3 = G.view(t, p.src, now)
                G.heAct(t, i, 'raise', math.random(v3.minTo or 0, v3.maxTo or 0), now)
            elseif roll < 0.9 then G.heTick(t, now + 1000)
            else G.heAct(t, i, 'allin', 0, now) end
        end
        if t.phase == 'done' and counted ~= t.hands then counted = t.hands raked = raked + (t.rake or 0) end
        now = now + 100
        G.heTick(t, now)
        now = now + 100
    end
    for _, o in ipairs(t.out) do paidOut = paidOut + o.amount end
    local onTable = 0
    for i = 1, 6 do local p = t.seats[i] if p then onTable = onTable + p.stack + (p.contrib or 0) end end
    if t.phase ~= 'idle' and t.phase ~= 'done' then
        -- 판 중이면 contrib 가 아직 팟에 있어요
    else
        onTable = 0
        for i = 1, 6 do local p = t.seats[i] if p then onTable = onTable + p.stack end end
    end
    if onTable + paidOut + raked ~= total then bad = bad + 1 if bad < 4 then print('chip mismatch', round, total, onTable, paidOut, raked, t.phase) end end
end
ok(bad == 0, 'chip conservation x300 tables (' .. bad .. ' bad)')

print(('%d passed, %d failed'):format(pass, fail))
os.exit(fail == 0 and 0 or 1)

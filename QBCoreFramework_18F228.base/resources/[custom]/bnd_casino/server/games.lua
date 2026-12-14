--------------------------------------------------------------------------------
-- 선누도 카지노 게임 규칙 (블랙잭 · 바카라 · 텍사스 홀덤)
--   FiveM 함수를 쓰지 않아요 (tests/casino_test.lua 로 lua5.4 에서 시험해요).
--   돈 이동은 하지 않고 t.out 에 "누구에게 칩 몇 개" 만 쌓아요 → server/main.lua 가 지급해요.
--   now 는 초 단위 시각이에요.
--------------------------------------------------------------------------------
Games = {}
local G = Games

local SUITS = { '♠', '♥', '♦', '♣' }
local RANKS = { [11] = 'J', [12] = 'Q', [13] = 'K', [14] = 'A' }
function G.cardText(c) return (RANKS[c.r] or tostring(c.r)) .. SUITS[c.s] end

function G.newShoe(decks)
    local d = {}
    for _ = 1, decks or 1 do
        for s = 1, 4 do for r = 2, 14 do d[#d + 1] = { r = r, s = s } end end
    end
    for i = #d, 2, -1 do local j = math.random(i) d[i], d[j] = d[j], d[i] end
    return d
end

local function draw(t)
    if #t.shoe < (t.cutAt or 15) then t.shoe = G.newShoe(t.decks) end
    return table.remove(t.shoe)
end

local function pay(t, p, amount, why)
    amount = math.floor(amount or 0)
    if amount > 0 then t.out[#t.out + 1] = { src = p.src, cid = p.cid, amount = amount, why = why } end
end

local function fmt(n)
    local s = tostring(math.floor(n or 0)) local r
    repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0
    return s
end
G.fmt = fmt

-- 자리 찾기: 이 사람이 앉은 자리 번호
function G.seatOf(t, src)
    for i = 1, t.cfg.Seats do local p = t.seats[i] if p and p.src == src and not p.gone then return i end end
end

local function freeSeat(t)
    for i = 1, t.cfg.Seats do if not t.seats[i] then return i end end
end

--------------------------------------------------------------------------------
-- 블랙잭 (딜러는 소프트 17 에서 멈춰요 · 블랙잭 3:2 · 더블다운 · 스플릿 없음)
--------------------------------------------------------------------------------
function G.bjValue(cards)
    local total, aces = 0, 0
    for _, c in ipairs(cards) do
        local v = c.r
        if v == 14 then v = 11 aces = aces + 1 elseif v > 10 then v = 10 end
        total = total + v
    end
    while total > 21 and aces > 0 do total = total - 10 aces = aces - 1 end
    return total, aces > 0
end
local function isBJ(cards) return #cards == 2 and G.bjValue(cards) == 21 end

local function newTable(game, cfg)
    return { game = game, cfg = cfg, phase = 'idle', timer = 0, seats = {}, out = {}, decks = cfg.Decks or 1, cutAt = cfg.CutAt or 15 }
end

function G.newBlackjack(cfg)
    local t = newTable('blackjack', cfg)
    t.shoe = G.newShoe(t.decks)
    t.dealer = {}
    return t
end

function G.bjBet(t, i, amount, now)
    local p = t.seats[i]
    if not p or p.gone then return false, '자리에 먼저 앉아 주세요.' end
    if t.phase ~= 'idle' and t.phase ~= 'bet' then return false, '이번 판이 끝나면 걸 수 있어요.' end
    amount = math.floor(tonumber(amount) or 0)
    if amount < 1 then return false, '걸 칩을 정해 주세요.' end
    if p.bet + amount < t.cfg.MinBet then return false, ('최소 %s칩부터 걸 수 있어요.'):format(fmt(t.cfg.MinBet)) end
    if p.bet + amount > t.cfg.MaxBet then return false, ('최대 %s칩까지 걸 수 있어요.'):format(fmt(t.cfg.MaxBet)) end
    if t.phase == 'idle' then t.phase = 'bet' t.timer = now + t.cfg.BetSeconds end
    p.bet = p.bet + amount
    return true
end

local function bjSettle(t, now)
    local dv = G.bjValue(t.dealer)
    local dBJ = isBJ(t.dealer)
    for i = 1, t.cfg.Seats do
        local p = t.seats[i]
        if p and p.inRound then
            local pv = G.bjValue(p.hand)
            local pBJ = isBJ(p.hand) and not p.doubled
            local back, txt = 0, nil
            if pv > 21 then txt = '버스트'
            elseif pBJ and dBJ then back, txt = p.bet, '무승부 (둘 다 블랙잭)'
            elseif pBJ then back, txt = math.floor(p.bet * 2.5), '블랙잭!'
            elseif dBJ then txt = '딜러 블랙잭'
            elseif dv > 21 or pv > dv then back, txt = p.bet * 2, '승리'
            elseif pv == dv then back, txt = p.bet, '무승부'
            else txt = '패배' end
            pay(t, p, back, 'blackjack')
            p.result = back > p.bet and ('%s +%s'):format(txt, fmt(back - p.bet)) or (back == p.bet and txt or ('%s -%s'):format(txt, fmt(p.bet)))
            p.won = back - p.bet
        end
    end
    t.phase = 'done'
    t.timer = now + t.cfg.ShowSeconds
end

local function bjFinish(t, now)
    -- 살아 있는 손이 하나라도 있으면 딜러가 마저 뽑아요
    local anyLive = false
    for i = 1, t.cfg.Seats do
        local p = t.seats[i]
        if p and p.inRound and G.bjValue(p.hand) <= 21 and not isBJ(p.hand) then anyLive = true end
    end
    if anyLive then
        while G.bjValue(t.dealer) < 17 do t.dealer[#t.dealer + 1] = draw(t) end
    end
    bjSettle(t, now)
end

local function bjAllDone(t)
    for i = 1, t.cfg.Seats do local p = t.seats[i] if p and p.inRound and not p.done then return false end end
    return true
end

local function bjDeal(t, now)
    local any = false
    for i = 1, t.cfg.Seats do
        local p = t.seats[i]
        if p and p.bet > 0 then p.inRound = true p.done = false p.doubled = false p.hand = {} any = true end
    end
    if not any then t.phase = 'idle' return end
    t.dealer = {}
    for _ = 1, 2 do
        for i = 1, t.cfg.Seats do local p = t.seats[i] if p and p.inRound then p.hand[#p.hand + 1] = draw(t) end end
        t.dealer[#t.dealer + 1] = draw(t)
    end
    if isBJ(t.dealer) then return bjSettle(t, now) end
    for i = 1, t.cfg.Seats do
        local p = t.seats[i]
        if p and p.inRound and (isBJ(p.hand) or p.gone) then p.done = true end
    end
    t.phase = 'play'
    t.timer = now + t.cfg.ActSeconds
    if bjAllDone(t) then bjFinish(t, now) end
end

-- 더블다운에 더 필요한 칩 (못 하면 nil)
function G.bjDoubleCost(t, i)
    local p = t.seats[i]
    if t.phase ~= 'play' or not p or not p.inRound or p.done or p.doubled or #p.hand ~= 2 then return nil end
    return p.bet
end

function G.bjAct(t, i, action, now)
    local p = t.seats[i]
    if t.phase ~= 'play' or not p or not p.inRound or p.done then return false, '지금은 할 수 없어요.' end
    if action == 'hit' then
        p.hand[#p.hand + 1] = draw(t)
        if G.bjValue(p.hand) >= 21 then p.done = true end
    elseif action == 'stand' then
        p.done = true
    elseif action == 'double' then
        if not G.bjDoubleCost(t, i) then return false, '처음 두 장일 때만 더블다운할 수 있어요.' end
        p.bet = p.bet * 2
        p.doubled = true
        p.hand[#p.hand + 1] = draw(t)
        p.done = true
    else
        return false, '알 수 없는 동작이에요.'
    end
    if bjAllDone(t) then bjFinish(t, now) end
    return true
end

local function bjReset(t)
    for i = 1, t.cfg.Seats do
        local p = t.seats[i]
        if p then
            if p.gone then t.seats[i] = nil
            else p.bet, p.hand, p.inRound, p.done, p.doubled, p.result, p.won = 0, {}, false, false, false, nil, nil end
        end
    end
    t.dealer = {}
    t.phase = 'idle'
end

function G.bjTick(t, now)
    if t.phase == 'bet' and now >= t.timer then bjDeal(t, now)
    elseif t.phase == 'play' and now >= t.timer then
        for i = 1, t.cfg.Seats do local p = t.seats[i] if p and p.inRound then p.done = true end end
        bjFinish(t, now)
    elseif t.phase == 'done' and now >= t.timer then bjReset(t) end
end

--------------------------------------------------------------------------------
-- 바카라 (플레이어 1:1 · 뱅커 0.95:1 · 타이 8:1, 타이면 플레이어/뱅커 건 칩은 돌려줘요)
--------------------------------------------------------------------------------
local function bacVal(c) if c.r == 14 then return 1 elseif c.r >= 10 then return 0 end return c.r end
function G.bacPoint(cards)
    local s = 0
    for _, c in ipairs(cards) do s = s + bacVal(c) end
    return s % 10
end

-- 표준 3번째 카드 규칙. 결과 { player = {...}, banker = {...}, winner = 'player'|'banker'|'tie' }
function G.bacDeal(drawFn)
    local P, B = {}, {}
    P[1] = drawFn() B[1] = drawFn() P[2] = drawFn() B[2] = drawFn()
    local pp, bp = G.bacPoint(P), G.bacPoint(B)
    if pp < 8 and bp < 8 then
        local p3
        if pp <= 5 then p3 = drawFn() P[3] = p3 end
        local bDraw
        if not p3 then bDraw = bp <= 5
        else
            local v = bacVal(p3)
            if bp <= 2 then bDraw = true
            elseif bp == 3 then bDraw = v ~= 8
            elseif bp == 4 then bDraw = v >= 2 and v <= 7
            elseif bp == 5 then bDraw = v >= 4 and v <= 7
            elseif bp == 6 then bDraw = v == 6 or v == 7
            else bDraw = false end
        end
        if bDraw then B[3] = drawFn() end
    end
    pp, bp = G.bacPoint(P), G.bacPoint(B)
    return { player = P, banker = B, pp = pp, bp = bp, winner = pp > bp and 'player' or (bp > pp and 'banker' or 'tie') }
end

function G.newBaccarat(cfg)
    local t = newTable('baccarat', cfg)
    t.decks = cfg.Decks or 8
    t.shoe = G.newShoe(t.decks)
    return t
end

local SIDES = { player = true, banker = true, tie = true }
local SIDE_KO = { player = '플레이어', banker = '뱅커', tie = '타이' }
G.SIDE_KO = SIDE_KO

function G.bacBet(t, i, side, amount, now)
    local p = t.seats[i]
    if not p or p.gone then return false, '자리에 먼저 앉아 주세요.' end
    if not SIDES[side] then return false, '어디에 걸지 골라 주세요.' end
    if t.phase ~= 'idle' and t.phase ~= 'bet' then return false, '이번 판이 끝나면 걸 수 있어요.' end
    amount = math.floor(tonumber(amount) or 0)
    if amount < 1 then return false, '걸 칩을 정해 주세요.' end
    p.bets = p.bets or { player = 0, banker = 0, tie = 0 }
    local total = p.bets.player + p.bets.banker + p.bets.tie
    if p.bets[side] + amount < t.cfg.MinBet then return false, ('최소 %s칩부터 걸 수 있어요.'):format(fmt(t.cfg.MinBet)) end
    if total + amount > t.cfg.MaxBet then return false, ('한 판에 최대 %s칩까지 걸 수 있어요.'):format(fmt(t.cfg.MaxBet)) end
    if t.phase == 'idle' then t.phase = 'bet' t.timer = now + t.cfg.BetSeconds end
    p.bets[side] = p.bets[side] + amount
    return true
end

local function bacTotal(p) local b = p.bets return b and (b.player + b.banker + b.tie) or 0 end

local function bacResolve(t, now)
    local r = G.bacDeal(function() return draw(t) end)
    t.round = r
    for i = 1, t.cfg.Seats do
        local p = t.seats[i]
        local staked = p and bacTotal(p) or 0
        if staked > 0 then
            local b, back = p.bets, 0
            if r.winner == 'player' then back = back + b.player * 2
            elseif r.winner == 'banker' then back = back + math.floor(b.banker * 1.95)
            else back = back + b.player + b.banker + b.tie * 9 end
            pay(t, p, back, 'baccarat')
            p.won = back - staked
            p.result = p.won > 0 and ('+%s'):format(fmt(p.won)) or (p.won == 0 and '본전' or ('-%s'):format(fmt(-p.won)))
        end
    end
    t.phase = 'done'
    t.timer = now + t.cfg.ShowSeconds
end

function G.bacTick(t, now)
    if t.phase == 'bet' and now >= t.timer then bacResolve(t, now)
    elseif t.phase == 'done' and now >= t.timer then
        for i = 1, t.cfg.Seats do
            local p = t.seats[i]
            if p then
                if p.gone then t.seats[i] = nil else p.bets = { player = 0, banker = 0, tie = 0 } p.result, p.won = nil, nil end
            end
        end
        t.round = nil
        t.phase = 'idle'
    end
end

--------------------------------------------------------------------------------
-- 족보 (5~7장 중 가장 좋은 5장)
--------------------------------------------------------------------------------
local CAT_KO = { [0] = '하이카드', '원페어', '투페어', '트리플', '스트레이트', '플러시', '풀하우스', '포카드', '스트레이트 플러시' }

local function eval5(c)
    local rs = {}
    for k = 1, 5 do rs[k] = c[k].r end
    table.sort(rs, function(a, b) return a > b end)
    local flush = c[1].s == c[2].s and c[2].s == c[3].s and c[3].s == c[4].s and c[4].s == c[5].s
    local cnt = {}
    for _, r in ipairs(rs) do cnt[r] = (cnt[r] or 0) + 1 end
    local groups = {}
    for r, n in pairs(cnt) do groups[#groups + 1] = { r = r, n = n } end
    table.sort(groups, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.r > b.r end)
    local sh
    if #groups == 5 then
        if rs[1] - rs[5] == 4 then sh = rs[1]
        elseif rs[1] == 14 and rs[2] == 5 then sh = 5 end
    end
    if sh and flush then return { 8, sh } end
    if groups[1].n == 4 then return { 7, groups[1].r, groups[2].r } end
    if groups[1].n == 3 and groups[2].n == 2 then return { 6, groups[1].r, groups[2].r } end
    if flush then return { 5, rs[1], rs[2], rs[3], rs[4], rs[5] } end
    if sh then return { 4, sh } end
    if groups[1].n == 3 then return { 3, groups[1].r, groups[2].r, groups[3].r } end
    if groups[1].n == 2 and groups[2].n == 2 then return { 2, groups[1].r, groups[2].r, groups[3].r } end
    if groups[1].n == 2 then return { 1, groups[1].r, groups[2].r, groups[3].r, groups[4].r } end
    return { 0, rs[1], rs[2], rs[3], rs[4], rs[5] }
end

function G.cmp(a, b)
    for k = 1, math.max(#a, #b) do
        local x, y = a[k] or 0, b[k] or 0
        if x ~= y then return x > y and 1 or -1 end
    end
    return 0
end

function G.best(cards)
    local n = #cards
    if n <= 5 then return eval5(cards) end
    local best, pick = nil, {}
    local function rec(start, k)
        if k > 5 then
            local five = {}
            for m = 1, 5 do five[m] = cards[pick[m]] end
            local sc = eval5(five)
            if not best or G.cmp(sc, best) > 0 then best = sc end
            return
        end
        for j = start, n - (5 - k) do pick[k] = j rec(j + 1, k + 1) end
    end
    rec(1, 1)
    return best
end

function G.handName(score)
    if score[1] == 8 and score[2] == 14 then return '로열 플러시' end
    return CAT_KO[score[1]]
end

--------------------------------------------------------------------------------
-- 텍사스 홀덤 (노리밋 · 플레이어끼리 · 카지노 수수료 Rake %)
--------------------------------------------------------------------------------
function G.newHoldem(cfg)
    local t = newTable('holdem', cfg)
    t.button = 0
    t.board = {}
    t.hands = 0
    return t
end

local function N(t) return t.cfg.Seats end
local function canAct(p) return p and p.inHand and not p.folded and not p.allin end
local function live(p) return p and p.inHand and not p.folded end
local function needsAct(t, p) return canAct(p) and (not p.acted or p.bet < t.curBet) end

local function nextSeat(t, from, pred)
    for k = 1, N(t) do
        local i = ((from + k - 1) % N(t)) + 1
        if pred(t.seats[i]) then return i end
    end
end
local function count(t, pred)
    local n = 0
    for i = 1, N(t) do if pred(t.seats[i]) then n = n + 1 end end
    return n
end
local function eligible(p) return p and not p.gone and p.stack > 0 end

local function put(t, p, amount)
    amount = math.min(amount, p.stack)
    p.stack = p.stack - amount
    p.bet = p.bet + amount
    p.contrib = p.contrib + amount
    if p.stack == 0 then p.allin = true end
end

function G.heSit(t, i, info, buyin, now)
    if t.seats[i] then return false, '이미 누가 앉아 있어요.' end
    buyin = math.floor(tonumber(buyin) or 0)
    if buyin < t.cfg.MinBuy or buyin > t.cfg.MaxBuy then
        return false, ('바이인은 %s ~ %s칩이에요.'):format(fmt(t.cfg.MinBuy), fmt(t.cfg.MaxBuy))
    end
    t.seats[i] = { src = info.src, cid = info.cid, name = info.name, stack = buyin, bet = 0, contrib = 0, hole = {}, timeouts = 0 }
    if t.phase == 'idle' then t.timer = math.max(t.timer, now + t.cfg.StartDelay) end
    return true
end

-- 칩을 다 잃었을 때 다시 사기
function G.heRebuy(t, i, amount)
    local p = t.seats[i]
    amount = math.floor(tonumber(amount) or 0)
    if not p or p.gone then return false, '자리에 먼저 앉아 주세요.' end
    if p.inHand and not p.folded then return false, '이번 판이 끝나면 칩을 더할 수 있어요.' end
    if amount < 1 or p.stack + amount > t.cfg.MaxBuy then return false, ('테이블 칩은 최대 %s칩이에요.'):format(fmt(t.cfg.MaxBuy)) end
    p.stack = p.stack + amount
    return true
end

local function showdown(t, now)
    local seats = t.seats
    -- 아무도 받지 않은 베팅은 돌려줘요
    local top, topI, second = -1, nil, -1
    for i = 1, N(t) do
        local p = seats[i]
        if p and p.contrib > 0 then
            if p.contrib > top then second = top top, topI = p.contrib, i
            elseif p.contrib > second then second = p.contrib end
        end
    end
    if topI and second >= 0 and top > second and live(seats[topI]) then
        local back = top - math.max(second, 0)
        seats[topI].contrib = seats[topI].contrib - back
        seats[topI].stack = seats[topI].stack + back
    end

    local liveN = count(t, live)
    local scores = {}
    for i = 1, N(t) do
        local p = seats[i]
        if live(p) and liveN > 1 then   -- 혼자 남으면 패를 비교하지 않아요 (보드가 덜 깔렸을 수 있어요)
            local all = { table.unpack(t.board) }
            all[#all + 1] = p.hole[1] all[#all + 1] = p.hole[2]
            scores[i] = G.best(all)
            if liveN > 1 then p.shown = true p.handName = G.handName(scores[i]) end
        end
    end

    -- 사이드 팟
    local levels, seen = {}, {}
    for i = 1, N(t) do
        local p = seats[i]
        if p and p.contrib > 0 and not seen[p.contrib] then seen[p.contrib] = true levels[#levels + 1] = p.contrib end
    end
    table.sort(levels)
    local prev, rake, potsWon, carry, lastWinners = 0, 0, {}, 0, nil
    local totalPot = 0
    for i = 1, N(t) do local p = seats[i] if p then totalPot = totalPot + p.contrib end end
    local rakeLeft = math.min(math.floor(totalPot * (t.cfg.RakePercent or 0) / 100), t.cfg.RakeCap or math.huge)
    if liveN <= 1 and t.board and #t.board < 3 then rakeLeft = 0 end   -- 플랍 전에 끝나면 수수료 없음
    for _, L in ipairs(levels) do
        local amount = 0
        for i = 1, N(t) do
            local p = seats[i]
            if p then amount = amount + math.min(p.contrib, L) - math.min(p.contrib, prev) end
        end
        local r = math.min(rakeLeft, amount)
        rakeLeft = rakeLeft - r
        rake = rake + r
        amount = amount - r
        local best, winners = nil, {}
        for i = 1, N(t) do
            local p = seats[i]
            if live(p) and p.contrib >= L then
                local c = (best and scores[i]) and G.cmp(scores[i], best) or 1
                if c > 0 then best, winners = scores[i], { i } elseif c == 0 then winners[#winners + 1] = i end
            end
        end
        if #winners == 0 then
            carry = carry + amount   -- 접은 사람만 낸 몫 → 남은 사람 중 가장 좋은 패에게
            amount = 0
        else
            amount = amount + carry
            carry = 0
            lastWinners = winners
        end
        if #winners > 0 and amount > 0 then
            local share = math.floor(amount / #winners)
            local extra = amount - share * #winners
            -- 남는 칩은 버튼 왼쪽부터
            table.sort(winners, function(a, b) return ((a - t.button - 1) % N(t)) < ((b - t.button - 1) % N(t)) end)
            for k, wi in ipairs(winners) do
                local w = seats[wi]
                local got = share + ((k <= extra) and 1 or 0)
                w.stack = w.stack + got
                w.won = (w.won or 0) + got
                potsWon[#potsWon + 1] = wi
            end
        end
        prev = L
    end
    if carry > 0 then
        -- 남은 사람 전체에서 가장 좋은 패
        local best, ws = nil, {}
        for i = 1, N(t) do
            if live(seats[i]) then
                local c = (best and scores[i]) and G.cmp(scores[i], best) or (best and 0 or 1)
                if c > 0 then best, ws = scores[i], { i } elseif c == 0 then ws[#ws + 1] = i end
            end
        end
        ws = (#ws > 0 and ws) or lastWinners or {}
        local share = #ws > 0 and math.floor(carry / #ws) or 0
        for k, wi in ipairs(ws) do
            local got = share + ((k <= carry - share * #ws) and 1 or 0)
            seats[wi].stack = seats[wi].stack + got
            seats[wi].won = (seats[wi].won or 0) + got
        end
    end
    t.rake = rake
    -- 결과 글
    local lines = {}
    for i = 1, N(t) do
        local p = seats[i]
        if p and p.inHand then
            local net = (p.won or 0) - p.contrib
            if (p.won or 0) > 0 then
                p.result = ('%s%s%s'):format(net >= 0 and '+' or '-', fmt(math.abs(net)), p.handName and (' · ' .. p.handName) or '')
                lines[#lines + 1] = ('%s %s칩%s'):format(p.name, fmt(p.won), p.handName and (' (' .. p.handName .. ')') or '')
            elseif p.contrib > 0 then
                p.result = ('-%s'):format(fmt(p.contrib))
            end
        end
    end
    t.summary = #lines > 0 and ('🏆 ' .. table.concat(lines, ', ')) or nil
    t.phase = 'done'
    t.toAct = nil
    t.timer = now + t.cfg.ShowSeconds
end

local function dealStreet(t)
    local n = (#t.board == 0) and 3 or 1
    for _ = 1, n do t.board[#t.board + 1] = table.remove(t.deck) end
    t.street = (#t.board == 3 and 'flop') or (#t.board == 4 and 'turn') or 'river'
end

local function progress(t, now)
    if count(t, live) <= 1 then return showdown(t, now) end
    local nxt = nextSeat(t, t.toAct or t.button, function(p) return needsAct(t, p) end)
    if nxt then
        t.toAct = nxt
        t.timer = now + t.cfg.ActSeconds
        return
    end
    -- 이번 라운드 끝
    for i = 1, N(t) do local p = t.seats[i] if p then p.bet = 0 p.acted = false end end
    t.curBet, t.minRaise = 0, t.cfg.BigBlind
    if #t.board >= 5 then return showdown(t, now) end
    if count(t, canAct) <= 1 then
        while #t.board < 5 do dealStreet(t) end
        return showdown(t, now)
    end
    dealStreet(t)
    t.toAct = t.button
    return progress(t, now)
end

function G.heStart(t, now)
    if count(t, eligible) < 2 then return false end
    t.hands = t.hands + 1
    t.deck = G.newShoe(1)
    t.board, t.summary, t.rake, t.street = {}, nil, 0, 'preflop'
    for i = 1, N(t) do
        local p = t.seats[i]
        if p then
            p.inHand = eligible(p)
            p.folded, p.allin, p.acted, p.shown = false, false, false, false
            p.bet, p.contrib, p.won, p.result, p.handName, p.hole = 0, 0, 0, nil, nil, {}
        end
    end
    t.button = nextSeat(t, t.button, eligible)
    local sb, bb
    if count(t, eligible) == 2 then sb = t.button else sb = nextSeat(t, t.button, eligible) end
    bb = nextSeat(t, sb, eligible)
    t.sb, t.bb = sb, bb
    put(t, t.seats[sb], t.cfg.SmallBlind)
    put(t, t.seats[bb], t.cfg.BigBlind)
    t.curBet, t.minRaise = t.cfg.BigBlind, t.cfg.BigBlind
    for _ = 1, 2 do
        for k = 1, N(t) do
            local i = ((sb + k - 2) % N(t)) + 1
            local p = t.seats[i]
            if p and p.inHand then p.hole[#p.hole + 1] = table.remove(t.deck) end
        end
    end
    t.phase = 'hand'
    t.toAct = bb
    progress(t, now)
    return true
end

-- action: fold | check | call | raise (amount = 이번 라운드 총 베팅) | allin
function G.heAct(t, i, action, amount, now)
    local p = t.seats[i]
    if t.phase ~= 'hand' or t.toAct ~= i or not canAct(p) then return false, '내 차례가 아니에요.' end
    local toCall = t.curBet - p.bet
    if action == 'fold' then
        p.folded = true
    elseif action == 'check' then
        if toCall > 0 then return false, ('%s칩을 맞추거나 접어야 해요.'):format(fmt(toCall)) end
    elseif action == 'call' then
        put(t, p, toCall)
    elseif action == 'raise' or action == 'allin' then
        local to = action == 'allin' and (p.bet + p.stack) or math.floor(tonumber(amount) or 0)
        local maxTo = p.bet + p.stack
        if to > maxTo then to = maxTo end
        if to <= t.curBet then
            if to == maxTo then put(t, p, maxTo - p.bet)      -- 콜보다 적은 올인
            else return false, '지금 베팅보다 높게 올려 주세요.' end
        else
            local minTo = t.curBet + t.minRaise
            if to < minTo and to < maxTo then return false, ('최소 %s칩까지 올려야 해요.'):format(fmt(minTo)) end
            local raise = to - t.curBet
            put(t, p, to - p.bet)
            if raise >= t.minRaise then t.minRaise = raise end
            t.curBet = to
            for k = 1, N(t) do local q = t.seats[k] if q and q ~= p then q.acted = false end end
        end
    else
        return false, '알 수 없는 동작이에요.'
    end
    p.acted = true
    p.timeouts = 0
    p.last = action
    progress(t, now)
    return true
end

-- 일어나기: 판 중이면 접고, 남은 칩은 바로 돌려줘요
function G.heLeave(t, i, now)
    local p = t.seats[i]
    if not p then return end
    if t.phase == 'hand' and live(p) then
        p.folded = true
        p.acted = true
        if t.toAct == i or count(t, live) <= 1 then progress(t, now) end
    end
    pay(t, p, p.stack, 'holdem-cashout')
    p.stack = 0
    if t.phase == 'hand' and p.inHand then p.gone = true else t.seats[i] = nil end
end

function G.heTick(t, now)
    if t.phase == 'idle' then
        if now >= t.timer and count(t, eligible) >= 2 then G.heStart(t, now) end
    elseif t.phase == 'hand' and now >= t.timer then
        local i = t.toAct
        local p = t.seats[i]
        if p then
            local n = (p.timeouts or 0) + 1
            G.heAct(t, i, (t.curBet - p.bet) > 0 and 'fold' or 'check', 0, now)
            p.timeouts = n
            if n >= (t.cfg.KickAfterTimeouts or 2) then p.kick = true end   -- main.lua 가 자리에서 일으켜요
        end
    elseif t.phase == 'done' and now >= t.timer then
        for i = 1, N(t) do
            local p = t.seats[i]
            if p then
                if p.gone then t.seats[i] = nil
                else p.inHand, p.bet, p.contrib, p.hole, p.shown, p.handName, p.result, p.won, p.last = false, 0, 0, {}, false, nil, nil, 0, nil end
            end
        end
        t.board, t.summary, t.toAct = {}, nil, nil
        t.phase = 'idle'
        t.timer = now + t.cfg.NextHandSeconds
    end
end

--------------------------------------------------------------------------------
-- 공통
--------------------------------------------------------------------------------
function G.new(game, cfg)
    if game == 'blackjack' then return G.newBlackjack(cfg)
    elseif game == 'baccarat' then return G.newBaccarat(cfg)
    elseif game == 'holdem' then return G.newHoldem(cfg) end
end

-- 블랙잭 · 바카라 앉기 (홀덤은 heSit)
function G.sit(t, i, info)
    i = i or freeSeat(t)
    if not i or i < 1 or i > t.cfg.Seats then return false, '빈자리가 없어요.' end
    if t.seats[i] then return false, '이미 누가 앉아 있어요.' end
    t.seats[i] = { src = info.src, cid = info.cid, name = info.name, bet = 0, hand = {}, bets = { player = 0, banker = 0, tie = 0 } }
    return true, i
end
G.freeSeat = freeSeat

-- 블랙잭 · 바카라 일어나기: 베팅 시간이면 건 칩을 돌려주고, 판 중이면 끝까지 계산해서 줘요
function G.leave(t, i, now)
    local p = t.seats[i]
    if not p then return end
    if t.game == 'holdem' then return G.heLeave(t, i, now) end
    if t.phase == 'bet' or t.phase == 'idle' then
        local back = t.game == 'blackjack' and p.bet or bacTotal(p)
        pay(t, p, back, 'refund')
        t.seats[i] = nil
        -- 아무도 안 걸었으면 다시 대기
        local any = false
        for k = 1, t.cfg.Seats do local q = t.seats[k] if q and ((q.bet or 0) > 0 or bacTotal(q) > 0) then any = true end end
        if not any then t.phase = 'idle' end
    elseif t.phase == 'done' then
        t.seats[i] = nil
    else
        p.gone = true
        p.done = true
        if t.game == 'blackjack' and bjAllDone(t) then bjFinish(t, now) end
    end
end

function G.tick(t, now)
    if t.game == 'blackjack' then G.bjTick(t, now)
    elseif t.game == 'baccarat' then G.bacTick(t, now)
    elseif t.game == 'holdem' then G.heTick(t, now) end
end

-- 이 사람에게 보여줄 테이블 모습 (남의 홀 카드 · 딜러 뒷장은 숨겨요)
local HIDDEN = { r = 0, s = 0 }
function G.view(t, src, now)
    local v = { game = t.game, phase = t.phase, left = math.max(0, math.ceil((t.timer or 0) - now)), seats = {}, mine = G.seatOf(t, src) }
    for i = 1, t.cfg.Seats do
        local p = t.seats[i]
        if p and not p.gone then
            local s = { name = p.name, me = p.src == src, result = p.result }
            if t.game == 'blackjack' then
                s.bet, s.hand, s.done = p.bet, p.hand, p.done
                s.value = #p.hand > 0 and G.bjValue(p.hand) or nil
                s.canDouble = G.bjDoubleCost(t, i) ~= nil
            elseif t.game == 'baccarat' then
                s.bets = p.bets
            else
                s.stack, s.bet, s.folded, s.allin, s.inHand, s.last = p.stack, p.bet, p.folded, p.allin, p.inHand, p.last
                s.handName = p.handName
                if p.inHand and #p.hole > 0 then
                    if p.src == src or p.shown then s.hole = p.hole else s.hole = { HIDDEN, HIDDEN } end
                end
            end
            v.seats[tostring(i)] = s   -- 글자 키: JSON 배열(0부터)로 바뀌지 않게
        end
    end
    if t.game == 'blackjack' then
        if t.phase == 'play' and #t.dealer >= 2 then
            v.dealer = { t.dealer[1], HIDDEN }
            v.dealerValue = G.bjValue({ t.dealer[1] })
        else
            v.dealer = t.dealer
            v.dealerValue = #t.dealer > 0 and G.bjValue(t.dealer) or nil
        end
    elseif t.game == 'baccarat' then
        v.round = t.round
    else
        v.board, v.toAct, v.button, v.curBet, v.minRaise, v.summary = t.board, t.toAct, t.button, t.curBet, t.minRaise, t.summary
        v.sb, v.bb = t.cfg.SmallBlind, t.cfg.BigBlind
        local pot = 0
        for i = 1, t.cfg.Seats do local p = t.seats[i] if p then pot = pot + (p.contrib or 0) end end
        v.pot = pot
        local me = v.mine and t.seats[v.mine]
        if me and t.phase == 'hand' and t.toAct == v.mine then
            v.toCall = math.min(t.curBet - me.bet, me.stack)
            v.minTo = math.min(t.curBet + t.minRaise, me.bet + me.stack)
            v.maxTo = me.bet + me.stack
        end
    end
    return v
end

return G

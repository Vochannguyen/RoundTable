local _, addon = ...
local Ledger = {}
addon.Ledger = Ledger

function Ledger.tally(session, player)
    local used, won = 0, 0
    for _, drop in ipairs(session.drops) do
        local award = drop.award
        if award and award.player == player then
            won = won + 1
            if award.kind == "need" then used = used + 1 end
        end
    end
    local remaining = session.limit + (session.players[player].adjustment or 0) - used
    return used, remaining, won
end

function Ledger.recommend(session, drop)
    local winner, highest, tied
    for player, roll in pairs(drop.rolls) do
        local _, remaining = Ledger.tally(session, player)
        if drop.free or remaining > 0 then
            if not highest or roll > highest then
                winner, highest, tied = player, roll, false
            elseif roll == highest then
                tied = true
            end
        end
    end
    return winner, highest, tied
end

function Ledger.award(session, drop, player, kind, vendorCopper, timestamp)
    if drop.award then return nil, "Reverse the existing award first." end
    if not session.players[player] then return nil, "Unknown raid player." end
    local _, remaining = Ledger.tally(session, player)
    if drop.free then
        if kind ~= "free" then return nil, "Use free for this drop." end
    elseif kind == "need" then
        if remaining <= 0 then return nil, "This player is out of Need credits." end
        if not drop.rolls[player] then return nil, "Record the player's Need roll first." end
    elseif kind == "greed" or kind == "transmog" then
        if Ledger.recommend(session, drop) then return nil, "An eligible Need roll takes priority." end
        if kind == "transmog" and (not vendorCopper or vendorCopper < 1) then
            return nil, "Enter the vendor price in copper."
        end
    else
        return nil, "Award types are need, greed, transmog and free."
    end
    drop.award = {
        player = player, kind = kind, roll = drop.rolls[player], timestamp = timestamp,
        vendorCopper = kind == "transmog" and vendorCopper or nil,
    }
    return true
end

function Ledger.reverse(drop, timestamp)
    if not drop.award then return nil, "There is no award to reverse." end
    drop.reversals = drop.reversals or {}
    table.insert(drop.reversals, {award = drop.award, timestamp = timestamp})
    drop.award = nil
    return true
end

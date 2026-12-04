local addonName, addon = ...
local Ledger = addon.Ledger
local db
local function say(message) print("RoundTable: " .. message) end
local function clean(value) return (value or ""):match("^%s*(.-)%s*$") end

local function addUnit(session, unit)
    local name, realm = UnitFullName(unit)
    if not name then return end
    if not realm or realm == "" then realm = GetNormalizedRealmName() end
    local key = name .. "-" .. realm
    local class = UnitClass(unit)
    session.players[key] = session.players[key] or {class = class or "Unknown"}
end

local function updateRoster()
    if not db or not db.active then return end
    if IsInRaid() then
        for index = 1, GetNumGroupMembers() do
            addUnit(db.active, "raid" .. index)
        end
    end
end

local function findPlayer(session, query)
    local matched
    for name in pairs(session.players) do
        if name:lower() == query:lower() then return name end
        if name:match("^[^-]+"):lower() == query:lower() then
            if matched then matched = false else
                if matched == nil then matched = name end
            end
        end
    end
    return matched or nil
end

local function report(session)
    local lines = {session.name .. " | " .. (session.ended and "Ended" or "Active"),
        "Player | Class | Need used | Remaining | Items won"}
    local names = {}
    for name in pairs(session.players) do table.insert(names, name) end
    table.sort(names)
    for _, name in ipairs(names) do
        local used, remaining, won = Ledger.tally(session, name)
        table.insert(lines, string.format("%s | %s | %d | %d | %d",
            name, session.players[name].class, used, math.max(0, remaining), won))
    end
    for index, drop in ipairs(session.drops) do
        table.insert(lines, string.format("#%d %s (%s)", index, drop.item, drop.free and "free" or "gear"))
        local rollers = {}
        for name in pairs(drop.rolls) do table.insert(rollers, name) end
        table.sort(rollers)
        for _, name in ipairs(rollers) do
            local _, remaining = Ledger.tally(session, name)
            local eligibility = ""
            if not session.ended and not drop.award then
                eligibility = (drop.free or remaining > 0) and " (eligible)" or " (ineligible)"
            end
            table.insert(lines, string.format("  %s: %d%s", name, drop.rolls[name], eligibility))
        end
        if drop.award then
            local award = drop.award
            local price = award.vendorCopper and string.format(", vendor price %d copper", award.vendorCopper) or ""
            table.insert(lines, "  Awarded to " .. award.player .. " (" .. award.kind .. price .. ")")
        elseif not session.ended then
            local name, roll, tied = Ledger.recommend(session, drop)
            if tied then
                table.insert(lines, "  Tie at " .. roll .. ". Resolve before awarding.")
            elseif name then
                table.insert(lines, "  Recommended: " .. name .. " (" .. roll .. ")")
            end
        end
        for _, reversal in ipairs(drop.reversals or {}) do
            table.insert(lines, "  Reversed award to " .. reversal.award.player .. " (" .. reversal.award.kind .. ")")
        end
    end
    return table.concat(lines, "\n")
end

local dashboard, reportBox
local function showReport(content)
    if not dashboard then
        dashboard = CreateFrame("Frame", "RoundTableDashboard", UIParent, "BasicFrameTemplateWithInset")
        dashboard:SetSize(740, 480)
        dashboard:SetPoint("CENTER")
        dashboard:SetFrameStrata("DIALOG")
        dashboard.TitleText:SetText("RoundTable")
        local scroll = CreateFrame("ScrollFrame", nil, dashboard, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 14, -34)
        scroll:SetPoint("BOTTOMRIGHT", -33, 14)
        reportBox = CreateFrame("EditBox", nil, scroll)
        reportBox:SetWidth(675)
        reportBox:SetMultiLine(true)
        reportBox:SetFontObject(ChatFontNormal)
        reportBox:SetAutoFocus(false)
        reportBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        scroll:SetScrollChild(reportBox)
    end
    reportBox:SetText(content)
    reportBox:SetCursorPosition(0)
    dashboard:Show()
end

local function command(input)
    local action, args = clean(input):match("^(%S+)%s*(.*)$")
    local session = db.active
    if not action then
        if session then showReport(report(session)) else say("Use /rt help to see commands.") end
        return
    end
    action = action:lower()
    if action == "help" then
        say("/rt start Raid name | end | limit N | history [ID] | show")
        say("/rt item gear|free Item link or name | roll ID Player 1-100")
        say("/rt award ID Player need|greed|transmog|free [vendor copper]")
        say("/rt adjust Player +/-N Reason | reverse ID")
        return
    elseif action == "start" then
        if session then return say("End the active raid first.") end
        if not IsInRaid() then return say("Join a raid before starting a session.") end
        if args == "" then return say("Enter a raid name.") end
        db.active = {name = args, limit = db.limit, started = time(), players = {}, drops = {}, adjustments = {}}
        updateRoster()
        showReport(report(db.active))
        return
    elseif action == "limit" then
        local limit = args:match("^%d+$") and tonumber(args)
        if not limit or limit > 99 then return say("Enter a limit from 0 to 99.") end
        db.limit = limit
        return say("New sessions will start with " .. limit .. " Need credits per player.")
    elseif action == "history" then
        if args ~= "" then
            local id = tonumber(args)
            local entry = id and db.history[id]
            if entry then showReport(report(entry)) else say("Unknown session ID.") end
        else
            local lines = {"Raid history | Use /rt history ID to open a session."}
            for id, entry in ipairs(db.history) do
                table.insert(lines, string.format("%d | %s | %s", id, date("%Y-%m-%d", entry.started), entry.name))
            end
            showReport(table.concat(lines, "\n"))
        end
        return
    end
    if not session then return say("Start a raid with /rt start Raid name.") end
    if action == "end" then
        session.ended = time()
        table.insert(db.history, session)
        db.active = nil
        showReport(report(session))
        return
    elseif action == "show" then
        showReport(report(session))
        return
    elseif action == "item" then
        local kind, item = args:match("^(%S+)%s+(.+)$")
        if kind ~= "gear" and kind ~= "free" then return say("Use /rt item gear|free Item name.") end
        table.insert(session.drops, {item = item, free = kind == "free", rolls = {}})
    elseif action == "adjust" then
        local query, amount, reason = args:match("^(%S+)%s+([+-]%d+)%s+(.+)$")
        local player = query and findPlayer(session, query)
        local delta = tonumber(amount)
        if not player or not delta or math.abs(delta) > 99 or delta == 0 then
            return say("Use /rt adjust Player +/-N Reason with a unique player name.")
        end
        local _, remaining = Ledger.tally(session, player)
        if remaining + delta < 0 then return say("The adjustment would leave negative credits.") end
        local member = session.players[player]
        member.adjustment = (member.adjustment or 0) + delta
        table.insert(session.adjustments, {player = player, delta = delta, reason = reason, timestamp = time()})
    elseif action == "roll" or action == "award" or action == "reverse" then
        local id, rest = args:match("^(%d+)%s*(.*)$")
        local drop = id and session.drops[tonumber(id)]
        if not drop then return say("Unknown item ID. Use /rt show to see IDs.") end
        local ok, message
        if action == "reverse" then
            ok, message = Ledger.reverse(drop, time())
        else
            local query, value, extra = rest:match("^(%S+)%s+(%S+)%s*(.*)$")
            local player = query and findPlayer(session, query)
            if not player then return say("Unknown or ambiguous player. Use the full name from the dashboard.") end
            if action == "roll" then
                if drop.award then return say("Reverse the award before changing rolls.") end
                local roll = value:match("^%d+$") and tonumber(value)
                if not roll or roll < 1 or roll > 100 or extra ~= "" then return say("Enter a roll from 1 to 100.") end
                drop.rolls[player] = roll
                ok = true
            else
                local copper = extra:match("^%d+$") and tonumber(extra)
                if copper and copper > 2147483647 then return say("Vendor price is too large.") end
                if extra ~= "" and (value ~= "transmog" or not copper) then return say("Enter vendor price in whole copper for transmog.") end
                ok, message = Ledger.award(session, drop, player, value, copper, time())
            end
        end
        if not ok then return say(message) end
    else
        return say("Unknown command. Use /rt help.")
    end
    showReport(report(session))
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= addonName then return end
        RoundTableDB = RoundTableDB or {limit = 2, history = {}}
        db = RoundTableDB
        SLASH_ROUNDTABLE1 = "/roundtable"
        SLASH_ROUNDTABLE2 = "/rt"
        SlashCmdList.ROUNDTABLE = command
        self:UnregisterEvent("ADDON_LOADED")
    end
    updateRoster()
end)

local ADDON = ...

local defaults = {
    enabled = true,
    crit = true,
    kill = true,
    sound = false,
    intensity = 1.0, -- 0.2 .. 1.0, scales flash alpha
    cooldown = 0.6,  -- min seconds between impacts
}

local LINES = 28
local STEPS = {
    -- { duration, mode }
    { 0.045, "white" },
    { 0.060, "lines" },
    { 0.045, "white" },
    { 0.090, "fade" },
}

local frame = CreateFrame("Frame", "ImpactFramesFrame", UIParent)
frame:SetAllPoints(UIParent)
frame:SetFrameStrata("FULLSCREEN_DIALOG")
frame:EnableMouse(false)
frame:Hide()

local black = frame:CreateTexture(nil, "BACKGROUND")
black:SetAllPoints()
black:SetColorTexture(0, 0, 0, 1)

local white = frame:CreateTexture(nil, "ARTWORK")
white:SetAllPoints()
white:SetColorTexture(1, 1, 1, 1)

local lines = {}
for i = 1, LINES do
    lines[i] = frame:CreateTexture(nil, "OVERLAY")
    lines[i]:SetColorTexture(1, 1, 1, 1)
end

local function LayoutLines()
    local w, h = UIParent:GetSize()
    local reach = math.sqrt(w * w + h * h) / 2
    local len = reach * 0.85
    for i, t in ipairs(lines) do
        local a = (i / LINES) * 2 * math.pi + math.random() * 0.15
        local r = reach * 0.35 + len / 2
        t:ClearAllPoints()
        t:SetSize(len, 2 + math.random() * 7)
        t:SetPoint("CENTER", UIParent, "CENTER", math.cos(a) * r, math.sin(a) * r)
        t:SetRotation(a)
    end
end

local step, elapsed, power = 0, 0, 1

local function Apply(mode, progress)
    local p = power
    if mode == "white" then
        black:SetAlpha(1); white:SetAlpha(p)
        for _, t in ipairs(lines) do t:SetAlpha(0) end
    elseif mode == "lines" then
        black:SetAlpha(0.35 + 0.65 * p); white:SetAlpha(0)
        for _, t in ipairs(lines) do t:SetAlpha(p) end
    else -- fade
        local k = 1 - progress
        black:SetAlpha(0); white:SetAlpha(0.5 * p * k)
        for _, t in ipairs(lines) do t:SetAlpha(0) end
    end
end

frame:SetScript("OnUpdate", function(self, dt)
    elapsed = elapsed + dt
    local s = STEPS[step]
    while s and elapsed >= s[1] do
        elapsed = elapsed - s[1]
        step = step + 1
        s = STEPS[step]
        if s and s[2] == "lines" then LayoutLines() end
    end
    if not s then self:Hide(); return end
    Apply(s[2], elapsed / s[1])
end)

local last = 0
local function Impact(force)
    local db = ImpactFramesDB
    if not force and not db.enabled then return end
    local now = GetTime()
    if not force and now - last < db.cooldown then return end
    last = now
    power = db.intensity
    step, elapsed = 1, 0
    Apply(STEPS[1][2], 0)
    frame:Show()
    if db.sound then PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856) end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= ADDON then return end
        ImpactFramesDB = ImpactFramesDB or {}
        for k, v in pairs(defaults) do
            if ImpactFramesDB[k] == nil then ImpactFramesDB[k] = v end
        end
        self:UnregisterEvent("ADDON_LOADED")
        self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
        return
    end

    local _, sub, _, src = CombatLogGetCurrentEventInfo()
    if src ~= UnitGUID("player") then return end
    local db = ImpactFramesDB

    if sub == "PARTY_KILL" then
        if db.kill then Impact() end
        return
    end
    if not db.crit then return end

    local crit
    if sub == "SWING_DAMAGE" then
        crit = select(18, CombatLogGetCurrentEventInfo())
    elseif sub == "SPELL_DAMAGE" or sub == "RANGE_DAMAGE" or sub == "SPELL_PERIODIC_DAMAGE" then
        crit = select(21, CombatLogGetCurrentEventInfo())
    end
    if crit then Impact() end
end)

SLASH_IMPACTFRAMES1 = "/impact"
SlashCmdList.IMPACTFRAMES = function(msg)
    local db = ImpactFramesDB
    local cmd, arg = msg:match("^(%S*)%s*(%S*)")
    cmd = cmd:lower()
    local function flip(key)
        db[key] = not db[key]
        print("|cffff4040ImpactFrames|r " .. key .. ": " .. (db[key] and "ON" or "OFF"))
    end
    if cmd == "test" or cmd == "" then
        Impact(true)
        if cmd == "" then print("|cffff4040ImpactFrames|r /impact test|on|crit|kill|sound|intensity <0.2-1>|cd <sec>") end
    elseif cmd == "on" or cmd == "off" then
        db.enabled = (cmd == "on")
        print("|cffff4040ImpactFrames|r " .. (db.enabled and "ON" or "OFF"))
    elseif cmd == "crit" or cmd == "kill" or cmd == "sound" then
        flip(cmd)
    elseif cmd == "intensity" then
        local n = tonumber(arg)
        if n then db.intensity = math.max(0.2, math.min(1, n)) end
        print("|cffff4040ImpactFrames|r intensity: " .. db.intensity)
    elseif cmd == "cd" then
        local n = tonumber(arg)
        if n then db.cooldown = math.max(0.1, n) end
        print("|cffff4040ImpactFrames|r cooldown: " .. db.cooldown)
    end
end

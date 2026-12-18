local ADDON = ...

local defaults = {
    enabled = true,
    crit = true,
    kill = true,
    sound = false,
    intensity = 1.0, -- 0.2 .. 1.0, scales flash alpha
    cooldown = 0.6,  -- min seconds between impacts
    mode = "tunnel", -- "tunnel" (speed lines toward the mob, negative flicker) or "flash"
}

local function dbg(...)
    if ImpactFramesDB and ImpactFramesDB.debug then
        print("|cffff4040IF-debug|r", ...)
    end
end

local LINES = 56
local STREAK = "Interface\\AddOns\\ImpactFrames\\Streak"
local STEPS_FLASH = {
    -- { duration, mode, relayout }
    { 0.045, "white" },
    { 0.060, "lines" },
    { 0.045, "white" },
    { 0.090, "fade" },
}
local STEPS_TUNNEL = {
    { 0.035, "white" },
    { 0.060, "invA", true }, -- dark bg, white lines
    { 0.060, "invB" },       -- same lines, negative
    { 0.060, "invA", true }, -- new lines
    { 0.130, "fade" },
}
local STEPS = STEPS_FLASH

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
    local t = frame:CreateTexture(nil, "OVERLAY")
    t:SetTexture(STREAK)
    lines[i] = t
end
local geo = {} -- per-line { angle, inner, length, thick }

local function SetLineColor(c)
    for _, t in ipairs(lines) do t:SetVertexColor(c, c, c, 1) end
end

-- screen position (UIParent space) of the mob that got hit
local ox, oy = 0, 0
local function ResolveOrigin(guid)
    local W, H = UIParent:GetSize()
    local plate
    if C_NamePlate and C_NamePlate.GetNamePlates then
        if guid then
            for _, p in ipairs(C_NamePlate.GetNamePlates()) do
                local u = p.namePlateUnitToken or (p.UnitFrame and p.UnitFrame.unit)
                if u and UnitGUID(u) == guid then plate = p; break end
            end
        elseif UnitExists("target") then
            plate = C_NamePlate.GetNamePlateForUnit("target")
        end
    end
    local x, y = plate and plate:GetCenter()
    if x then
        local s = plate:GetEffectiveScale() / UIParent:GetEffectiveScale()
        ox, oy = x * s, y * s - H * 0.06 -- plate floats above the head
        dbg("origin nameplate", math.floor(ox), math.floor(oy))
    else
        ox, oy = W / 2, H / 2
        dbg("origin screen center (no nameplate; enable enemy nameplates with V)")
    end
end

local function LayoutLines()
    local W, H = UIParent:GetSize()
    local reach = math.max(math.sqrt(ox ^ 2 + oy ^ 2), math.sqrt((W - ox) ^ 2 + oy ^ 2),
        math.sqrt(ox ^ 2 + (H - oy) ^ 2), math.sqrt((W - ox) ^ 2 + (H - oy) ^ 2)) * 1.05
    for i = 1, LINES do
        local inner = H * 0.07 * (0.6 + math.random() * 0.9)
        geo[i] = {
            angle = (i / LINES) * 2 * math.pi + (math.random() - 0.5) * 0.12,
            inner = inner,
            length = (reach - inner) * (0.45 + math.random() * 0.6),
            thick = 5 + math.random() * 20,
        }
    end
end

local function PlaceLines(zoom)
    for i, t in ipairs(lines) do
        local g = geo[i]
        if g then
            local mid = (g.inner + g.length / 2) * zoom
            t:ClearAllPoints()
            t:SetSize(g.length * zoom, g.thick)
            t:SetPoint("CENTER", UIParent, "BOTTOMLEFT", ox + math.cos(g.angle) * mid, oy + math.sin(g.angle) * mid)
            t:SetRotation(g.angle)
        end
    end
end

local step, elapsed, total, power = 0, 0, 0, 1
local prevMode

local function Apply(mode, progress)
    local p = power
    local changed = mode ~= prevMode
    prevMode = mode
    local zoom = 1 + 0.4 * math.min(1, total / 0.4)
    if mode == "white" then
        black:SetAlpha(1); white:SetAlpha(p)
        for _, t in ipairs(lines) do t:SetAlpha(0) end
    elseif mode == "lines" then
        black:SetAlpha(0.35 + 0.65 * p); white:SetAlpha(0)
        if changed then SetLineColor(1); LayoutLines() end
        PlaceLines(1)
        for _, t in ipairs(lines) do t:SetAlpha(p) end
    elseif mode == "invA" or mode == "invB" then
        local dark = (mode == "invA")
        local bg = 0.55 + 0.4 * p -- keep the mob faintly visible through the middle
        black:SetAlpha(dark and bg or 0); white:SetAlpha(dark and 0 or bg)
        if changed then
            SetLineColor(dark and 1 or 0)
            for _, t in ipairs(lines) do t:SetAlpha(p) end
        end
        PlaceLines(zoom)
    else -- fade
        if changed then SetLineColor(1) end
        black:SetAlpha(0); white:SetAlpha(0)
        local k = 1 - progress
        for _, t in ipairs(lines) do t:SetAlpha(0.9 * p * k) end
        PlaceLines(zoom)
    end
end

frame:SetScript("OnUpdate", function(self, dt)
    elapsed = elapsed + dt
    total = total + dt
    local s = STEPS[step]
    while s and elapsed >= s[1] do
        elapsed = elapsed - s[1]
        step = step + 1
        s = STEPS[step]
        if s and s[3] then LayoutLines() end
    end
    if not s then self:Hide(); return end
    Apply(s[2], elapsed / s[1])
end)

local last = 0
local function Impact(force, guid)
    local db = ImpactFramesDB
    if not force and not db.enabled then return end
    local now = GetTime()
    if not force and now - last < db.cooldown then return end
    last = now
    dbg("impact", force and "forced" or "combat", "mode", db.mode)
    power = db.intensity
    STEPS = (db.mode == "flash") and STEPS_FLASH or STEPS_TUNNEL
    ResolveOrigin(guid)
    prevMode = nil
    step, elapsed, total = 1, 0, 0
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
        if ImpactFramesDB.mode == "invert" then ImpactFramesDB.mode = "tunnel" end
        self:UnregisterEvent("ADDON_LOADED")
        self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
        return
    end

    local info = { CombatLogGetCurrentEventInfo() }
    local sub, src, dest = info[2], info[4], info[8]
    if src ~= UnitGUID("player") then return end
    local db = ImpactFramesDB

    if sub == "PARTY_KILL" then
        if db.kill then dbg("kill"); Impact(false, dest) end
        return
    end
    if not db.crit then return end

    local crit
    if sub == "SWING_DAMAGE" then
        crit = info[18]
    elseif sub == "SPELL_DAMAGE" or sub == "RANGE_DAMAGE" or sub == "SPELL_PERIODIC_DAMAGE" then
        crit = info[21]
    end
    if crit then dbg("crit", sub); Impact(false, dest) end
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
        if cmd == "" then print("|cffff4040ImpactFrames|r /impact test|on|off|mode flash/tunnel|debug|crit|kill|sound|intensity <0.2-1>|cd <sec>") end
    elseif cmd == "on" or cmd == "off" then
        db.enabled = (cmd == "on")
        print("|cffff4040ImpactFrames|r " .. (db.enabled and "ON" or "OFF"))
    elseif cmd == "crit" or cmd == "kill" or cmd == "sound" or cmd == "debug" then
        flip(cmd)
    elseif cmd == "mode" then
        if arg == "flash" or arg == "tunnel" then db.mode = arg end
        print("|cffff4040ImpactFrames|r mode: " .. db.mode .. " (flash|tunnel)")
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

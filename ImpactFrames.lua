local ADDON = ...

local defaults = {
    enabled = true,
    crit = true,
    petCrits = true, -- count crits that may come from your pet (can't tell them apart, see UNIT_COMBAT handler)
    kill = true,
    sfx = true,      -- anime hit / kill sound
    intensity = 1.0, -- 0.2 .. 1.0, scales flash alpha
    cooldown = 0.6,  -- min seconds between impacts
    mode = "tunnel", -- impact shape, one of STYLES below
    sfxStyle = "boom", -- sound style, one of SFX below
    grain = 0.7,     -- 0 .. 1, manga grain + halftone strength (tunnel mode)
    duration = 1.0,  -- 0.5 .. 2, multiplies how long the effect lasts
    nameplates = true, -- turn on enemy nameplates (the only way to know where the mob is on screen)
    minimap = true,  -- show the minimap button
    minimapAngle = 215,
    -- what "random" rotates through, chosen in the menu (Choose rotation)
    shapePool = { tunnel = true, burst = true, slash = true, shockwave = true },
    sfxPool = { boom = true, katana = true, punch = true, taiko = true, thunder = true },
}

local SHAPES = { "tunnel", "burst", "slash", "shockwave", "flash", "meme" }
local SOUNDS = { "boom", "katana", "punch", "taiko", "thunder", "onichan", "yamete", "nani", "baka", "senpai", "airhorn" }
local STYLES, SFX = {}, {} -- what the menu cycles through: every entry plus the pick-one-for-me options
for _, v in ipairs(SHAPES) do STYLES[#STYLES + 1] = v end
for _, v in ipairs(SOUNDS) do SFX[#SFX + 1] = v end
STYLES[#STYLES + 1] = "random" -- picks from the rotation (db.shapePool)
SFX[#SFX + 1] = "anime"        -- a random voice line or the airhorn
SFX[#SFX + 1] = "random"       -- picks from the rotation (db.sfxPool)
local ANIME_SFX = { "onichan", "yamete", "nani", "baka", "senpai", "airhorn" }

-- random pick among the entries of `list` that are switched on in `pool`; nil if none is
local function pick(list, pool)
    local n = 0
    for _, v in ipairs(list) do if pool[v] then n = n + 1 end end
    if n == 0 then return nil end
    local k = math.random(n)
    for _, v in ipairs(list) do
        if pool[v] then
            k = k - 1
            if k == 0 then return v end
        end
    end
end

local function copyVal(v) -- pools are flat tables, and defaults must never be shared with the saved settings
    if type(v) ~= "table" then return v end
    local c = {}
    for k, x in pairs(v) do c[k] = x end
    return c
end

local function has(list, v)
    for _, x in ipairs(list) do if x == v then return true end end
end

local function cycle(list, cur)
    for i, v in ipairs(list) do if v == cur then return list[i % #list + 1] end end
    return list[1]
end

local function dbg(...)
    if ImpactFramesDB and ImpactFramesDB.debug then
        print("|cffff4040IF-debug|r", ...)
    end
end

local LINES = 56
local STREAK = "Interface\\AddOns\\ImpactFrames\\Streak"
local SLICE = "Interface\\AddOns\\ImpactFrames\\Slice"
local STEPS_FLASH = {
    -- { duration, mode, relayout }
    { 0.045, "white" },
    { 0.060, "lines" },
    { 0.045, "white" },
    { 0.090, "fade" },
}
local STEPS_TUNNEL = {
    { 0.025, "white" },
    { 0.040, "invA", true }, -- dark bg, white lines
    { 0.040, "invB" },       -- same lines, negative
    { 0.040, "invA", true }, -- new lines
    { 0.070, "fade" },
}
local STEPS_MEME = {
    { 0.030, "white" },
    { 0.160, "memeA" },
    { 0.160, "memeB" },
    { 0.140, "memeC" },
    { 0.130, "memeX" }, -- fade out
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

-- manga texture: film grain (two variants, swapped to flicker) + screentone dots
local ART = "Interface\\AddOns\\ImpactFrames\\"
local grain = frame:CreateTexture(nil, "OVERLAY", nil, 2)
grain:SetAllPoints()
local tone = frame:CreateTexture(nil, "OVERLAY", nil, 1)
tone:SetAllPoints()
pcall(function()
    tone:SetTexture(ART .. "Halftone", "REPEAT", "REPEAT")
    tone:SetHorizTile(true); tone:SetVertTile(true)
end)
local grainIdx = 1
local function SetGrain(i)
    grainIdx = i
    pcall(function()
        grain:SetTexture(ART .. "Grain" .. i, "REPEAT", "REPEAT")
        grain:SetHorizTile(true); grain:SetVertTile(true)
    end)
end
SetGrain(1)
local function ShowGrain(c, a)
    grain:SetVertexColor(c, c, c, 1); tone:SetVertexColor(c, c, c, 1)
    grain:SetAlpha(a * 0.9); tone:SetAlpha(a * 0.3)
end

local function SetLineColor(c)
    for _, t in ipairs(lines) do t:SetVertexColor(c, c, c, 1) end
end

-- Nameplates are measure-restricted (GetCenter errors), but they can still be
-- anchored to. Lines hang off this invisible frame, which follows the plate.
local originFrame = CreateFrame("Frame", nil, frame)
originFrame:SetSize(1, 1)
originFrame:SetPoint("CENTER", UIParent, "CENTER")

-- expanding shockwave ring (burst / shockwave styles)
local ring = frame:CreateTexture(nil, "OVERLAY", nil, 0)
ring:SetTexture(ART .. "Ring")
ring:SetPoint("CENTER", originFrame, "CENTER")
ring:Hide()

-- jagged comic starburst (burst style), two variants swapped to flicker
local burst = frame:CreateTexture(nil, "OVERLAY", nil, 0)
burst:SetPoint("CENTER", originFrame, "CENTER")
burst:Hide()
local burstIdx

-- meme style: a few deep-fried images pop up over the screen, shake, and fade. Everything is pooled,
-- the per-frame work is only SetPoint/SetSize on at most MEME_SLOTS textures.
local MEMES, MEME_SLOTS = 10, 5
local memePath = {}
for i = 1, MEMES do memePath[i] = ART .. "Meme" .. i end
local memeOrder = {}
for i = 1, MEMES do memeOrder[i] = i end
local memeTex, slots = {}, {}
for i = 1, MEME_SLOTS do
    local t = frame:CreateTexture(nil, "OVERLAY", nil, 3)
    t:Hide()
    memeTex[i] = t
    slots[i] = { x = 0, y = 0, size = 1 }
end
local memeCount = 0
local tint = frame:CreateTexture(nil, "BACKGROUND", nil, 1) -- colour flash behind the images
tint:SetAllPoints()
tint:SetColorTexture(1, 0, 0, 1)
tint:SetAlpha(0)
local TINTS = { { 1, 0.1, 0.1 }, { 1, 0.9, 0.1 }, { 0.1, 1, 1 }, { 1, 0.1, 1 }, { 0.2, 1, 0.2 } }

local function HideMemes()
    for i = 1, MEME_SLOTS do memeTex[i]:Hide() end
    tint:SetAlpha(0)
end

local function LayoutMemes()
    local W, H = UIParent:GetSize()
    memeCount = 3 + math.random(3) - 1 -- 3..5 images
    for i = 1, memeCount do
        local j = math.random(i, MEMES) -- distinct images: partial shuffle
        memeOrder[i], memeOrder[j] = memeOrder[j], memeOrder[i]
        local s, t = slots[i], memeTex[i]
        if i == 1 then -- the big one stays near the middle
            s.size = H * (0.4 + math.random() * 0.15)
            s.x, s.y = W * (0.36 + math.random() * 0.28), H * (0.36 + math.random() * 0.28)
        else
            s.size = H * (0.2 + math.random() * 0.22)
            s.x, s.y = W * (0.1 + math.random() * 0.8), H * (0.12 + math.random() * 0.76)
        end
        t:SetTexture(memePath[memeOrder[i]])
        t:SetRotation(math.rad((math.random() - 0.5) * 50))
        if math.random() < 0.3 then t:SetTexCoord(1, 0, 0, 1) else t:SetTexCoord(0, 1, 0, 1) end
    end
    for i = memeCount + 1, MEME_SLOTS do memeTex[i]:Hide() end
end

local function PlaceMemes(upTo, scale, shake, alpha)
    for i = 1, memeCount do
        local t, s = memeTex[i], slots[i]
        if i <= upTo then
            t:ClearAllPoints()
            t:SetPoint("CENTER", frame, "BOTTOMLEFT",
                s.x + (math.random() - 0.5) * shake, s.y + (math.random() - 0.5) * shake)
            t:SetSize(s.size * scale, s.size * scale)
            t:SetAlpha(alpha)
            t:Show()
        else
            t:Hide()
        end
    end
end

local style = "tunnel" -- resolved per impact (random picks one)

local function ResolveOrigin(guid)
    local H = UIParent:GetHeight()
    local plate
    if C_NamePlate and C_NamePlate.GetNamePlates then
        pcall(function()
            if guid then
                for _, p in ipairs(C_NamePlate.GetNamePlates()) do
                    local u = p.unitToken or p.namePlateUnitToken or (p.UnitFrame and p.UnitFrame.unit)
                    if u and UnitGUID(u) == guid then plate = p; break end
                end
            end
            if not plate and UnitExists("target") then
                plate = C_NamePlate.GetNamePlateForUnit("target")
            end
        end)
    end
    if ImpactFramesDB.debug then
        dbg("nameplate found:", plate and plate:GetName() or "NO", "| target:", UnitExists("target") and "yes" or "NO",
            "| nameplateShowEnemies =", tostring(GetCVar("nameplateShowEnemies")))
    end
    originFrame:ClearAllPoints()
    -- plate floats above the head, so drop the origin down onto the body
    local ok = plate and pcall(originFrame.SetPoint, originFrame, "CENTER", plate, "CENTER", 0, -H * 0.06)
    if ok then
        dbg("origin nameplate", plate:GetName())
    else
        originFrame:ClearAllPoints()
        originFrame:SetPoint("CENTER", UIParent, "CENTER")
        dbg("origin screen center (no nameplate; enable enemy nameplates with V)")
    end
end

-- line tables are pooled: building 56 fresh tables per impact is pure garbage-collector load
local pool = {}
local function G(i, angle, inner, length, thick, slash, offset, shift, sweep)
    local g = pool[i]
    if not g then g = {}; pool[i] = g end
    g.angle, g.inner, g.length, g.thick = angle, inner, length, thick
    g.slash, g.offset, g.shift, g.sweep = slash, offset, shift, sweep
    geo[i] = g
end

local function LayoutLines()
    local W, H = UIParent:GetSize()
    local reach = math.sqrt(W * W + H * H) -- origin can be anywhere on screen
    wipe(geo)
    if style == "burst" then
        -- thin lines starting outside the starburst texture
        local n = 40
        for i = 1, n do
            G(i, (i / n) * 2 * math.pi + (math.random() - 0.5) * 0.2,
                H * (0.3 + math.random() * 0.25),
                reach * (0.35 + math.random() * 0.45),
                6 + math.random() * 16)
        end
    elseif style == "slash" then
        local sgn = math.random(2) == 1 and 1 or -1
        local theta = math.rad(sgn * (18 + math.random() * 22))
        -- main cut always passes through the target; sometimes a second cut crosses it (X)
        G(1, theta, 0, reach * 1.25, 72, true, 0, 0, 0)
        if math.random() < 0.5 then
            G(2, -theta * 0.85, 0, reach * 0.95, 44, true, 0, 0, 0)
        end
        local spacing = H * 0.085
        for k = -8, 8 do
            if k ~= 0 then
                G(#geo + 1, theta, 0, reach * (0.55 + math.random() * 0.55), 4 + math.random() * 9, true,
                    k * spacing + (math.random() - 0.5) * spacing * 0.8,
                    (math.random() - 0.5) * reach * 0.2, 0.25)
            end
        end
    elseif style == "shockwave" then
        -- fewer, longer lines; the ring does the work
        local n = 32
        for i = 1, n do
            local inner = H * 0.13 * (0.8 + math.random() * 0.6)
            G(i, (i / n) * 2 * math.pi + (math.random() - 0.5) * 0.1, inner,
                (reach - inner) * (0.25 + math.random() * 0.4), 4 + math.random() * 10)
        end
    else -- tunnel
        for i = 1, LINES do
            local inner = H * 0.11 * (0.7 + math.random() * 0.7) -- leave a clear spot around the mob
            G(i, (i / LINES) * 2 * math.pi + (math.random() - 0.5) * 0.12, inner,
                (reach - inner) * (0.45 + math.random() * 0.6), 5 + math.random() * 20)
        end
    end
end

local function PlaceLines(zoom)
    for i, t in ipairs(lines) do
        local g = geo[i]
        if not g then
            t:Hide()
        else
            t:Show()
            t:ClearAllPoints()
            local kind = g.slash and "slice" or "streak"
            if t.kind ~= kind then
                t:SetTexture(g.slash and SLICE or STREAK)
                t.kind = kind
            end
            if g.slash then
                local dx, dy = math.cos(g.angle), math.sin(g.angle)
                local sh = g.shift + (zoom - 1) * g.length * g.sweep -- parallel streaks sweep, the main cuts stay put
                t:SetSize(g.length, g.thick)
                t:SetPoint("CENTER", originFrame, "CENTER", -dy * g.offset + dx * sh, dx * g.offset + dy * sh)
            else
                local mid = (g.inner + g.length / 2) * zoom
                t:SetSize(g.length * zoom, g.thick)
                t:SetPoint("CENTER", originFrame, "CENTER", math.cos(g.angle) * mid, math.sin(g.angle) * mid)
            end
            t:SetRotation(g.angle)
        end
    end
end

local step, elapsed, total, power, dur = 0, 0, 0, 1, 1
local prevMode

local function ShowRing(c, a, fading)
    if style == "burst" then
        ring:Hide()
        if fading then burst:Hide(); return end -- a half-transparent star looks ghostly, drop it
        if burstIdx ~= grainIdx then
            burstIdx = grainIdx
            burst:SetTexture(ART .. "Burst" .. grainIdx)
            burst:SetRotation(math.random() * 2 * math.pi)
        end
        local size = UIParent:GetHeight() * (0.45 + 0.75 * math.min(1, total / (0.14 * dur)))
        burst:SetSize(size, size)
        burst:SetVertexColor(c, c, c, 1)
        burst:SetAlpha(a)
        burst:Show()
        return
    end
    burst:Hide()
    if style ~= "shockwave" then ring:Hide(); return end
    local size = UIParent:GetHeight() * (0.12 + 0.95 * math.min(1, total / (0.2 * dur)))
    ring:SetSize(size, size)
    ring:SetVertexColor(c, c, c, 1)
    ring:SetAlpha(a)
    ring:Show()
end

local function Apply(mode, progress)
    local p = power
    local changed = mode ~= prevMode
    prevMode = mode
    local zoom = 1 + 0.4 * math.min(1, total / (0.22 * dur))
    local g = ImpactFramesDB.grain * p
    if mode == "white" then
        black:SetAlpha(1); white:SetAlpha(p)
        ShowGrain(0, 0); ring:Hide(); burst:Hide()
        for _, t in ipairs(lines) do t:SetAlpha(0) end
    elseif mode == "lines" then
        ShowGrain(0, 0)
        black:SetAlpha(0.35 + 0.65 * p); white:SetAlpha(0)
        if changed then SetLineColor(1); LayoutLines() end
        PlaceLines(1)
        for _, t in ipairs(lines) do t:SetAlpha(p) end
    elseif mode == "invA" or mode == "invB" then
        local dark = (mode == "invA")
        local bg = 0.5 + 0.4 * p -- keep the mob faintly visible through the middle
        black:SetAlpha(dark and bg or 0); white:SetAlpha(dark and 0 or bg)
        ShowGrain(dark and 1 or 0, g)
        ShowRing(dark and 1 or 0, p * 0.9)
        if changed then
            SetLineColor(dark and 1 or 0)
            for _, t in ipairs(lines) do t:SetAlpha(p) end
        end
        PlaceLines(zoom)
    elseif mode == "memeA" or mode == "memeB" or mode == "memeC" or mode == "memeX" then
        white:SetAlpha(0)
        if changed then
            ring:Hide(); burst:Hide()
            for _, t in ipairs(lines) do t:SetAlpha(0) end
            if mode == "memeA" then LayoutMemes() end
            local c = TINTS[math.random(#TINTS)] -- new colour flash every step
            tint:SetColorTexture(c[1], c[2], c[3], 1)
        end
        ShowGrain(1, g * 0.5)
        local k = 1 - progress
        if mode == "memeA" then -- pop in: starts oversized and settles, two images
            black:SetAlpha(0.5 * p); tint:SetAlpha(0.35 * p)
            PlaceMemes(2, (1.3 - 0.3 * math.min(1, progress * 3)) * (0.5 + 0.5 * p), 16, p)
        elseif mode == "memeB" then -- everything at once, shaking hard
            black:SetAlpha(0.4 * p); tint:SetAlpha(0.3 * p)
            PlaceMemes(memeCount, 1, 26, p)
        elseif mode == "memeC" then
            black:SetAlpha(0.25 * p); tint:SetAlpha(0.15 * p)
            PlaceMemes(memeCount, 1 + 0.06 * progress, 10, p)
        else -- memeX: fade out
            black:SetAlpha(0.2 * p * k); tint:SetAlpha(0.1 * p * k)
            ShowGrain(1, g * 0.5 * k)
            PlaceMemes(memeCount, 1 + 0.12 * progress, 5, p * k)
        end
    else -- fade
        if changed then SetLineColor(1) end
        black:SetAlpha(0); white:SetAlpha(0)
        local k = 1 - progress
        ShowGrain(1, STEPS == STEPS_TUNNEL and g * k * 0.6 or 0)
        ShowRing(1, p * 0.9 * k, true)
        for _, t in ipairs(lines) do t:SetAlpha(0.9 * p * k) end
        PlaceLines(zoom)
    end
end

frame:SetScript("OnUpdate", function(self, dt)
    elapsed = elapsed + dt
    total = total + dt
    local s = STEPS[step]
    while s and elapsed >= s[1] * dur do
        elapsed = elapsed - s[1] * dur
        step = step + 1
        s = STEPS[step]
        if s and s[3] then LayoutLines(); SetGrain(grainIdx == 1 and 2 or 1) end
    end
    if not s then self:Hide(); ShowGrain(0, 0); ring:Hide(); burst:Hide(); HideMemes(); return end
    Apply(s[2], elapsed / (s[1] * dur))
end)

local function PlaySfx(kind, only) -- `only` previews one specific sound (rotation menu)
    local name = only or ImpactFramesDB.sfxStyle
    if name == "anime" then
        name = ANIME_SFX[math.random(#ANIME_SFX)]
    elseif name == "random" or not has(SFX, name) then
        name = pick(SOUNDS, ImpactFramesDB.sfxPool) or "boom"
    end
    local file = ART .. name:gsub("^%l", string.upper) .. (kind == "kill" and "_Kill" or "_Hit") .. ".ogg"
    local ok, err = pcall(PlaySoundFile, file, "Master")
    if not ok then dbg("sound failed", tostring(err)) end
end

local last = 0
local function Impact(force, guid, kind)
    local db = ImpactFramesDB
    if not force and not db.enabled then return end
    local now = GetTime()
    if not force and now - last < db.cooldown then return end
    last = now
    dbg("impact", force and "forced" or "combat", "mode", db.mode)
    power = db.intensity
    dur = db.duration * (kind == "kill" and 1.3 or 1) -- kills linger a bit longer
    style = db.mode
    if style == "random" or not has(STYLES, style) then style = pick(SHAPES, db.shapePool) or "tunnel" end
    STEPS = (style == "flash") and STEPS_FLASH or (style == "meme") and STEPS_MEME or STEPS_TUNNEL
    HideMemes()
    ResolveOrigin(guid)
    prevMode = nil
    step, elapsed, total = 1, 0, 0
    Apply(STEPS[1][2], 0)
    frame:Show()
    if db.sfx then PlaySfx(kind) end
end

-- Textures are only read from disk the first time they are drawn, which shows up as a stutter on
-- the first impact (the starbursts are 1 MB each). Draw them once, nearly invisible, after login.
local function Preload()
    local pf = CreateFrame("Frame", nil, UIParent)
    pf:SetFrameStrata("BACKGROUND")
    pf:SetSize(4, 4)
    pf:SetPoint("BOTTOMLEFT")
    pf:SetAlpha(0.01)
    for _, f in ipairs({ "Streak", "Slice", "Ring", "Burst1", "Burst2", "Grain1", "Grain2", "Halftone", "Icon",
        "Meme1", "Meme2", "Meme3", "Meme4", "Meme5", "Meme6", "Meme7", "Meme8", "Meme9", "Meme10" }) do
        local t = pf:CreateTexture(nil, "ARTWORK")
        t:SetSize(4, 4)
        t:SetPoint("BOTTOMLEFT")
        t:SetTexture(ART .. f)
    end
    C_Timer.After(1.5, function() pf:Hide() end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
local lastKill = 0
local lastCast = 0 -- last time the player finished a cast (used to tell own crits from pet crits)
local killPending = false

local function IsCrit(action, flag) return action == "WOUND" and flag == "CRITICAL" end

local function CheckKill()
    killPending = false
    local ok, dead = pcall(UnitIsDead, "target")
    if ok and dead == true and GetTime() - lastKill > 2 then
        lastKill = GetTime()
        dbg("kill")
        Impact(false, nil, "kill")
    end
end
local InitMinimap, ToggleMenu -- defined below
ev:SetScript("OnEvent", function(self, event, unit, action, flag)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        lastCast = GetTime()
        return
    end
    if event == "ADDON_LOADED" then
        if unit ~= ADDON then return end
        ImpactFramesDB = ImpactFramesDB or {}
        for k, v in pairs(defaults) do
            if ImpactFramesDB[k] == nil then ImpactFramesDB[k] = copyVal(v) end
        end
        if ImpactFramesDB.mode == "invert" then ImpactFramesDB.mode = "tunnel" end
        self:UnregisterEvent("ADDON_LOADED")
        -- The combat log is forbidden to addons on this client, so watch the
        -- target's UNIT_COMBAT instead (crit flag) and check for death after.
        local ok, err = pcall(self.RegisterUnitEvent, self, "UNIT_COMBAT", "target")
        print("|cffff4040ImpactFrames|r UNIT_COMBAT " .. (ok and "registered" or ("FAILED: " .. tostring(err))))
        pcall(self.RegisterUnitEvent, self, "UNIT_SPELLCAST_SUCCEEDED", "player")
        if ImpactFramesDB.nameplates then pcall(SetCVar, "nameplateShowEnemies", 1) end
        InitMinimap()
        C_Timer.After(3, Preload)
        return
    end

    -- event == "UNIT_COMBAT": unit, action, flag, amount, school
    -- This fires on every hit on the target, so keep it allocation-free (no closures, no strings).
    local db = ImpactFramesDB
    if not db.enabled then return end
    if db.debug then
        dbg("UNIT_COMBAT", select(2, pcall(tostring, action)), select(2, pcall(tostring, flag)))
    end

    local okc, crit = pcall(IsCrit, action, flag)
    if db.crit and okc and crit then
        -- with a pet out and pet crits disabled, only count crits right after one of our own casts
        local petOut = UnitExists("pet")
        if not db.petCrits and petOut and GetTime() - lastCast > 0.5 then
            dbg("crit ignored (pet out, no recent own cast)")
        else
            dbg("crit")
            Impact(false, nil, "hit")
        end
    end
    if db.kill and not killPending then
        killPending = true -- one timer at a time, however many hits land in the meantime
        C_Timer.After(0.05, CheckKill)
    end
end)

-- Minimap button: drag around the edge, left = menu, right = test
local miniBtn
local function PlaceMinimap()
    if not miniBtn then return end
    local db = ImpactFramesDB
    miniBtn:SetShown(db.minimap and true or false)
    local a = math.rad(db.minimapAngle)
    local radius = Minimap:GetWidth() / 2 + 6
    miniBtn:ClearAllPoints()
    miniBtn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * radius, math.sin(a) * radius)
end

InitMinimap = function()
    miniBtn = CreateFrame("Button", "ImpactFramesMinimapButton", Minimap)
    miniBtn:SetSize(31, 31)
    miniBtn:SetFrameStrata("MEDIUM")
    miniBtn:SetFrameLevel(8)
    miniBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    miniBtn:RegisterForDrag("LeftButton")
    local icon = miniBtn:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture(ART .. "Icon")
    local hl = miniBtn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture(ART .. "Icon")
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.4)

    miniBtn:SetScript("OnClick", function(_, button)
        if button == "RightButton" then Impact(true) else ToggleMenu() end
    end)
    miniBtn:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local s = Minimap:GetEffectiveScale()
            local cx, cy = GetCursorPosition()
            ImpactFramesDB.minimapAngle = math.deg(math.atan2(cy / s - my, cx / s - mx))
            PlaceMinimap()
        end)
    end)
    miniBtn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    miniBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Impact Frames")
        GameTooltip:AddLine("Left-click: options", 1, 1, 1)
        GameTooltip:AddLine("Right-click: test", 1, 1, 1)
        GameTooltip:AddLine("Drag: move", 1, 1, 1)
        GameTooltip:Show()
    end)
    miniBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    PlaceMinimap()
end

-- Options menu (template-free so it survives UI template changes)
local menu
local ACCENT = { 1, 0.25, 0.25 }

local function BuildMenu()
    local db = ImpactFramesDB
    local m = CreateFrame("Frame", "ImpactFramesMenu", UIParent)
    m:SetSize(320, 590)
    m:SetPoint("CENTER")
    m:SetFrameStrata("DIALOG")
    m:SetMovable(true); m:EnableMouse(true); m:SetClampedToScreen(true)
    m:RegisterForDrag("LeftButton")
    m:SetScript("OnDragStart", m.StartMoving)
    m:SetScript("OnDragStop", m.StopMovingOrSizing)
    tinsert(UISpecialFrames, "ImpactFramesMenu")

    local bg = m:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.06, 0.06, 0.08, 0.95)
    local bar = m:CreateTexture(nil, "BORDER"); bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(3)
    bar:SetColorTexture(unpack(ACCENT))
    local title = m:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 20, -14); title:SetText("Impact Frames")

    local x = CreateFrame("Button", nil, m); x:SetSize(24, 24); x:SetPoint("TOPRIGHT", -6, -8)
    local xt = x:CreateFontString(nil, "OVERLAY", "GameFontNormal"); xt:SetPoint("CENTER"); xt:SetText("X")
    x:SetScript("OnClick", function() m:Hide() end)

    local controls, y = {}, -46

    local function Check(label, key, after)
        local b = CreateFrame("Button", nil, m); b:SetSize(280, 22); b:SetPoint("TOPLEFT", 20, y)
        local box = b:CreateTexture(nil, "ARTWORK"); box:SetSize(16, 16); box:SetPoint("LEFT"); box:SetColorTexture(0.25, 0.25, 0.3, 1)
        local tick = b:CreateTexture(nil, "OVERLAY"); tick:SetSize(10, 10); tick:SetPoint("CENTER", box); tick:SetColorTexture(unpack(ACCENT))
        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); fs:SetPoint("LEFT", box, "RIGHT", 8, 0); fs:SetText(label)
        b.refresh = function() tick:SetShown(db[key] and true or false) end
        b:SetScript("OnClick", function()
            db[key] = not db[key]; b.refresh()
            if after then after() end
        end)
        b.refresh(); controls[#controls + 1] = b
        y = y - 26
    end

    local function Slider(label, key, lo, hi, stepSize)
        local fs = m:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); fs:SetPoint("TOPLEFT", 20, y)
        local s = CreateFrame("Slider", nil, m); s:SetSize(280, 16); s:SetPoint("TOPLEFT", 20, y - 20)
        s:SetOrientation("HORIZONTAL"); s:SetMinMaxValues(lo, hi); s:SetValueStep(stepSize)
        pcall(s.SetObeyStepOnDrag, s, true)
        local rail = s:CreateTexture(nil, "BACKGROUND"); rail:SetPoint("LEFT"); rail:SetPoint("RIGHT"); rail:SetHeight(4)
        rail:SetColorTexture(0.25, 0.25, 0.3, 1)
        local thumb = s:CreateTexture(nil, "OVERLAY"); thumb:SetSize(10, 16); thumb:SetColorTexture(unpack(ACCENT))
        s:SetThumbTexture(thumb)
        local function text(v) fs:SetText(("%s: %.2f"):format(label, v)) end
        s:SetValue(db[key]); text(db[key])
        s:SetScript("OnValueChanged", function(_, v)
            v = math.floor(v / stepSize + 0.5) * stepSize
            db[key] = v; text(v)
        end)
        s.refresh = function() s:SetValue(db[key]); text(db[key]) end
        controls[#controls + 1] = s
        y = y - 46
    end

    local function Button(label, anchorX, w, onClick)
        local b = CreateFrame("Button", nil, m); b:SetSize(w, 26); b:SetPoint("TOPLEFT", anchorX, y)
        local t = b:CreateTexture(nil, "BACKGROUND"); t:SetAllPoints(); t:SetColorTexture(0.2, 0.2, 0.26, 1)
        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); fs:SetPoint("CENTER"); fs:SetText(label)
        b.label = fs
        b:SetScript("OnEnter", function() t:SetColorTexture(0.3, 0.3, 0.38, 1) end)
        b:SetScript("OnLeave", function() t:SetColorTexture(0.2, 0.2, 0.26, 1) end)
        b:SetScript("OnClick", onClick)
        return b
    end

    Check("Enabled", "enabled")
    Check("Impact on crits", "crit")
    Check("Count pet crits", "petCrits")
    Check("Impact on kills", "kill")
    Check("Anime sound", "sfx")
    Check("Debug messages in chat", "debug")
    Check("Enemy nameplates on (aims the tunnel)", "nameplates", function()
        if db.nameplates then pcall(SetCVar, "nameplateShowEnemies", 1) end
    end)
    Check("Show minimap button", "minimap", PlaceMinimap)
    Slider("Intensity", "intensity", 0.2, 1, 0.05)
    Slider("Duration (x)", "duration", 0.5, 2, 0.05)
    Slider("Manga grain", "grain", 0, 1, 0.05)
    Slider("Cooldown (s)", "cooldown", 0, 30, 0.5)

    local modeBtn, sfxBtn
    local function modeText()
        modeBtn.label:SetText("Shape: " .. db.mode)
        sfxBtn.label:SetText("Sound: " .. db.sfxStyle)
    end
    modeBtn = Button("", 20, 140, function() db.mode = cycle(STYLES, db.mode); modeText() end)
    sfxBtn = Button("", 168, 132, function()
        db.sfxStyle = cycle(SFX, db.sfxStyle); modeText()
        PlaySfx("hit") -- preview
    end)
    modeText()
    controls[#controls + 1] = { refresh = modeText }
    y = y - 34

    Button("Test", 20, 140, function()
        m:Hide()
        C_Timer.After(0.15, function() Impact(true) end)
        C_Timer.After(1.0, function() m:Show() end)
    end)
    Button("Reset", 168, 132, function()
        for k, v in pairs(defaults) do db[k] = copyVal(v) end
        for _, c in ipairs(controls) do c.refresh() end
        PlaceMinimap()
    end)
    y = y - 34

    -- Rotation window: which shapes / sounds "random" may pick. Opens to the right of this menu.
    local rot
    local function BuildRotation()
        local r = CreateFrame("Frame", "ImpactFramesRotation", UIParent)
        local rows = math.max(#SHAPES, #SOUNDS)
        r:SetSize(340, 96 + rows * 24)
        r:SetPoint("TOPLEFT", m, "TOPRIGHT", 8, 0)
        r:SetFrameStrata("DIALOG"); r:EnableMouse(true)
        local rbg = r:CreateTexture(nil, "BACKGROUND"); rbg:SetAllPoints(); rbg:SetColorTexture(0.06, 0.06, 0.08, 0.95)
        local rbar = r:CreateTexture(nil, "BORDER"); rbar:SetPoint("TOPLEFT"); rbar:SetPoint("TOPRIGHT"); rbar:SetHeight(3)
        rbar:SetColorTexture(unpack(ACCENT))
        local rt = r:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); rt:SetPoint("TOPLEFT", 20, -14)
        rt:SetText("Random rotation")
        local hint = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); hint:SetPoint("TOPLEFT", 20, -40)
        hint:SetWidth(300); hint:SetJustifyH("LEFT")
        hint:SetText("Tick what \"random\" may pick (Shape / Sound set to random). Ticking a sound plays it.")
        local refreshers = {}
        local function Column(list, poolKey, x0, header, onTick)
            local h = r:CreateFontString(nil, "OVERLAY", "GameFontNormal"); h:SetPoint("TOPLEFT", x0, -72); h:SetText(header)
            for i, name in ipairs(list) do
                local b = CreateFrame("Button", nil, r); b:SetSize(150, 22); b:SetPoint("TOPLEFT", x0, -72 - i * 24)
                local box = b:CreateTexture(nil, "ARTWORK"); box:SetSize(16, 16); box:SetPoint("LEFT"); box:SetColorTexture(0.25, 0.25, 0.3, 1)
                local tick = b:CreateTexture(nil, "OVERLAY"); tick:SetSize(10, 10); tick:SetPoint("CENTER", box); tick:SetColorTexture(unpack(ACCENT))
                local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); fs:SetPoint("LEFT", box, "RIGHT", 8, 0)
                fs:SetText(name)
                local function refresh() tick:SetShown(db[poolKey][name] and true or false) end
                b:SetScript("OnClick", function()
                    db[poolKey][name] = not db[poolKey][name] or nil
                    refresh()
                    if db[poolKey][name] and onTick then onTick(name) end
                end)
                refresh(); refreshers[#refreshers + 1] = refresh
            end
        end
        Column(SHAPES, "shapePool", 20, "Shapes", nil)
        Column(SOUNDS, "sfxPool", 180, "Sounds", function(name) PlaySfx("hit", name) end)
        local rx = CreateFrame("Button", nil, r); rx:SetSize(24, 24); rx:SetPoint("TOPRIGHT", -6, -8)
        local rxt = rx:CreateFontString(nil, "OVERLAY", "GameFontNormal"); rxt:SetPoint("CENTER"); rxt:SetText("X")
        rx:SetScript("OnClick", function() r:Hide() end)
        r.refresh = function() for _, f in ipairs(refreshers) do f() end end
        controls[#controls + 1] = { refresh = r.refresh }
        r:Hide()
        return r
    end
    Button("Choose rotation...", 20, 280, function()
        if not rot then rot = BuildRotation() end
        rot:SetShown(not rot:IsShown())
    end)
    m:SetScript("OnHide", function() if rot then rot:Hide() end end)

    m:Hide()
    return m
end

ToggleMenu = function()
    if not menu then menu = BuildMenu() end
    if menu:IsShown() then menu:Hide() else menu:Show() end
end

SLASH_IMPACTFRAMES1 = "/impact"
SlashCmdList.IMPACTFRAMES = function(msg)
    local db = ImpactFramesDB
    local cmd, arg = msg:match("^(%S*)%s*(%S*)")
    cmd = cmd:lower()
    local function flip(key)
        db[key] = not db[key]
        print("|cffff4040ImpactFrames|r " .. key .. ": " .. (db[key] and "ON" or "OFF"))
    end
    if cmd == "" or cmd == "menu" then
        ToggleMenu()
    elseif cmd == "test" then
        if arg ~= "" and has(STYLES, arg) then -- /impact test meme: try a shape without changing the setting
            local keep = db.mode
            db.mode = arg
            Impact(true)
            db.mode = keep
        else
            Impact(true)
        end
    elseif cmd == "pool" then
        -- /impact pool shapes tunnel,meme   /impact pool sounds onichan,yamete   (no list = show it)
        local which, list = msg:match("^%S+%s+(%S+)%s*(%S*)")
        local spec = ({ shapes = { "shapePool", SHAPES }, sounds = { "sfxPool", SOUNDS } })[which or ""]
        if not spec then
            print("|cffff4040ImpactFrames|r /impact pool shapes|sounds a,b,c  (the entries \"random\" may pick)")
        else
            if list ~= "" then
                local pool = {}
                for name in list:gmatch("[^,]+") do
                    if has(spec[2], name) then pool[name] = true end
                end
                db[spec[1]] = pool
            end
            local on = {}
            for _, v in ipairs(spec[2]) do if db[spec[1]][v] then on[#on + 1] = v end end
            print("|cffff4040ImpactFrames|r " .. which .. " rotation: " .. (#on > 0 and table.concat(on, ", ") or "(none, falls back to default)")
                .. "  | available: " .. table.concat(spec[2], ", "))
            if ImpactFramesRotation and ImpactFramesRotation.refresh then ImpactFramesRotation.refresh() end
        end
    elseif cmd == "help" then
        print("|cffff4040ImpactFrames|r /impact (menu)|test [shape]|on|off|mode <" .. table.concat(STYLES, "/") .. ">|sound <" .. table.concat(SFX, "/") .. ">|pool shapes/sounds a,b,c|debug|crit|kill|pets|intensity <0.2-1>|grain <0-1>|duration <0.5-2>|cd <sec>")
    elseif cmd == "grain" or cmd == "duration" then
        local n = tonumber(arg)
        if n then db[cmd] = cmd == "grain" and math.max(0, math.min(1, n)) or math.max(0.5, math.min(2, n)) end
        print("|cffff4040ImpactFrames|r " .. cmd .. ": " .. db[cmd])
    elseif cmd == "perf" then
        -- CPU/memory per addon. Needs "/console scriptProfile 1" + /reload. "/impact perf reset" restarts the count.
        local A = C_AddOns or {}
        local ok, err = pcall(function()
            if GetCVar("scriptProfile") ~= "1" then
                print("|cffff4040ImpactFrames|r profiling is off. Type: /console scriptProfile 1  then /reload, play a bit, then /impact perf")
                return
            end
            if arg == "reset" then
                ResetCPUUsage()
                print("|cffff4040ImpactFrames|r CPU counters reset, play a bit then /impact perf")
                return
            end
            local update = UpdateAddOnCPUUsage or A.UpdateAddOnCPUUsage
            local updateMem = UpdateAddOnMemoryUsage or A.UpdateAddOnMemoryUsage
            update(); if updateMem then updateMem() end
            local count = (A.GetNumAddOns or GetNumAddOns)()
            local info = A.GetAddOnInfo or GetAddOnInfo
            local cpu = A.GetAddOnCPUUsage or GetAddOnCPUUsage
            local mem = A.GetAddOnMemoryUsage or GetAddOnMemoryUsage
            local rows, total = {}, 0
            for i = 1, count do
                local name = info(i)
                local ms = cpu(i) or 0
                total = total + ms
                rows[#rows + 1] = { name = name, ms = ms, kb = mem and mem(i) or 0 }
            end
            table.sort(rows, function(a, b) return a.ms > b.ms end)
            print(("|cffff4040ImpactFrames|r CPU since reset: %.0f ms total"):format(total))
            for i = 1, math.min(8, #rows) do
                local r = rows[i]
                print(("  %d. %s  %.0f ms (%.0f%%)  %.0f KB"):format(i, r.name, r.ms, total > 0 and r.ms / total * 100 or 0, r.kb))
            end
            for i, r in ipairs(rows) do
                if r.name == ADDON then
                    print(("  ImpactFrames: #%d  %.1f ms (%.1f%%)  %.0f KB"):format(i, r.ms, total > 0 and r.ms / total * 100 or 0, r.kb))
                end
            end
        end)
        if not ok then print("|cffff4040ImpactFrames|r perf failed: " .. tostring(err)) end
    elseif cmd == "on" or cmd == "off" then
        db.enabled = (cmd == "on")
        print("|cffff4040ImpactFrames|r " .. (db.enabled and "ON" or "OFF"))
    elseif cmd == "sound" and arg ~= "" then
        if has(SFX, arg) then db.sfxStyle = arg end
        print("|cffff4040ImpactFrames|r sound style: " .. db.sfxStyle .. " (" .. table.concat(SFX, "|") .. ")")
        PlaySfx("hit")
    elseif cmd == "crit" or cmd == "kill" or cmd == "sound" or cmd == "debug" or cmd == "nameplates" or cmd == "pets" then
        flip(cmd == "sound" and "sfx" or cmd == "pets" and "petCrits" or cmd)
        if cmd == "nameplates" and db.nameplates then pcall(SetCVar, "nameplateShowEnemies", 1) end
    elseif cmd == "mode" then
        if has(STYLES, arg) then db.mode = arg end
        print("|cffff4040ImpactFrames|r mode: " .. db.mode .. " (" .. table.concat(STYLES, "|") .. ")")
    elseif cmd == "intensity" then
        local n = tonumber(arg)
        if n then db.intensity = math.max(0.2, math.min(1, n)) end
        print("|cffff4040ImpactFrames|r intensity: " .. db.intensity)
    elseif cmd == "cd" then
        local n = tonumber(arg)
        if n then db.cooldown = math.max(0, n) end
        print("|cffff4040ImpactFrames|r cooldown: " .. db.cooldown)
    end
end

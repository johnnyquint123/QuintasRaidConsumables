-- Quinta's Raid Consumables
-- Combat log in raids, for Warcraft Logs and your own statistics later: turned on when you
-- enter a raid, with Advanced Combat Logging (the site needs it, and it has to be on before
-- the log starts). It stays on for the whole raid night, also while you run back from the
-- graveyard, and goes off when you leave the raid group. A log you started yourself
-- (/combatlog) or another addon started is never turned off here.

local addonName, QPP = ...

local pending = false
local wasOn = false     -- the log was on when we last looked (this session)
local wasInRaid = false -- and we were in the raid then
local heldOff = false   -- you stopped the log yourself in the raid: not again until you leave it
local failSaid = false

local function InRaidInstance()
    local inside, kind = IsInInstance()
    return inside and kind == "raid"
end

local function GetVar(name)
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not get then return nil end
    local ok, value = pcall(get, name)
    return ok and value or nil
end

-- Advanced Combat Logging on; true if it's on now
local function AdvancedOn()
    if GetVar("advancedCombatLogging") == "1" then return true end
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    if set then pcall(set, "advancedCombatLogging", "1") end
    return GetVar("advancedCombatLogging") == "1"
end

local function Logging()
    if not LoggingCombat then return false end
    local ok, on = pcall(LoggingCombat)
    return ok and on and true or false
end

local function SetLogging(on)
    if not LoggingCombat then return false end
    pcall(LoggingCombat, on)
    return Logging() == on
end

function QPP:CheckCombatLog()
    if not self.db then return end
    if InCombatLockdown() then pending = true; return end
    pending = false
    local on, inRaid = Logging(), InRaidInstance()
    if wasOn and wasInRaid and inRaid and not on then heldOff = true end   -- you typed /combatlog in the raid to stop it
    wasOn, wasInRaid = on, inRaid
    if not on then self.db.combatLogByUs = nil end   -- off after logging out, or stopped by hand
    local byUs = self.db.combatLogByUs
    if not InRaidInstance() then heldOff = false end

    if self:ConsOption("combatLog") and InRaidInstance() and not heldOff then
        if on then
            AdvancedOn()   -- someone else started it: only make sure it's the advanced kind
            return
        end
        local advanced = AdvancedOn()
        if SetLogging(true) then
            self.db.combatLogByUs, wasOn = true, true
            self:Print(advanced and "Combat log on (with Advanced Combat Logging). It goes off when you leave the raid group."
                or "Combat log on, but Advanced Combat Logging couldn't be turned on: turn it on in Options > System > Network.")
        elseif not failSaid then
            failSaid = true
            self:Print("Couldn't turn the combat log on. Type /combatlog to start it yourself.")
        end
        return
    end

    -- ours, and the raid is over (or the setting was turned off): stop it
    if on and byUs and (not self:ConsOption("combatLog") or (not IsInRaid() and not InRaidInstance())) then
        if SetLogging(false) then
            self.db.combatLogByUs, wasOn = nil, false
            self:Print("Combat log off. The file is in your World of Warcraft _forever_ folder, under Logs.")
        end
    end
end

local queued = false
local function Queue(delay)
    if queued then return end
    queued = true
    C_Timer.After(delay or 2, function()   -- the instance info settles after a zone change
        queued = false
        QPP:CheckCombatLog()
    end)
end

local events = CreateFrame("Frame")
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED" }) do
    pcall(events.RegisterEvent, events, ev)
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if pending then Queue(0.5) end
        return
    end
    Queue(2)
end)

-- /qrc log: what the combat log is doing
QPP.commands.log = function()
    local function OnOff(v) return v and "|cff40ff40on|r" or "|cffff5050off|r" end
    QPP:Print(("Combat log %s, Advanced Combat Logging %s, turning it on in raids %s."):format(
        OnOff(Logging()), OnOff(GetVar("advancedCombatLogging") == "1"), OnOff(QPP:ConsOption("combatLog"))))
end

-- Quinta's Raid Consumables
-- Core: shared namespace, saved settings (and moving them over from Quinta's Paladin Pack once),
-- the /qrc command, small settings helpers, and the optional EllesmereUI look.

local addonName, QPP = ...

-- other addons (Quinta's Paladin Pack's home page) can open the window and settings through this
QuintasRaidConsumables = QuintasRaidConsumables or {}

function QPP:Print(...)
    print("|cff40c8ffQRC|r", ...)
end

---------------------------------------------------------------------------
-- /qrc: opens and closes the window. /qrc buffs, /qrc settings, /qrc check, /qrc help
---------------------------------------------------------------------------
QPP.commands = {}

SLASH_QUINTASRAIDCONSUMABLES1 = "/qrc"
SlashCmdList.QUINTASRAIDCONSUMABLES = function(msg)
    local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "" then
        if QPP.ToggleConsumablesWindow then QPP:ToggleConsumablesWindow() end
    elseif cmd == "settings" or cmd == "config" or cmd == "options" then
        QPP:OpenConsumableSettings()
    elseif QPP.commands[cmd] then
        QPP.commands[cmd](rest)
    else
        QPP:Print("/qrc opens and closes the window, /qrc buffs the buff bar (/qrc unlock to move it), /qrc settings the settings.")
    end
end

function QPP:OpenConsumableSettings()
    if InCombatLockdown() then QPP:Print("The settings panel can't open in combat."); return end
    if self.consCategory and Settings and Settings.OpenToCategory then
        pcall(Settings.OpenToCategory, self.consCategory:GetID())
    end
end

function QuintasRaidConsumables.Toggle() if QPP.ToggleConsumablesWindow then QPP:ToggleConsumablesWindow() end end
function QuintasRaidConsumables.Show() if QPP.ShowConsumablesWindow then QPP:ShowConsumablesWindow() end end
function QuintasRaidConsumables.OpenSettings() QPP:OpenConsumableSettings() end

---------------------------------------------------------------------------
-- Settings helpers for the settings page
---------------------------------------------------------------------------
local refreshers = {}

local function Header(parent, text)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetText(text)
    if QPP.LookActive and QPP:LookActive() then fs:SetTextColor(QPP:Accent()) end
    if QPP.WhenSkinned then QPP:WhenSkinned(function() fs:SetTextColor(QPP:Accent()) end) end
    return fs
end

-- width: wrap the label at this width (for the two-column pages)
local function Check(parent, label, get, set, width)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    local text = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    if width then
        text:SetWidth(width)
        text:SetJustifyH("LEFT")
    end
    text:SetText(label)
    cb:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
        self:SetChecked(get())
    end)
    refreshers[#refreshers + 1] = function() cb:SetChecked(get()) end
    return cb
end

-- Small - and + buttons at the ends of a slider: one step down or up each click
local function Steppers(holder, s, minV, maxV, step, get)
    local function Make(label, dir)
        local b = CreateFrame("Button", nil, holder, "UIPanelButtonTemplate")
        b:SetSize(20, 18)
        b:SetText(label)
        b:SetScript("OnClick", function()
            local v = s.last or get()
            s:SetValue(math.max(minV, math.min(maxV, v + dir * step)))
        end)
        return b
    end
    local minus, plus = Make("-", -1), Make("+", 1)
    minus:SetPoint("RIGHT", s, "LEFT", -2, 0)
    plus:SetPoint("LEFT", s, "RIGHT", 2, 0)
    holder.minus, holder.plus = minus, plus
end

-- A slider with its label above, - and + buttons at its ends; the mouse wheel steps it too. format(value) gives the text
-- shown (default: the number). Classic look: the old slider bar, the value in gold on the
-- right of the label, the ends under the bar. EllesmereUI's look: a thin grey bar.
local function Slider(parent, label, minV, maxV, step, get, set, format)
    local holder = CreateFrame("Frame", nil, parent)
    local text = holder:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    local s, value
    if QPP.ClassicActive and QPP:ClassicActive() and QPP.Classic then
        holder:SetSize(250, 48)
        text:SetPoint("TOPLEFT", 0, 0)
        value = holder:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        value:SetPoint("TOPRIGHT", 0, 0)
        s = QPP.Classic.NewSlider(holder, 206)
        s:SetPoint("TOPLEFT", 22, -18)
        local low = holder:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        low:SetPoint("TOPLEFT", s, "BOTTOMLEFT", 2, -1)
        low:SetText(format and format(minV) or tostring(minV))
        local high = holder:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        high:SetPoint("TOPRIGHT", s, "BOTTOMRIGHT", -2, -1)
        high:SetText(format and format(maxV) or tostring(maxV))
    else
        holder:SetSize(300, 38)
        text:SetPoint("TOPLEFT", 4, 0)
        s = CreateFrame("Slider", nil, holder)
        s:SetOrientation("HORIZONTAL")
        s:SetSize(200, 16)
        s:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 22, -6)
        local track = s:CreateTexture(nil, "BACKGROUND")
        track:SetPoint("LEFT")
        track:SetPoint("RIGHT")
        track:SetHeight(4)
        track:SetColorTexture(0.25, 0.25, 0.25, 0.9)
        s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
        local thumb = s:GetThumbTexture()
        if thumb then thumb:SetSize(32, 32) end
        value = holder:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        value:SetPoint("LEFT", s, "RIGHT", 32, 0)
    end
    text:SetText(label)
    Steppers(holder, s, minV, maxV, step, get)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouse(true)
    s:EnableMouseWheel(true)
    local function Show(v)
        value:SetText(format and format(v) or tostring(v))
    end
    s:SetScript("OnValueChanged", function(self, v)
        v = math.floor((v - minV) / step + 0.5) * step + minV
        Show(v)
        if not self.refreshing and v ~= self.last then
            self.last = v
            set(v)
        end
    end)
    s:SetScript("OnMouseWheel", function(self, delta)
        self:SetValue(math.max(minV, math.min(maxV, (self.last or get()) + delta * step)))
    end)
    local function Refresh()
        local v = get()
        s.refreshing, s.last = true, v
        s:SetValue(v)
        s.refreshing = false
        Show(v)
    end
    refreshers[#refreshers + 1] = Refresh
    -- A value set while the page was hidden can leave the handle drawn at the start of the bar
    -- until the value changes. So each time the slider comes on screen, once it has its size,
    -- it moves off its value and back (without saving anything) and shows the value again.
    s:HookScript("OnShow", function(self)
        C_Timer.After(0, function()
            if not self:IsVisible() then return end
            local v = get()
            self.refreshing = true
            self:SetValue(v == minV and maxV or minV)
            self.refreshing = false
            Refresh()
        end)
    end)
    holder.slider = s
    return holder
end

-- classic look: a metal box round a section, from its heading down to `last` (ClassicLook.lua).
-- Nothing in EllesmereUI's look.
local function Section(parent, heading, last, width, lastDx)
    if QPP.ClassicActive and QPP:ClassicActive() and QPP.Classic then
        return QPP.Classic.Section(parent, heading, last, width, lastDx)
    end
end

QPP.UI = {
    Header = Header,
    Check = Check,
    Slider = Slider,
    Section = Section,
    RefreshAll = function() for _, refresh in ipairs(refreshers) do refresh() end end,
}

---------------------------------------------------------------------------
-- EllesmereUI look (optional, on the settings page; off by default: the classic look in
-- ClassicLook.lua is the default)
-- EllesmereUI's "Blizzard Skins+" module paints other addons' windows and widgets through its
-- skinning API; without that module, its accent colour and UI font are still used.
-- Switching it takes a reload.
---------------------------------------------------------------------------
QPP.skinQueue = {}

function QPP:EUIInstalled()
    return type(EllesmereUI) == "table" and type(EllesmereUI.RegisterSkin) == "function" and not EUI_CLIENT_BLOCKED
end

function QPP:EUISkinModule()
    if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded("EllesmereUIBlizzardSkin") and true or false end
    return self:EUIInstalled() and EllesmereUI._DispatchSkinRegistration ~= nil
end

function QPP:WantsEUILook() return self.db ~= nil and self.db.euiLook == true end
function QPP:LookActive() return self:EUIInstalled() and self:WantsEUILook() end

function QPP:WhenSkinned(fn)
    if self.skin then
        local ok, err = pcall(fn, self.skin)
        if not ok then self.skinError = tostring(err) end
    else
        self.skinQueue[#self.skinQueue + 1] = fn
    end
end

-- the accent colour: EllesmereUI's while its look is on, otherwise the pack's pink
function QPP:Accent()
    if self.skin and self.skin.GetAccentColor then
        local ok, r, g, b = pcall(self.skin.GetAccentColor)
        if ok and r then return r, g, b end
    end
    if self:LookActive() then
        local c = EllesmereUI.ELLESMERE_GREEN
        if type(c) == "table" and c.r then return c.r, c.g, c.b end
    end
    return 0.96, 0.55, 0.73
end

-- Skin one of our frames and everything in it (by type and template); text gets the UI font.
-- frame.qppSkin = "close" / "tab" / "skip" / "skipTree"
local function Try(fn, ...) if fn then pcall(fn, ...) end end

local function SkinObject(S, obj)
    local mark = obj.qppSkin
    local kind = obj.GetObjectType and obj:GetObjectType()
    if mark == "close" then Try(S.CloseButton, obj)
    elseif mark == "tab" then Try(S.Tab, obj)
    elseif kind == "CheckButton" then Try(S.Checkbox, obj)
    elseif kind == "EditBox" then
        if obj.Left or obj.Middle then Try(S.EditBox, obj) end
    elseif kind == "DropdownButton" then Try(S.Dropdown, obj)
    elseif kind == "Button" then
        if obj.Left and obj.Middle and obj.Right then
            Try(S.Button, obj)
            Try(S.StateButtonLabel, obj)
        end
    elseif kind == "ScrollFrame" then
        if obj.ScrollBar then Try(S.ScrollBar, obj.ScrollBar) end
    end
end

local function Walk(S, frame, depth)
    if depth > 14 or frame.qppSkin == "skipTree" then return end
    if frame.qppSkin ~= "skip" then
        SkinObject(S, frame)
        for _, region in ipairs({ frame:GetRegions() }) do
            if region:GetObjectType() == "FontString" and region:GetFont() then Try(S.Font, region) end
        end
    end
    for _, child in ipairs({ frame:GetChildren() }) do Walk(S, child, depth + 1) end
end

function QPP:SkinTree(frame)
    if not frame then return end
    if self.ClassicActive and self:ClassicActive() then   -- the default look (ClassicLook.lua)
        if self.Classic then self.Classic.Tree(frame) end
        return
    end
    self:WhenSkinned(function(S) Walk(S, frame, 0) end)
end

local function RegisterLook()
    if QPP.lookRegistered or not QPP:EUIInstalled() or not QPP:WantsEUILook() then return end
    QPP.lookRegistered = true
    pcall(EllesmereUI.RegisterSkin, addonName, function(S)
        QPP.skin = S
        local queue = QPP.skinQueue
        QPP.skinQueue = {}
        for _, fn in ipairs(queue) do
            local ok, err = pcall(fn, S)
            if not ok then QPP.skinError = tostring(err) end
        end
    end)
end

---------------------------------------------------------------------------
-- Saved settings. The first time, your list and settings are copied over from
-- Quinta's Paladin Pack, where the consumables used to live (that copy is left as it was).
---------------------------------------------------------------------------
local FROM_PACK = { "consumables", "consOptions", "consDurations", "consDetected", "consCharges",
                    "consWindow", "consWindowSize", "consSort", "consCollapsed", "euiLook" }

local function DeepCopy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = DeepCopy(x) end
    return t
end

local function CopyFromPack(db)
    if db.copiedFromPack or type(QuintasPaladinPackDB) ~= "table" then return end
    local pack, copied = QuintasPaladinPackDB, 0
    for _, key in ipairs(FROM_PACK) do
        if db[key] == nil and pack[key] ~= nil then
            db[key] = DeepCopy(pack[key])
            copied = copied + 1
        end
    end
    db.copiedFromPack = true
    if copied > 0 then QPP:Print("Your consumables list and settings came over from Quinta's Paladin Pack.") end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self, event, name)
    if event == "PLAYER_LOGIN" then
        CopyFromPack(QPP.db)   -- in case the paladin pack loaded after us
        RegisterLook()
        return
    end
    if name ~= addonName then return end
    QuintasRaidConsumablesDB = QuintasRaidConsumablesDB or {}
    QPP.db = QuintasRaidConsumablesDB
    CopyFromPack(QPP.db)
    RegisterLook()
end)

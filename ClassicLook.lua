-- Classic look (the default): the original 1.x art for the settings pages, in the spirit of
-- ClassicUIForever. Metal boxes round each section, red panel buttons, gold-tick checkboxes,
-- the old slider bar, Era dropdowns and input boxes. The textures ship in Media\Classic, so it
-- looks the same with or without ClassicUIForever. EllesmereUI's look replaces all of this
-- when that option is on (Core.lua).

local addonName, QPP = ...

local M = "Interface\\AddOns\\" .. addonName .. "\\Media\\Classic\\"
local Classic = { media = M }
QPP.Classic = Classic

-- classic unless EllesmereUI's look is on
function QPP:ClassicActive() return not self:LookActive() end

-- the colour for tab underlines and other small marks: gold in the classic look
function QPP:MarkColor()
    if self:ClassicActive() then return 1, 0.82, 0 end
    return self:Accent()
end

---------------------------------------------------------------------------
-- Metal box: nine pieces of Box.tga (128x128, 32 px corners shown at 16 px), drawn on the
-- owner's BACKGROUND layer so its text and buttons stay on top.
---------------------------------------------------------------------------
local EDGE = 16
local Q = 0.25

local function Piece(owner, l, r, t, b)
    local tex = owner:CreateTexture(nil, "BACKGROUND", nil, -6)
    tex:SetTexture(M .. "Box")
    tex:SetTexCoord(l, r, t, b)
    return tex
end

-- draws the box round `area` (a frame or region; default: the owner itself)
function Classic.DrawBox(owner, area)
    area = area or owner
    local tl = Piece(owner, 0, Q, 0, Q);         tl:SetSize(EDGE, EDGE); tl:SetPoint("TOPLEFT", area, "TOPLEFT")
    local tr = Piece(owner, 1 - Q, 1, 0, Q);     tr:SetSize(EDGE, EDGE); tr:SetPoint("TOPRIGHT", area, "TOPRIGHT")
    local bl = Piece(owner, 0, Q, 1 - Q, 1);     bl:SetSize(EDGE, EDGE); bl:SetPoint("BOTTOMLEFT", area, "BOTTOMLEFT")
    local br = Piece(owner, 1 - Q, 1, 1 - Q, 1); br:SetSize(EDGE, EDGE); br:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT")
    local function Span(p, a1, a2)
        p:SetPoint("TOPLEFT", a1[1], a1[2]); p:SetPoint("BOTTOMRIGHT", a2[1], a2[2])
    end
    Span(Piece(owner, Q, 1 - Q, 0, Q), { tl, "TOPRIGHT" }, { tr, "BOTTOMLEFT" })            -- top
    Span(Piece(owner, Q, 1 - Q, 1 - Q, 1), { bl, "TOPRIGHT" }, { br, "BOTTOMLEFT" })        -- bottom
    Span(Piece(owner, 0, Q, Q, 1 - Q), { tl, "BOTTOMLEFT" }, { bl, "TOPRIGHT" })            -- left
    Span(Piece(owner, 1 - Q, 1, Q, 1 - Q), { tr, "BOTTOMLEFT" }, { br, "TOPRIGHT" })        -- right
    Span(Piece(owner, Q, 1 - Q, Q, 1 - Q), { tl, "BOTTOMRIGHT" }, { br, "TOPLEFT" })        -- middle
end

-- A box round one section: its heading sits inside at the top, and the box runs down to
-- `last`. width: the box's width. lastDx: how far `last` sits right of the heading.
function Classic.Section(parent, heading, last, width, lastDx)
    local area = CreateFrame("Frame", nil, parent)
    area:SetPoint("TOPLEFT", heading, "TOPLEFT", -14, 16)
    area:SetPoint("BOTTOMRIGHT", last, "BOTTOMLEFT", (width or 284) - 14 - (lastDx or 0), -16)
    Classic.DrawBox(parent, area)
    return area
end

---------------------------------------------------------------------------
-- Widgets made from the game's templates, repainted in place
---------------------------------------------------------------------------
-- red panel button (UIPanelButtonTemplate): the art is the top-left 80x22 of a 128x32 file
local BUTTON = { up = M .. "Button-Up", down = M .. "Button-Down", off = M .. "Button-Disabled" }

function Classic.Button(b)
    if b.qppClassic then return end
    b.qppClassic = true
    for _, key in ipairs({ "Left", "Middle", "Right" }) do
        if b[key] then b[key]:SetAlpha(0) end
    end
    local l = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    l:SetPoint("TOPLEFT"); l:SetPoint("BOTTOMLEFT"); l:SetWidth(12)
    local r = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    r:SetPoint("TOPRIGHT"); r:SetPoint("BOTTOMRIGHT"); r:SetWidth(12)
    local m = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
    local pieces = { { l, 0, 12 / 128 }, { m, 12 / 128, 68 / 128 }, { r, 68 / 128, 80 / 128 } }
    local function Paint(state)
        local file = BUTTON[state] or BUTTON.up
        for _, p in ipairs(pieces) do
            p[1]:SetTexture(file)
            p[1]:SetTexCoord(p[2], p[3], 0, 22 / 32)
        end
    end
    b:SetHighlightTexture(M .. "Button-Highlight", "ADD")
    local hl = b:GetHighlightTexture()
    if hl then
        hl:ClearAllPoints(); hl:SetAllPoints()
        hl:SetTexCoord(0, 80 / 128, 0, 22 / 32)
    end
    Paint(b:IsEnabled() and "up" or "off")
    b:HookScript("OnMouseDown", function(self) if self:IsEnabled() then Paint("down") end end)
    b:HookScript("OnMouseUp", function(self) Paint(self:IsEnabled() and "up" or "off") end)
    b:HookScript("OnDisable", function() Paint("off") end)
    b:HookScript("OnEnable", function() Paint("up") end)
end

-- tick box (UICheckButtonTemplate): classic box, gold tick; the art fills 4..28 of 32
local function CheckArt(cb, setter, getter, file, blend)
    setter(cb, file, blend)
    local tex = getter(cb)
    if tex then
        tex:ClearAllPoints(); tex:SetAllPoints()
        tex:SetTexCoord(4 / 32, 28 / 32, 4 / 32, 28 / 32)
    end
end

function Classic.Check(cb)
    if cb.qppClassic then return end
    cb.qppClassic = true
    CheckArt(cb, cb.SetNormalTexture, cb.GetNormalTexture, M .. "CheckBox-Up")
    CheckArt(cb, cb.SetPushedTexture, cb.GetPushedTexture, M .. "CheckBox-Down")
    CheckArt(cb, cb.SetHighlightTexture, cb.GetHighlightTexture, M .. "CheckBox-Highlight", "ADD")
    CheckArt(cb, cb.SetCheckedTexture, cb.GetCheckedTexture, M .. "CheckBox-Check")
    CheckArt(cb, cb.SetDisabledCheckedTexture, cb.GetDisabledCheckedTexture, M .. "CheckBox-Check-Disabled")
end

-- input box (InputBoxTemplate): the classic grey rim; the art is the top 128x20 of 128x32
function Classic.EditBox(eb)
    if eb.qppClassic or not (eb.Left and eb.Middle and eb.Right) then return end
    eb.qppClassic = true
    local w = 8 / 128
    local parts = { { eb.Left, 0, w }, { eb.Middle, w, 1 - w }, { eb.Right, 1 - w, 1 } }
    for _, p in ipairs(parts) do
        p[1]:SetTexture(M .. "Input")
        p[1]:SetTexCoord(p[2], p[3], 0, 20 / 32)
    end
end

-- dropdown (WowStyle1DropdownTemplate): the Era bar with its gold arrow (97x26 of 128x32)
function Classic.Dropdown(dd)
    if dd.qppClassic then return end
    dd.qppClassic = true
    if dd.Background then dd.Background:SetAlpha(0) end
    if dd.Arrow then dd.Arrow:SetAlpha(0) end
    local l = dd:CreateTexture(nil, "BACKGROUND", nil, 1)
    l:SetPoint("TOPLEFT"); l:SetPoint("BOTTOMLEFT"); l:SetWidth(8)
    l:SetTexture(M .. "Dropdown"); l:SetTexCoord(0, 8 / 128, 0, 26 / 32)
    local r = dd:CreateTexture(nil, "BACKGROUND", nil, 1)
    r:SetPoint("TOPRIGHT"); r:SetPoint("BOTTOMRIGHT"); r:SetWidth(24)
    r:SetTexture(M .. "Dropdown"); r:SetTexCoord(73 / 128, 97 / 128, 0, 26 / 32)
    local m = dd:CreateTexture(nil, "BACKGROUND", nil, 1)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
    m:SetTexture(M .. "Dropdown"); m:SetTexCoord(8 / 128, 73 / 128, 0, 26 / 32)
    if dd.SetHighlightTexture then
        dd:SetHighlightTexture(M .. "Button-Highlight", "ADD")
        local hl = dd:GetHighlightTexture()
        if hl then
            hl:ClearAllPoints(); hl:SetAllPoints()
            hl:SetTexCoord(0, 80 / 128, 0, 22 / 32)
            hl:SetAlpha(0.6)
        end
    end
end

-- the old slider bar: a thin grey rail on a dark strip, and the round thumb
function Classic.NewSlider(parent, width)
    local s = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    s:SetOrientation("HORIZONTAL")
    s:SetSize(width, 17)
    s:SetHitRectInsets(0, 0, -6, -6)
    s:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = M .. "Slider-Border", tile = false,
        edgeSize = 8, insets = { left = 3, right = 3, top = 6, bottom = 6 } })
    s:SetBackdropColor(0, 0, 0, 0.6)
    s:SetThumbTexture(M .. "Slider-Thumb")
    local thumb = s:GetThumbTexture()
    if thumb then thumb:SetSize(32, 32) end
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    return s
end

---------------------------------------------------------------------------
-- Repaint every template widget in a frame and its children (same marks as the
-- EllesmereUI walk: qppSkin = "close", "tab", "skip", "skipTree")
---------------------------------------------------------------------------
local function Repaint(obj)
    local mark = obj.qppSkin
    if mark == "close" or mark == "tab" then return end
    local kind = obj.GetObjectType and obj:GetObjectType()
    if kind == "CheckButton" then Classic.Check(obj)
    elseif kind == "EditBox" then Classic.EditBox(obj)
    elseif kind == "DropdownButton" then Classic.Dropdown(obj)
    elseif kind == "Button" and obj.Left and obj.Middle and obj.Right then Classic.Button(obj)
    end
end

local function Walk(frame, depth)
    if depth > 14 or frame.qppSkin == "skipTree" then return end
    if frame.qppSkin ~= "skip" then pcall(Repaint, frame) end
    for _, child in ipairs({ frame:GetChildren() }) do Walk(child, depth + 1) end
end

function Classic.Tree(frame)
    if frame then Walk(frame, 0) end
end

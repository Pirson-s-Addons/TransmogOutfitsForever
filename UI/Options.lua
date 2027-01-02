local ADDON_NAME, ns = ...
local L = ns.L

-- ==========================================
-- OPCIONES
-- ==========================================
-- Raiz "Acerca de" (UI/About.lua) y, colgando de ella, "General".

local HEADER = "|cffC47FF3"

local function AddTooltip(widget, text)
    widget:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(text, nil, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function CreateGeneral()
    local panel = CreateFrame("Frame")
    panel:Hide()
    local x = 16
    local function Label(y, text, template)
        local fs = panel:CreateFontString(nil, "ARTWORK", template)
        fs:SetPoint("TOPLEFT", x, y)
        fs:SetText(text)
    end
    local function Line(y)
        local line = panel:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, 1, 1, 0.1)
        line:SetSize(580, 1)
        line:SetPoint("TOPLEFT", x, y)
    end

    Label(-16, L.OPTIONS_TITLE, "GameFontNormalLarge")
    local logo = panel:CreateTexture(nil, "ARTWORK")
    logo:SetSize(110, 110)
    logo:SetPoint("TOPRIGHT", -38, -5)
    logo:SetTexture(ns.LOGO)
    local version = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    version:SetPoint("TOP", logo, "BOTTOM", 0, -2)
    version:SetText("v" .. (C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or "?"))

    -- Minimapa
    Label(-56, HEADER .. L.MINIMAP_HEADER .. "|r", "GameFontNormal")
    local minimap = CreateFrame("CheckButton", "TransmogOutfitsForever_MinimapCB", panel, "InterfaceOptionsCheckButtonTemplate")
    minimap:SetPoint("TOPLEFT", x, -81)
    _G[minimap:GetName() .. "Text"]:SetText(L.SHOW_MINIMAP)
    minimap:SetScript("OnClick", function(self)
        ns.db.minimap.hide = not self:GetChecked()
        ns.UpdateMinimapButton()
    end)
    AddTooltip(minimap, L.SHOW_MINIMAP_TOOLTIP)
    Line(-120)

    -- Ventana
    Label(-136, HEADER .. L.WINDOW .. "|r", "GameFontNormal")
    local scale = CreateFrame("Slider", "TransmogOutfitsForever_Scale", panel, "OptionsSliderTemplate")
    scale:SetPoint("TOPLEFT", x + 6, -178)
    scale:SetWidth(220)
    scale:SetMinMaxValues(70, 130)
    scale:SetValueStep(5)
    scale:SetObeyStepOnDrag(true)
    _G[scale:GetName() .. "Low"]:SetText("70%")
    _G[scale:GetName() .. "High"]:SetText("130%")
    scale:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value / 5 + 0.5) * 5
        _G[self:GetName() .. "Text"]:SetText(L.SCALE .. ": " .. value .. "%")
        ns.db.scale = value / 100
        ns.ApplyScale()
    end)
    AddTooltip(scale, L.SCALE_TOOLTIP)
    Line(-222)

    -- Mini ropero (UI/Mini.lua): todo depende de su interruptor
    Label(-238, HEADER .. L.MINI .. "|r", "GameFontNormal")
    local checks, ways, size = {}, {}, nil
    local function RefreshMini()
        local mini = ns.db.mini
        for key, check in pairs(checks) do
            check:SetChecked(mini[key] == true)
            if key ~= "shown" then
                check:SetEnabled(mini.shown == true)
                check:SetAlpha(mini.shown and 1 or 0.5)
            end
        end
        for i, way in ipairs(ns.MINI_DIRECTIONS) do
            ways[i]:SetChecked((mini.vertical == true) == way[1])
            ways[i]:SetEnabled(mini.shown == true)
            ways[i]:SetAlpha(mini.shown and 1 or 0.5)
        end
        size:SetEnabled(mini.shown == true)
        size:SetAlpha(mini.shown and 1 or 0.5)
    end
    local function Check(key, label, y, indent)
        local check = CreateFrame("CheckButton", "TransmogOutfitsForever_Mini_" .. key, panel, "InterfaceOptionsCheckButtonTemplate")
        check:SetPoint("TOPLEFT", x + indent, y)
        _G[check:GetName() .. "Text"]:SetText(L[label])
        check:SetScript("OnClick", function(self)
            ns.SetMini(key, self:GetChecked())
            RefreshMini()
        end)
        AddTooltip(check, L[label .. "_TOOLTIP"])
        checks[key] = check
    end
    Check("shown", "SHOW_MINI", -260, 0)
    for i, way in ipairs(ns.MINI_DIRECTIONS) do -- en horizontal o en vertical
        local radio = CreateFrame("CheckButton", "TransmogOutfitsForever_MiniWay" .. i, panel, "UIRadioButtonTemplate")
        radio:SetPoint("TOPLEFT", x + 25, -270 - i * 22)
        _G[radio:GetName() .. "Text"]:SetText(L[way[2]])
        radio:SetScript("OnClick", function()
            ns.SetMini("vertical", way[1])
            RefreshMini()
        end)
        AddTooltip(radio, L[way[2] .. "_TOOLTIP"])
        ways[i] = radio
    end
    for i, toggle in ipairs(ns.MINI_TOGGLES) do Check(toggle[1], toggle[2], -306 - i * 28, 20) end
    size = CreateFrame("Slider", "TransmogOutfitsForever_MiniScale", panel, "OptionsSliderTemplate")
    size:SetPoint("TOPLEFT", x + 26, -414)
    size:SetWidth(220)
    size:SetMinMaxValues(70, 150)
    size:SetValueStep(5)
    size:SetObeyStepOnDrag(true)
    _G[size:GetName() .. "Low"]:SetText("70%")
    _G[size:GetName() .. "High"]:SetText("150%")
    size:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value / 5 + 0.5) * 5
        _G[self:GetName() .. "Text"]:SetText(L.MINI_SCALE .. ": " .. value .. "%")
        ns.SetMini("scale", value / 100)
    end)
    AddTooltip(size, L.MINI_SCALE_TOOLTIP)
    Line(-458)

    local function Refresh()
        minimap:SetChecked(not ns.db.minimap.hide)
        scale:SetValue(ns.db.scale * 100)
        size:SetValue(ns.db.mini.scale * 100)
        RefreshMini()
    end
    panel:SetScript("OnShow", Refresh)

    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    reset:SetSize(180, 26)
    reset:SetPoint("TOPLEFT", x, -474)
    reset:SetText(L.DEFAULTS)
    AddTooltip(reset, L.DEFAULTS_TOOLTIP)
    reset:SetScript("OnClick", function()
        ns.db.minimap.hide = false
        ns.db.scale = 1
        ns.UpdateMinimapButton()
        ns.ApplyScale()
        ns.ResetMini()
        Refresh()
    end)
    return panel
end

function ns.CreateOptions()
    local root = ns.CreateAbout({
        name = ns.NAME,
        listName = "Transmog Outfits",
        logo = ns.LOGO,
        icon = ns.ICON,
        github = "https://github.com/Pirson-s-Addons/TransmogOutfitsForever",
        curseforge = "https://www.curseforge.com/wow/addons/transmog-outfits-forever",
        commands = {
            { "/tof", L.CMD_TOGGLE },
            { "/tof mini", L.CMD_MINI },
            { "/tof options", L.CMD_OPTIONS },
        },
    })
    local general = Settings.RegisterCanvasLayoutSubcategory(root, CreateGeneral(), L.GENERAL)
    function ns.OpenOptions()
        if InCombatLockdown() then return ns.Print(L.IN_COMBAT) end
        Settings.OpenToCategory(general:GetID())
    end
end

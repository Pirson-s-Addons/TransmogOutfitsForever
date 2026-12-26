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

    local function Refresh()
        minimap:SetChecked(not ns.db.minimap.hide)
        scale:SetValue(ns.db.scale * 100)
    end
    panel:SetScript("OnShow", Refresh)

    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    reset:SetSize(180, 26)
    reset:SetPoint("TOPLEFT", x, -240)
    reset:SetText(L.DEFAULTS)
    AddTooltip(reset, L.DEFAULTS_TOOLTIP)
    reset:SetScript("OnClick", function()
        ns.db.minimap.hide = false
        ns.db.scale = 1
        ns.UpdateMinimapButton()
        ns.ApplyScale()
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
            { "/tof options", L.CMD_OPTIONS },
        },
    })
    local general = Settings.RegisterCanvasLayoutSubcategory(root, CreateGeneral(), L.GENERAL)
    function ns.OpenOptions()
        if InCombatLockdown() then return ns.Print(L.IN_COMBAT) end
        Settings.OpenToCategory(general:GetID())
    end
end

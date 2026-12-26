local ADDON_NAME, ns = ...
local L = ns.L

-- ==========================================
-- BOTON DEL MINIMAPA (LibDataBroker + LibDBIcon)
-- ==========================================
-- Clic izquierdo: ventana. Clic derecho: opciones. Igual que en DungeonQuestAtlas.

ns.LOGO = "Interface\\AddOns\\TransmogOutfitsForever\\img\\logo_tof"
ns.ICON = "Interface\\AddOns\\TransmogOutfitsForever\\img\\icon_tof" -- solo la armadura: el logo entero no se lee en pequeno
local icon

function ns.CreateMinimapButton()
    local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
    icon = LibStub and LibStub("LibDBIcon-1.0", true)
    if not (LDB and icon) then return end

    local launcher = LDB:NewDataObject(ADDON_NAME, {
        type = "launcher",
        icon = ns.ICON,
        OnClick = function(_, button)
            if button == "RightButton" then ns.OpenOptions() else ns.Toggle() end
        end,
        OnTooltipShow = function(tooltip)
            tooltip:AddLine(ns.BRAND .. ns.NAME .. "|r")
            tooltip:AddLine(L.MM_LEFT, 0.8, 0.8, 0.8)
            tooltip:AddLine(L.MM_RIGHT, 0.8, 0.8, 0.8)
        end,
    })
    if not icon:IsRegistered(ADDON_NAME) then icon:Register(ADDON_NAME, launcher, ns.db.minimap) end
end

function ns.UpdateMinimapButton()
    if not icon then return end
    if ns.db.minimap.hide then icon:Hide(ADDON_NAME) else icon:Show(ADDON_NAME) end
end

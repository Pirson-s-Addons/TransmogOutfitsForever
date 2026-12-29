local ADDON_NAME, ns = ...
local L = ns.L

-- ==========================================
-- BOTON EN LA VENTANA DE INSPECCIONAR
-- ==========================================
-- Copia el atuendo del jugador al addon. GetInspectItemTransmogInfoList no dice de quien es: da el
-- del ultimo inspeccionado, y otros addons inspeccionan por su cuenta (Details, al grupo). Por eso
-- se lee al llegar INSPECT_READY del jugador de la ventana, no al pulsar.

local ready = {} -- { guid, list }

-- En sitios con restricciones (JcJ) el juego da los datos de los demas en secreto: ni compararlos
local function Secret(value) return issecretvalue ~= nil and issecretvalue(value) end

local function InspectedGUID()
    local unit = InspectFrame and InspectFrame.unit
    local guid = unit and UnitGUID(unit)
    if guid and not Secret(guid) and not Secret(UnitName(unit)) then return guid, unit end
end

local function Copy()
    local guid, unit = InspectedGUID()
    local id = guid and ready.guid == guid and ready.list and ns.CopyInspected(unit, ready.list)
    if not id then return ns.Print(L.COPY_FAILED) end
    PlaySound(SOUNDKIT.UI_TRANSMOG_APPLY)
    ns.ShowCopy(id)
end

-- Icono pequeno en la esquina libre del modelo, con el casco de transfiguracion del juego y el mismo
-- bronce que las ranuras. Abajo pareceria una cuarta arma, y en el centro tapa al personaje.
local function CreateButton()
    local b = CreateFrame("Button", "TransmogOutfitsForeverCopy", InspectPaperDollFrame)
    b:SetSize(30, 30)
    b:SetPoint("TOPRIGHT", InspectModelFrame, "TOPRIGHT", -4, -4)
    b:SetFrameLevel(InspectModelFrame:GetFrameLevel() + 10)
    local back = b:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetAtlas("common-button-tertiary-square-normal")
    b:SetNormalAtlas("lootroll-toast-icon-transmog-up")
    b:SetPushedAtlas("lootroll-toast-icon-transmog-down")
    b:SetHighlightAtlas("lootroll-toast-icon-transmog-highlight", "ADD")
    for _, icon in ipairs({ b:GetNormalTexture(), b:GetPushedTexture(), b:GetHighlightTexture() }) do
        icon:ClearAllPoints()
        icon:SetPoint("CENTER")
        icon:SetSize(26, 26)
    end
    b:SetScript("OnClick", Copy)
    b:SetScript("OnEnter", function(self)
        back:SetAtlas("common-button-tertiary-square-hover")
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.COPY_OUTFIT)
        GameTooltip:AddLine(L.COPY_OUTFIT_TOOLTIP, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        back:SetAtlas("common-button-tertiary-square-normal")
        GameTooltip:Hide()
    end)
end

function ns.HookInspect()
    local events = CreateFrame("Frame")
    events:RegisterEvent("INSPECT_READY")
    events:SetScript("OnEvent", function(_, _, guid)
        if Secret(guid) or guid ~= InspectedGUID() then return end
        ready.guid, ready.list = guid, C_TransmogCollection.GetInspectItemTransmogInfoList()
    end)
    ns.inspectEvents = events
    EventUtil.ContinueOnAddOnLoaded("Blizzard_InspectUI", CreateButton) -- se carga al inspeccionar
end

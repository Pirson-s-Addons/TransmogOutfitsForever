local ADDON_NAME, ns = ...
local L = ns.L

-- ==========================================
-- DONDE CONSEGUIR UNA PIEZA
-- ==========================================
-- Panel sobre el visor: si tienes esa apariencia, todos los objetos que dan el mismo aspecto con
-- su origen, y el enlace a Wowhead del elegido. No se abre la coleccion del juego porque en
-- Forever esconde lo que no tienes (Blizzard_Collections/Camelot/Blizzard_Wardrobe.lua).
-- El juego solo sabe el tipo de origen (mision, vendedor...); el jefe y la mazmorra los pone
-- Dungeon Quest Atlas, si esta instalado, en la fila y en la ficha del objeto.

local WIDTH, ROW, MAX_ROWS = 396, 36, 5
local TOP, BOTTOM = 40, 44 -- cabecera y caja del enlace

local WOWHEAD_LANG = { deDE = "de", esES = "es", esMX = "es", frFR = "fr", itIT = "it", ptBR = "pt",
    ruRU = "ru", koKR = "ko", zhCN = "cn", zhTW = "tw" }

local panel, status, check, scroll, list, box
local rows = {}
local look, chosen -- apariencia que se busca y objeto elegido
local url = ""

-- Los objetos que dan el aspecto de esa apariencia: primero el suyo, despues los de origen conocido
local function Items(id)
    local first = C_TransmogCollection.GetSourceInfo(id)
    if not first then return {} end
    local items, seen = { first }, { [first.itemID] = true }
    for _, source in ipairs(C_TransmogCollection.GetAllAppearanceSources(first.visualID) or {}) do
        local info = C_TransmogCollection.GetSourceInfo(source)
        if info and not seen[info.itemID] then
            seen[info.itemID] = true
            items[#items + 1] = info
        end
    end
    table.sort(items, function(a, b)
        if (a == first) ~= (b == first) then return a == first end
        if (a.sourceType ~= nil) ~= (b.sourceType ~= nil) then return a.sourceType ~= nil end
        return a.itemID < b.itemID
    end)
    return items
end

local function Origin(info)
    local dqa = DungeonQuestAtlas
    local line = dqa and dqa.ItemSourceLine and dqa.ItemSourceLine(info.itemID)
    return line or info.sourceType and _G["TRANSMOG_SOURCE_" .. info.sourceType] or UNKNOWN
end

local function Choose(itemID)
    chosen = itemID
    local lang = WOWHEAD_LANG[GetLocale()]
    url = "https://www.wowhead.com/forever/" .. (lang and lang .. "/" or "") .. "item=" .. itemID
    box:SetText(url)
    box:SetCursorPosition(0)
    for _, row in ipairs(rows) do row.selected:SetShown(row.itemID == itemID) end
end

local function GetRow(i)
    if rows[i] then return rows[i] end
    local row = CreateFrame("Button", nil, list)
    row:SetSize(WIDTH - 44, ROW)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
    row.selected = row:CreateTexture(nil, "BACKGROUND")
    row.selected:SetAllPoints()
    row.selected:SetColorTexture(0.77, 0.5, 0.95, 0.18)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(28, 28)
    row.icon:SetPoint("LEFT", 6, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local function Text(font, y)
        local fs = row:CreateFontString(nil, "ARTWORK", font)
        fs:SetPoint("LEFT", 42, y)
        fs:SetPoint("RIGHT", -6, y)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    row.name, row.origin = Text("GameFontHighlight", 7), Text("GameFontDisableSmall", -8)
    row:SetScript("OnClick", function(self)
        PlaySound(SOUNDKIT.UI_TRANSMOG_ITEM_CLICK)
        Choose(self.itemID)
        box:SetFocus() -- listo para Ctrl+C
    end)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = row
    return row
end

local function Update()
    local items = Items(look)
    local have = ns.HasLook(look)
    status:SetText(have and TRANSMOGRIFY_TOOLTIP_APPEARANCE_KNOWN or TRANSMOGRIFY_TOOLTIP_APPEARANCE_UNKNOWN)
    status:SetTextColor((have and GREEN_FONT_COLOR or RED_FONT_COLOR):GetRGB())
    check:SetShown(have == true)
    for i, info in ipairs(items) do
        local row = GetRow(i)
        row.itemID = info.itemID
        row.icon:SetTexture(C_TransmogCollection.GetSourceIcon(info.sourceID) or 134400)
        local color = info.quality and ITEM_QUALITY_COLORS[info.quality]
        row.name:SetText(info.name or RETRIEVING_ITEM_INFO) -- llega con TRANSMOG_COLLECTION_ITEM_UPDATE
        row.name:SetTextColor(color and color.r or 1, color and color.g or 1, color and color.b or 1)
        row.origin:SetText(Origin(info))
        row:Show()
    end
    for i = #items + 1, #rows do rows[i]:Hide() end
    list:SetHeight(math.max(1, #items * ROW))
    panel:SetHeight(TOP + BOTTOM + math.max(1, math.min(#items, MAX_ROWS)) * ROW)
    return items
end

-- Abre el panel en una apariencia; con la misma otra vez, lo cierra
function ns.FindPiece(id)
    if panel:IsShown() and look == id then return panel:Hide() end
    look = id
    panel:Show()
    scroll:SetVerticalScroll(0)
    local first = Update()[1]
    box:SetShown(first ~= nil)
    if first then Choose(first.itemID) end
end

function ns.CloseFinder()
    local shown = panel:IsShown()
    panel:Hide()
    return shown
end

function ns.CreateFinder(parent)
    panel = CreateFrame("Frame", nil, parent, "TooltipBackdropTemplate")
    panel:SetPoint("BOTTOM", 0, 74) -- sin tapar las piezas conseguidas
    panel:SetWidth(WIDTH)
    panel:SetFrameLevel(parent:GetFrameLevel() + 40) -- por encima del boton de ponerse el atuendo
    panel:EnableMouse(true)
    panel:Hide()

    check = panel:CreateTexture(nil, "ARTWORK")
    check:SetAtlas("transmog-icon-checkmark")
    check:SetSize(16, 16)
    check:SetPoint("TOPRIGHT", -34, -9)
    status = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    status:SetPoint("TOPLEFT", 12, -10)
    status:SetPoint("RIGHT", check, "LEFT", -4, 0)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)
    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() panel:Hide() end)

    scroll = CreateFrame("ScrollFrame", nil, panel, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -TOP + 4)
    scroll:SetPoint("BOTTOMRIGHT", -26, BOTTOM - 4)
    scroll.ScrollBar:ClearAllPoints()
    scroll.ScrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, -4)
    scroll.ScrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 4)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    list = CreateFrame("Frame", nil, scroll)
    list:SetSize(WIDTH - 44, 1)
    scroll:SetScrollChild(list)

    -- Un addon no puede abrir un enlace ni copiarlo: se deja seleccionado para Ctrl+C
    local caption = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    caption:SetPoint("BOTTOMLEFT", 12, 17)
    caption:SetText("Wowhead (Ctrl+C)")
    box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    box:SetHeight(20)
    box:SetPoint("LEFT", caption, "RIGHT", 14, 0)
    box:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    box:SetScript("OnTextChanged", function(self)
        if self:GetText() ~= url then self:SetText(url) self:HighlightText() end
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.SELECT_TOOLTIP, nil, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    box:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local waiting
    panel:RegisterEvent("TRANSMOG_COLLECTION_ITEM_UPDATE") -- han llegado nombres
    panel:SetScript("OnEvent", function(self)
        if waiting or not self:IsShown() then return end
        waiting = true
        C_Timer.After(0.2, function() waiting = false; if panel:IsShown() then Update() end end)
    end)
    panel:SetScript("OnHide", function() box:ClearFocus() end)
end

local ADDON_NAME, ns = ...
local L = ns.L
local T = C_TransmogOutfitInfo

-- ==========================================
-- VENTANA
-- ==========================================
-- Con las piezas del transfigurador del juego (sus atlas), para que el jugador ya la conozca.
-- Dos paginas, con las pestanas laterales del juego: tus personajes, en dorado, y los atuendos
-- copiados de otros jugadores, en morado. Izquierda: buscador y personajes (se pliegan) con sus
-- atuendos, o una postal por atuendo copiado. Derecha: el atuendo elegido puesto en un modelo 3D,
-- sobre el fondo de la clase del personaje, con sus piezas a los lados y, debajo, el boton de
-- ponerselo o cuantas piezas tienes ya.
-- Ese boton es seguro (type "outfit"), asi que la ventana no se puede abrir ni cerrar en
-- combate: se cierra al empezar y, si estaba abierta, vuelve al acabar.

local WIDTH, HEIGHT = 850, 620
local LIST_WIDTH = 290 -- la tarjeta de un atuendo elegido necesita 200 de ancho: sus cortes son fijos
local HEAD_HEIGHT, ROW_HEIGHT, CARD_HEIGHT = 32, 48, 66
local ROW_WIDTH = LIST_WIDTH - 30
local SLOT, SLOT_STEP, SLOT_TOP = 50, 55, 92
ns.SCENE_ID = 290 -- la escena de la ventana de transfigurar
local COPIES = ns.COPIES -- "personaje" de los atuendos copiados
local QUESTION_MARK = 134400 -- icono de los atuendos a los que no se les ha puesto uno
local CHEST, MAINHAND, OFFHAND, RANGED = 5, 16, 17, 18

-- Siete a cada lado: las armas no tapan los pies del modelo
local LEFT = { 1, 3, 15, 5, 4, 19, 9 }
local RIGHT = { 10, 6, 7, 8, MAINHAND, OFFHAND, RANGED }

local frame, panel, scene, controls, list, wear, note, hint, title, subtitle, search, tip, glow, progress
local heads, rows, cards, pieces, tabs = {}, {}, {}, {}, {}
local open = {}            -- personajes desplegados: { [GUID] = true }
local selGUID, selID       -- atuendo elegido; con COPIES, la pagina de los copiados
local awayGUID, awayID     -- el que estaba elegido en la otra pagina
local showRanged = false   -- arma a distancia en vez de las de mano
local pending = false      -- faltan datos de alguna pieza
local lastActive           -- el que llevaba puesto, para el destello al cambiarse

local ShowModel, LastSeen -- se definen mas abajo

local function Selected()
    if selGUID == COPIES then -- una copia es su propio personaje
        local copy = ns.FindOutfit(ns.db.copies, selID)
        return copy, copy
    end
    local char = selGUID and ns.db.chars[selGUID]
    return char, char and ns.FindOutfit(char, selID)
end

local function ClassColored(char, text)
    local color = RAID_CLASS_COLORS[char.class]
    text = text or char.name
    return color and color:WrapTextInColorCode(text) or text
end

-- Sin icono propio, el de su pechera o, si no lleva, el de su primera pieza: mas facil de
-- distinguir que un signo de interrogacion
function ns.OutfitIcon(outfit)
    if outfit.icon and outfit.icon ~= 0 and outfit.icon ~= QUESTION_MARK then return outfit.icon end
    local slots = outfit.slots or {}
    if slots[CHEST] and slots[CHEST].tex then return slots[CHEST].tex end
    for _, s in ipairs(ns.SLOTS) do
        if slots[s[1]] and slots[s[1]].tex then return slots[s[1]].tex end
    end
    return QUESTION_MARK
end

-- ------------------------------------------
-- Modelo
-- ------------------------------------------

-- Viste al actor con las piezas de un atuendo. Devuelve true si falta el dato de alguna: hay que
-- repetirlo en TRANSMOG_COLLECTION_ITEM_UPDATE. Tambien para la vista previa de UI/Mini.lua.
function ns.DressActor(actor, slots, ranged)
    local waiting = false
    local function PutOn(inv, piece)
        if not piece or piece.id == 0 then return actor:UndressSlot(inv) end
        local info = ItemUtil.CreateItemTransmogInfo(piece.id, piece.sec, piece.ill)
        if inv == MAINHAND then info:ConfigureSecondaryForMainHand(false) end
        local slot = inv
        if inv == RANGED then slot = nil end -- las armas a distancia, sin ranura, como hace el juego
        if actor:SetItemTransmogInfo(info, slot) == Enum.ItemTryOnReason.DataPending then
            waiting = true
            actor:UndressSlot(inv)
        end
    end
    ranged = ranged and slots[RANGED]
    for _, s in ipairs(ns.SLOTS) do
        if s[1] < MAINHAND or s[1] == 19 then PutOn(s[1], slots[s[1]]) end
    end
    -- La secundaria antes: la principal puede quitarla si es de dos manos
    PutOn(OFFHAND, not ranged and slots[OFFHAND] or nil)
    PutOn(MAINHAND, not ranged and slots[MAINHAND] or nil)
    if ranged then PutOn(RANGED, ranged) end
    return waiting
end

-- Pone el cuerpo de un personaje en la escena (sin personaje, la vacia) y devuelve su actor
function ns.LoadActor(where, char)
    -- Cada raza usa un actor distinto y el juego los reaprovecha, con el modelo que tuvieran, al abrir
    -- la ventana: se vacian todos o se ven dos personajes a la vez
    for actor in where:EnumerateActiveActors() do actor:ClearModel() end
    where.previousActor = nil
    if not char then return end
    local mine = char == ns.me
    local actor = where:GetPlayerActor(nil, nil, char.raceFile, char.sex) or where:GetPlayerActor()
    if not actor then return end
    local native = PlayerUtil.ShouldUseNativeFormInModelScene()
    -- El juego no guarda la cara de los demas personajes: sale el tuyo con la raza del otro
    local race = not mine and char.raceID ~= ns.me.raceID and char.raceID or nil
    if not actor:SetModelByUnit("player", false, true, false, native, false, race) and race then
        actor:SetModelByUnit("player", false, true, false, native)
    end
    where.previousActor = actor
    return actor
end

local function Dress()
    local _, outfit = Selected()
    local actor = scene.previousActor
    pending = actor and outfit and outfit.slots and ns.DressActor(actor, outfit.slots, showRanged) or false
end

function ShowModel()
    local char, outfit = Selected()
    if ns.LoadActor(scene, outfit and outfit.slots and char) then Dress() end
end

-- ------------------------------------------
-- Piezas
-- ------------------------------------------

-- Pieza con un objeto detras: se puede buscar
local function Findable(piece) return piece and not piece.hidden and piece.id ~= 0 end

local function PieceTooltip(self)
    local piece = self.piece
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local itemID = piece and not piece.hidden and C_TransmogCollection.GetSourceItemID(piece.id)
    if itemID then
        GameTooltip:SetItemByID(itemID)
    else
        GameTooltip:SetText(self.slotName)
    end
    if piece and piece.hidden then GameTooltip:AddLine(L.PIECE_HIDDEN, 0.8, 0.8, 0.8, true) end
    if piece and piece.worn then
        GameTooltip:AddLine(selGUID == COPIES and L.PIECE_OWN or L.PIECE_WORN, 0.77, 0.5, 0.95, true)
    end
    if self.weapon and piece then GameTooltip:AddLine(L.WEAPON_TOGGLE, 0, 1, 0, true) end
    if Findable(piece) then GameTooltip:AddLine(self.weapon and L.FIND_RIGHT_CLICK or L.FIND_CLICK, 0, 1, 0, true) end
    GameTooltip:Show()
end

-- Ranura -> texto del juego y silueta de cuando no hay nada
local SLOT_INFO = {
    [1] = { "HEADSLOT", "head" }, [3] = { "SHOULDERSLOT", "shoulders" }, [15] = { "BACKSLOT", "back" },
    [5] = { "CHESTSLOT", "chest" }, [4] = { "SHIRTSLOT", "shirt" }, [19] = { "TABARDSLOT", "tabard" },
    [9] = { "WRISTSLOT", "wrist" }, [10] = { "HANDSSLOT", "hands" }, [6] = { "WAISTSLOT", "waist" },
    [7] = { "LEGSSLOT", "legs" }, [8] = { "FEETSLOT", "feet" }, [16] = { "MAINHANDSLOT", "mainhand" },
    [17] = { "SECONDARYHANDSLOT", "offhand" }, [18] = { "RANGEDSLOT", "ranged" },
}

local function Atlas(parent, layer, atlas, w, h, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetAtlas(atlas)
    t:SetSize(w, h or w)
    t:SetPoint("CENTER")
    return t
end

local function CreateBar(parent)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.6)
    return bar
end

local function CreatePiece(parent, inv, point, x, i)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(SLOT, SLOT)
    b:SetPoint(point, x, -SLOT_TOP - (i - 1) * SLOT_STEP)
    b.slotName, b.empty = _G[SLOT_INFO[inv][1]] or "", "transmog-gearslot-unassigned-" .. SLOT_INFO[inv][2]
    b.weapon = inv >= MAINHAND and inv <= RANGED
    b.icon = b:CreateTexture(nil, "BACKGROUND")
    b.icon:SetSize(38, 38)
    b.icon:SetPoint("CENTER")
    b.border = Atlas(b, "BORDER", "transmog-gearslot-default", SLOT)
    b.hidden = Atlas(b, "ARTWORK", "transmog-icon-hidden", 28, 23)
    b.seen = Atlas(b, "OVERLAY", "transmog-gearslot-selected", SLOT + 5)
    b.have = Atlas(b, "OVERLAY", "transmog-icon-checkmark", 18, nil, 1) -- en las copias: ya la tienes
    b.have:SetPoint("CENTER", 15, -15)
    b:SetHighlightAtlas("transmog-gearslot-default", "ADD")
    b:SetScript("OnEnter", PieceTooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.padMain = not b.weapon and "FIND" or nil
    b.padAlt = b.weapon and "FIND" or nil
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
        if not self.piece then return end
        PlaySound(SOUNDKIT.UI_TRANSMOG_GEAR_SLOT_CLICK)
        if not self.weapon or button == "RightButton" then
            if Findable(self.piece) then ns.FindPiece(self.piece.id) end
            return
        end
        showRanged = inv == RANGED
        ns.Refresh()
        Dress()
    end)
    -- Entrada en cascada, de arriba abajo
    b.pop = b:CreateAnimationGroup()
    b.pop:SetToFinalAlpha(true)
    local fade, grow = b.pop:CreateAnimation("Alpha"), b.pop:CreateAnimation("Scale")
    fade:SetFromAlpha(0)
    fade:SetToAlpha(1)
    grow:SetScaleFrom(1.5, 1.5)
    grow:SetScaleTo(1, 1)
    for _, a in ipairs({ fade, grow }) do
        a:SetStartDelay((i - 1) * 0.05)
        a:SetDuration(0.22)
        a:SetSmoothing("OUT")
    end
    pieces[inv] = b
end

-- Al copiar un atuendo y al cambiar de pestana
local function Reveal()
    for _, b in pairs(pieces) do
        if b:IsShown() then
            b:SetAlpha(0)
            b.pop:Restart()
        end
    end
end

local function UpdatePieces(outfit)
    local slots = outfit and outfit.slots
    for inv, b in pairs(pieces) do
        local piece = slots and slots[inv]
        b.piece = piece
        b:SetShown(slots ~= nil)
        if not b.pop:IsPlaying() then b:SetAlpha(1) end -- por si se cerro la ventana a medias
        if piece then
            b.icon:SetTexture(piece.tex or QUESTION_MARK)
            b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            b.border:SetAtlas(piece.hidden and "transmog-gearslot-transmogrified-hidden"
                or piece.worn and "transmog-gearslot-default" or "transmog-gearslot-transmogrified")
        else
            b.icon:SetAtlas(b.empty)
            b.border:SetAtlas("transmog-gearslot-disabled")
        end
        b.icon:SetDesaturated(piece ~= nil and piece.hidden or false)
        b.icon:SetAlpha(piece and 1 or 0.45)
        b.hidden:SetShown(piece ~= nil and piece.hidden or false)
        b.have:SetShown(selGUID == COPIES and Findable(piece) and ns.HasLook(piece.id) or false)
        b.seen:SetShown(piece ~= nil and b.weapon and (inv == RANGED) == (showRanged and slots[RANGED] ~= nil))
    end
end

-- ------------------------------------------
-- Lista
-- ------------------------------------------

local function Select(guid, id)
    local other = guid ~= selGUID or id ~= selID
    if (guid == COPIES) ~= (selGUID == COPIES) then awayGUID, awayID = selGUID, selID end
    selGUID, selID = guid, id
    if other then
        showRanged = false
        ns.CloseFinder()
    end
    ns.OnChanged()
    if guid == ns.myGUID and id then ns.ReadFirst(id) end -- por si ha cambiado algo
end

StaticPopupDialogs.TRANSMOGOUTFITSFOREVER_FORGET = {
    text = L.DELETE_CONFIRM, button1 = YES, button2 = NO, timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function(_, guid) ns.Forget(guid) end,
}
StaticPopupDialogs.TRANSMOGOUTFITSFOREVER_FORGET_COPY = {
    text = L.COPY_DELETE_CONFIRM, button1 = YES, button2 = NO, timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function(_, id) ns.ForgetCopy(id) end,
}

local function AskForgetCopy(row)
    StaticPopup_Show("TRANSMOGOUTFITSFOREVER_FORGET_COPY", row.name:GetText(), nil, row.id)
end

local function RowClick(self, button)
    PlaySound(SOUNDKIT.UI_TRANSMOG_ITEM_CLICK)
    if self.guid == COPIES and button == "RightButton" then return AskForgetCopy(self) end
    if self.id then return Select(self.guid, self.id) end
    if button == "RightButton" then
        if self.guid ~= ns.myGUID then
            StaticPopup_Show("TRANSMOGOUTFITSFOREVER_FORGET", ns.db.chars[self.guid].name, nil, self.guid)
        end
        return
    end
    open[self.guid] = not open[self.guid]
    ns.Refresh()
end

function LastSeen(char, text)
    local d = date("*t", char.seen)
    return (text or L.LAST_SEEN):format(FormatShortDate(d.day, d.month, d.year))
end

local function CopyTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.name:GetText())
    GameTooltip:AddLine(LastSeen(ns.FindOutfit(ns.db.copies, self.id), L.COPIED_ON), 0.8, 0.8, 0.8)
    GameTooltip:AddLine(L.COPY_ROW_TOOLTIP, 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
end

local function RowTooltip(self)
    if self.guid == COPIES then return CopyTooltip(self) end
    local char = ns.db.chars[self.guid]
    local mine = self.guid == ns.myGUID
    if self.id and not mine then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.id then
        GameTooltip:SetText(self.name:GetText())
        GameTooltip:AddLine(L.ROW_TOOLTIP, 0.8, 0.8, 0.8, true)
    else
        GameTooltip:SetText(ClassColored(char) .. " - " .. (char.realm or ""))
        GameTooltip:AddLine(LastSeen(char), 0.8, 0.8, 0.8)
        if not mine then GameTooltip:AddLine(L.CHAR_TOOLTIP, 0.8, 0.8, 0.8, true) end
    end
    GameTooltip:Show()
end

local function CreateRow(pool, i, height)
    local row = CreateFrame("Button", nil, list)
    row:SetSize(ROW_WIDTH, height)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", RowClick)
    row:SetScript("OnEnter", RowTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    pool[i] = row
    return row
end

-- Personaje: icono de su clase, nombre, cuantos atuendos y la flecha de plegar
local function GetHead(i)
    if heads[i] then return heads[i] end
    local row = CreateRow(heads, i, HEAD_HEIGHT)
    row.icon = Atlas(row, "ARTWORK", "classicon-warrior", 20)
    row.icon:ClearAllPoints()
    row.icon:SetPoint("LEFT", 6, 0)
    row.arrow = Atlas(row, "ARTWORK", "questlog-icon-expand", 18)
    row.arrow:ClearAllPoints()
    row.arrow:SetPoint("RIGHT", -4, 0)
    row.count = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.count:SetPoint("RIGHT", row.arrow, "LEFT", -4, 0)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -4, 0)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    return row
end

-- Atuendo: la tarjeta del transfigurador
local function GetRow(i)
    if rows[i] then return rows[i] end
    local row = CreateRow(rows, i, ROW_HEIGHT)
    local function Left(t, x) t:ClearAllPoints() t:SetPoint("CENTER", row, "LEFT", x, 0) return t end
    row.icon = Left(Atlas(row, "BACKGROUND", "transmog-gearslot-unassigned-chest", 35), 23)
    Left(Atlas(row, "BORDER", "transmog-outfit-spellframe", 43), 23)
    row.active = Left(Atlas(row, "OVERLAY", "transmog-outfit-spellframe-active", 45), 23)
    local function Card(layer, atlas, sub)
        local t = row:CreateTexture(nil, layer, nil, sub)
        t:SetAtlas(atlas)
        t:SetPoint("TOPLEFT", 48, -2)
        t:SetPoint("BOTTOMRIGHT", 0, 3)
        return t
    end
    Card("BACKGROUND", "transmog-outfit-card")
    row.selected = Card("BORDER", "transmog-outfit-card-selected")
    Card("HIGHLIGHT", "transmog-outfit-card-selected"):SetAlpha(0.4)
    row.sub = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.sub:SetPoint("BOTTOMLEFT", 60, 10)
    row.sub:SetPoint("RIGHT", -8, 0)
    row.sub:SetJustifyH("LEFT")
    row.sub:SetWordWrap(false)
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnDragStart", function(self) -- a la barra de accion
        if self.guid == ns.myGUID and not InCombatLockdown() then T.PickupOutfit(self.id) end
    end)
    return row
end

-- Barra de piezas conseguidas: morada y, con todas, dorada. Devuelve cuantas tienes y de cuantas.
local function SetProgress(bar, outfit, how)
    local have, total = 0, 0
    for _, piece in pairs(outfit.slots) do
        if Findable(piece) then
            total = total + 1
            if ns.HasLook(piece.id) then have = have + 1 end
        end
    end
    bar:SetMinMaxValues(0, math.max(1, total))
    bar:SetValue(have, how or Enum.StatusBarInterpolation.Immediate)
    if have == total then bar:SetStatusBarColor(1, 0.72, 0.1) else bar:SetStatusBarColor(0.68, 0.32, 0.95) end
    return have, total
end

-- Franja del fondo de una clase, sin deformarla: de su parte con mas detalle
local function SetScenery(t, class, w, h)
    local i = C_Texture.GetAtlasInfo("dressingroom-background-" .. class:lower())
    if not i then return end
    local top, tall = i.topTexCoord, i.bottomTexCoord - i.topTexCoord
    t:SetTexture(i.file)
    t:SetTexCoord(i.leftTexCoord, i.rightTexCoord, top + tall * 0.3, top + tall * (0.3 + h / w * i.width / i.height))
end

-- Atuendo copiado: una postal con el escenario de la clase del jugador
local function GetCard(i)
    if cards[i] then return cards[i] end
    local row = CreateRow(cards, i, CARD_HEIGHT)
    local function Fill(layer, sub, inset)
        local t = row:CreateTexture(nil, layer, nil, sub)
        t:SetPoint("TOPLEFT", inset, -inset)
        t:SetPoint("BOTTOMRIGHT", -inset, 6 + inset)
        return t
    end
    Fill("BACKGROUND", 0, 0):SetAtlas("transmog-outfit-card")
    row.scenery = Fill("BACKGROUND", 1, 2)
    local shade = Fill("BACKGROUND", 2, 2) -- oscuro por la izquierda, donde va el texto
    shade:SetColorTexture(1, 1, 1)
    shade:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, 0.8), CreateColor(0, 0, 0, 0))
    row.selected = Fill("BORDER", 0, 0)
    row.selected:SetAtlas("transmog-outfit-card-selected-purple")
    local over = Fill("HIGHLIGHT", 0, 0)
    over:SetAtlas("transmog-outfit-card-selected-purple")
    over:SetAlpha(0.5)
    row.icon = Atlas(row, "ARTWORK", "transmog-gearslot-unassigned-chest", 36)
    row.icon:SetPoint("CENTER", row, "LEFT", 30, 3)
    Atlas(row, "OVERLAY", "transmog-outfit-spellframe", 44):SetPoint("CENTER", row.icon)
    row.count = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.count:SetPoint("TOPRIGHT", -12, -12)
    row.name:SetPoint("TOPLEFT", 60, -10)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
    row.date = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.date:SetPoint("TOPLEFT", 60, -26)
    row.date:SetAlpha(0.65)
    row.bar = CreateBar(row)
    row.bar:SetPoint("BOTTOMLEFT", 60, 16)
    row.bar:SetPoint("BOTTOMRIGHT", -44, 16)
    row.bar:SetHeight(5)
    -- Borrar la copia, con el icono de quitar del transfigurador: discreto hasta que se le pasa el raton
    local bin = CreateFrame("Button", nil, row)
    bin:SetSize(24, 24)
    bin:SetPoint("TOPRIGHT", -11, -26)
    bin:SetNormalAtlas("transmog-icon-remove")
    bin:SetHighlightAtlas("transmog-icon-remove", "ADD")
    bin:SetAlpha(0.7)
    bin:SetScript("OnClick", function() AskForgetCopy(row) end)
    bin:SetScript("OnEnter", function(self)
        self:SetAlpha(1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.COPY_DELETE)
        GameTooltip:Show()
    end)
    bin:SetScript("OnLeave", function(self)
        self:SetAlpha(0.7)
        GameTooltip:Hide()
    end)
    row.bin = bin
    return row
end

local function Matches(text, query) return text:lower():find(query, 1, true) ~= nil end

local function UpdateCopies(query)
    local n = 0
    for _, copy in ipairs(ns.db.copies.outfits) do
        if query == "" or Matches(copy.name, query) then
            n = n + 1
            local row = GetCard(n)
            row.guid, row.id = COPIES, copy.id
            row:SetPoint("TOPLEFT", 0, -(n - 1) * CARD_HEIGHT)
            SetScenery(row.scenery, copy.class, ROW_WIDTH - 4, CARD_HEIGHT - 10)
            row.icon:SetTexture(ns.OutfitIcon(copy))
            row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            row.name:SetText(ClassColored(copy))
            row.date:SetText(LastSeen(copy, "%s"))
            row.count:SetText(("%d / %d"):format(SetProgress(row.bar, copy)))
            row.selected:SetShown(copy.id == selID)
            row:Show()
        end
    end
    return n
end

local function UpdateList()
    local nHead, nRow, nCard, y = 0, 0, 0, 0
    local query = (search:GetText() or ""):lower()
    local copies = selGUID == COPIES
    if copies then
        nCard = UpdateCopies(query)
        y = nCard * CARD_HEIGHT
    end
    local active = T.GetActiveOutfitID()
    local function Place(row, guid, id)
        row.guid, row.id = guid, id
        row:SetPoint("TOPLEFT", 0, -y)
        row:Show()
        y = y + row:GetHeight()
        return row
    end
    local chars = ns.Characters()
    tip:SetShown(not copies and #chars < 2) -- con dos personajes ya se sabe como va
    for _, entry in ipairs(copies and {} or chars) do
        local guid, char = entry[1], entry[2]
        -- Buscando: los personajes o atuendos que coincidan, ya desplegados
        local all = query == "" or Matches(char.name, query)
        local outfits = {}
        for _, outfit in ipairs(char.outfits) do
            if all or Matches(outfit.name, query) then outfits[#outfits + 1] = outfit end
        end
        if all or #outfits > 0 then
            local opened = open[guid] or query ~= ""
            nHead = nHead + 1
            local head = Place(GetHead(nHead), guid)
            head.icon:SetAtlas("classicon-" .. char.class:lower())
            head.name:SetText(ClassColored(char))
            head.count:SetText(#char.outfits)
            head.arrow:SetAtlas(opened and "questlog-icon-shrink" or "questlog-icon-expand")
            for _, outfit in ipairs(opened and outfits or {}) do
                nRow = nRow + 1
                local row = Place(GetRow(nRow), guid, outfit.id)
                local chosen = guid == selGUID and outfit.id == selID
                local on = guid == ns.myGUID and outfit.id == active
                local sub = on and "|cff20ff20" .. L.WORN_NOW .. "|r" or outfit.sit or ""
                row.icon:SetTexture(ns.OutfitIcon(outfit))
                row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                row.name:SetText(outfit.name)
                row.name:SetFontObject(chosen and "GameFontHighlight" or "GameFontNormal")
                row.name:ClearAllPoints()
                row.name:SetPoint("LEFT", 60, sub ~= "" and 7 or 0)
                row.name:SetPoint("RIGHT", -8, sub ~= "" and 7 or 0)
                row.sub:SetText(sub)
                row.selected:SetShown(chosen)
                row.active:SetShown(on)
            end
            y = y + 4
        end
    end
    for i = nHead + 1, #heads do heads[i]:Hide() end
    for i = nRow + 1, #rows do rows[i]:Hide() end
    for i = nCard + 1, #cards do cards[i]:Hide() end
    list:SetHeight(math.max(1, y))
end

-- ------------------------------------------
-- Boton de ponerselo y avisos
-- ------------------------------------------

local function UpdateFooter(char, outfit)
    local mine = char == ns.me
    local on = mine and outfit ~= nil and T.GetActiveOutfitID() == outfit.id
    local copied = selGUID == COPIES
    local why = "" -- en el centro del visor: por que no hay modelo
    if copied then
        why = not outfit and L.COPIES_EMPTY or ""
    elseif not outfit then
        why = #ns.me.outfits == 0 and L.EMPTY or ""
    elseif not outfit.slots then
        why = mine and not ns.needVendor and L.READING or L.NEED_VENDOR
    end
    hint:SetText(why)
    hint.icon:SetShown(copied and not outfit)
    controls:SetShown(outfit ~= nil and outfit.slots ~= nil)
    note:SetText(outfit and (copied and L.COPY_HINT or not mine and L.ALT_HINT:format(ClassColored(char))) or "")
    note:SetPoint("BOTTOM", 0, copied and 4 or 14)
    title:SetText(outfit and outfit.name or "")
    local who = outfit and ClassColored(char, copied and LOCALIZED_CLASS_NAMES_MALE[char.class])
    subtitle:SetText(not outfit and "" or who .. (on and "  |cff20ff20" .. L.WORN_NOW .. "|r"
        or not mine and "  |cffa0a0a0" .. LastSeen(char, copied and L.COPIED_ON) .. "|r" or ""))
    progress:SetShown(copied and outfit ~= nil)
    if copied and outfit then
        progress.text:SetText(L.COPY_OWNED:format(SetProgress(progress.bar, outfit, Enum.StatusBarInterpolation.ExponentialEaseOut)))
    end
    for i, tab in ipairs(tabs) do tab:SetChecked((i == 2) == copied) end
    panel.back:SetAtlas("dressingroom-background-" .. (char or ns.me).class:lower())
    -- Destello del suelo al ponerselo, como al guardar en el transfigurador
    local active = T.GetActiveOutfitID()
    if on and lastActive and active ~= lastActive then glow.anim:Restart() end
    lastActive = active
    if InCombatLockdown() then return end -- la ventana ya esta cerrada: se pone al reabrirla
    wear:SetShown(outfit ~= nil and mine)
    if outfit and mine then
        wear:SetText(on and L.SHOW_GEAR or L.WEAR)
        wear:SetAttribute("action", on and "clear" or "change")
        wear:SetAttribute("outfit-index", outfit.index)
    end
end

-- Solo textos, lista y botones: el modelo, aparte, para no reiniciar su giro
function ns.Refresh()
    if not frame:IsShown() then return end
    local char, outfit = Selected()
    UpdateList()
    UpdatePieces(outfit)
    UpdateFooter(char, outfit)
end

local shown -- piezas que lleva el modelo, para no repetirlo si no cambian

-- Han cambiado los datos guardados o el atuendo puesto
function ns.OnChanged()
    if not (frame and frame:IsShown()) then return end
    local _, outfit = Selected()
    if not outfit then -- el primero, o el que lleva puesto
        ns.CloseFinder()
        local first
        if selGUID == COPIES then
            first = ns.db.copies.outfits[1]
        else
            selGUID, first = ns.myGUID, ns.FindOutfit(ns.me, T.GetActiveOutfitID()) or ns.me.outfits[1]
        end
        selID = first and first.id
        _, outfit = Selected()
    end
    ns.Refresh()
    local signature = tostring(selGUID) .. tostring(selID) .. ns.Signature(outfit)
    if signature ~= shown then
        shown = signature
        ShowModel()
    end
end

function ns.Toggle()
    if InCombatLockdown() then return ns.Print(L.IN_COMBAT) end
    frame:SetShown(not frame:IsShown())
end

local function SetPage(copies)
    if (selGUID == COPIES) == copies then return end
    search:SetText("")
    search:ClearFocus()
    Select(awayGUID or copies and COPIES or ns.myGUID, awayID)
    list:GetParent():SetVerticalScroll(0)
    Reveal()
end

-- Un atuendo recien copiado: la ventana, abierta en el (en combate no se puede: queda para luego)
function ns.ShowCopy(id)
    Select(COPIES, id)
    if InCombatLockdown() then
        ns.Print(L.COPY_DONE:format(ns.FindOutfit(ns.db.copies, id).name))
    else
        frame:Show()
        list:GetParent():SetVerticalScroll(0)
        Reveal()
        glow.anim:Restart()
    end
end

function ns.ApplyScale()
    if not InCombatLockdown() then frame:SetScale(ns.db.scale) end
end

-- ------------------------------------------
-- Crear la ventana
-- ------------------------------------------

-- Panel oscuro del transfigurador: lista y buscador
local function CreateList()
    local side = CreateFrame("Frame", nil, frame)
    side:SetPoint("TOPLEFT", 2, -21)
    side:SetSize(LIST_WIDTH, HEIGHT - 23)
    local function Back(atlas, sub, h, ...)
        local t = side:CreateTexture(nil, "BACKGROUND", nil, sub)
        t:SetAtlas(atlas)
        if h then t:SetSize(LIST_WIDTH, h) t:SetPoint(...) else t:SetAllPoints() end
        return t
    end
    Back("transmog-outfit-darkbg", 0)
    Back("transmog-outfit-toptexture", 1, 90, "TOP")
    Back("transmog-outfit-bottomtexture", 1, 80, "BOTTOM")
    Back("transmog-outfit-dividerline", 2, 2, "TOP", 0, -46)
    Back("transmog-outfit-darkbg-cornerline", 2, HEIGHT - 23, "TOPRIGHT", 2, 0):SetWidth(6)

    search = CreateFrame("EditBox", nil, side, "SearchBoxTemplate")
    search:SetSize(LIST_WIDTH - 82, 22)
    search:SetPoint("TOPLEFT", 66, -13) -- a la derecha del retrato
    search:SetAutoFocus(false)
    search:SetMaxLetters(24)
    search:HookScript("OnTextChanged", function() if frame:IsShown() then UpdateList() end end)

    local scroll = CreateFrame("ScrollFrame", nil, side, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -52)
    scroll:SetPoint("BOTTOMRIGHT", -24, 52)
    scroll.ScrollBar:ClearAllPoints()
    scroll.ScrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 7, -4)
    scroll.ScrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 7, 4)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    list = CreateFrame("Frame", nil, scroll)
    list:SetSize(ROW_WIDTH, 1)
    scroll:SetScrollChild(list)
    tip = side:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    tip:SetPoint("BOTTOM", 0, 10)
    tip:SetSize(LIST_WIDTH - 28, 36)
end

-- Pestana lateral, la de la ventana de personaje
local function CreateTab(i, text)
    local tab = CreateFrame("Frame", nil, frame, "LargeSideTabButtonTemplate")
    tab:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, -30 - (i - 1) * tab:GetHeight())
    tab.tooltipText = text
    tab:SetCustomOnMouseUpHandler(function(_, button, inside) -- con mando, inside no llega
        if button == "LeftButton" and inside ~= false then SetPage(i == 2) end
    end)
    tabs[i] = tab
    return tab.Icon
end

-- Visor: fondo de la clase, modelo, piezas a los lados y titulo encima
local function CreateViewer()
    panel = CreateFrame("Frame", nil, frame)
    panel:SetPoint("TOPLEFT", LIST_WIDTH + 2, -21)
    panel:SetPoint("BOTTOMRIGHT", -2, 2)
    panel.back = panel:CreateTexture(nil, "BACKGROUND")
    panel.back:SetAllPoints()
    -- Mas oscuro y con los lados en sombra: que destaquen el modelo y las piezas
    local shade = panel:CreateTexture(nil, "BACKGROUND", nil, 1)
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.3)
    for _, point in ipairs({ "LEFT", "RIGHT" }) do
        local t = Atlas(panel, "BACKGROUND", "transmog-outfit-darkbg-gradient", 120, HEIGHT - 23, 2)
        t:ClearAllPoints()
        t:SetPoint(point)
        if point == "RIGHT" then t:SetRotation(math.pi) end
    end
    local foot = panel:CreateTexture(nil, "BACKGROUND", nil, 3)
    foot:SetAtlas("transmog-outfit-bottomtexture")
    foot:SetPoint("BOTTOMLEFT")
    foot:SetPoint("BOTTOMRIGHT")
    foot:SetHeight(110)
    glow = panel:CreateTexture(nil, "ARTWORK")
    glow:SetAtlas("transmog-locationbg-glow")
    glow:SetBlendMode("ADD")
    glow:SetPoint("BOTTOMLEFT")
    glow:SetPoint("BOTTOMRIGHT")
    glow:SetHeight(330)
    glow:SetAlpha(0)
    glow.anim = glow:CreateAnimationGroup()
    for i, step in ipairs({ { 0, 1, 0.3 }, { 1, 0, 0.7 } }) do
        local a = glow.anim:CreateAnimation("Alpha")
        a:SetOrder(i)
        a:SetFromAlpha(step[1])
        a:SetToAlpha(step[2])
        a:SetDuration(step[3])
    end

    scene = CreateFrame("ModelScene", nil, panel, "PanningModelSceneMixinTemplate")
    scene:SetPoint("TOPLEFT", 0, -34)
    scene:SetPoint("BOTTOMRIGHT", 0, 48)

    local over = CreateFrame("Frame", nil, panel) -- encima del modelo
    over:SetAllPoints()
    over:SetFrameLevel(scene:GetFrameLevel() + 10)
    title = over:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOP", 0, -18)
    title:SetWidth(430)
    title:SetWordWrap(false)
    subtitle = over:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    subtitle:SetPoint("TOP", title, "BOTTOM", 0, -6)
    hint = over:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
    hint:SetPoint("CENTER")
    hint:SetWidth(380)
    hint.icon = Atlas(over, "ARTWORK", "transmog-icon-ui", 72)
    hint.icon:ClearAllPoints()
    hint.icon:SetPoint("BOTTOM", hint, "TOP", 0, 18)
    note = over:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    note:SetPoint("BOTTOM", 0, 14)
    note:SetSize(270, 34)
    for i, inv in ipairs(LEFT) do CreatePiece(over, inv, "TOPLEFT", 16, i) end
    for i, inv in ipairs(RIGHT) do CreatePiece(over, inv, "TOPRIGHT", -16, i) end

    -- Copiados: en el sitio del boton de ponerselo, cuantas piezas tienes ya
    progress = CreateFrame("Frame", nil, over)
    progress:SetSize(250, 32)
    progress:SetPoint("BOTTOM", 0, 36)
    local groove = progress:CreateTexture(nil, "BACKGROUND")
    groove:SetAllPoints()
    groove:SetAtlas("common-stat-bar-heavy-bg")
    progress.bar = CreateBar(progress)
    progress.bar:SetPoint("TOPLEFT", 9, -8)
    progress.bar:SetPoint("BOTTOMRIGHT", -9, 9)
    progress.text = progress.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    progress.text:SetPoint("CENTER")

    ns.CreateFinder(over)

    -- Zoom, giro y volver al sitio: los del juego
    controls = CreateFrame("Frame", nil, over, "ModelSceneControlFrameTemplate")
    controls:SetPoint("BOTTOMRIGHT", -8, 14)
    controls:SetModelScene(scene)
    for _, key in ipairs({ "rotateLeftButton", "rotateRightButton" }) do -- con mando no hay "mantener pulsado"
        controls[key]:HookScript("OnClick", function(self)
            if ns.GamepadActive and ns.GamepadActive() then self:RotateStep() end
        end)
    end
    scene.resetCallback = ShowModel
end

function ns.CreateMain()
    frame = CreateFrame("Frame", "TransmogOutfitsForeverFrame", UIParent, "PortraitFrameTemplate")
    ns.frame = frame
    frame:SetSize(WIDTH, HEIGHT)
    local pos = ns.db.pos
    if pos then frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else frame:SetPoint("CENTER") end
    frame:SetTitle(ns.NAME)
    frame:SetPortraitToAsset(ns.ICON)
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetUserPlaced(false) -- la guarda el addon
        local point, _, relative, x, y = self:GetPoint(1)
        ns.db.pos = { point, relative, x, y }
    end)
    frame:Hide()
    tinsert(UISpecialFrames, "TransmogOutfitsForeverFrame") -- Escape la cierra
    ns.GamepadNavFor(frame)
    frame.padGoBack = ns.CloseFinder -- con el buscador de piezas abierto, B lo cierra a el

    CreateList()
    CreateViewer()
    tip:SetText(L.ALTS_TIP)
    local face = CreateTab(1, L.MY_CHARACTERS)
    face:SetSize(50, 50)
    local helm = CreateTab(2, L.COPIES)
    helm:SetAtlas("transmog-icon-ui")
    helm:SetSize(46, 46)
    frame:SetClampRectInsets(0, tabs[1]:GetWidth(), 0, 0) -- las pestanas tampoco se salen de la pantalla

    -- Opciones, junto a la X
    local gear = CreateFrame("Button", nil, frame)
    gear:SetSize(18, 18)
    gear:SetPoint("TOPRIGHT", -26, -2)
    gear:SetFrameLevel(frame.CloseButton:GetFrameLevel())
    gear:SetNormalAtlas("questlog-icon-setting")
    gear:SetHighlightAtlas("questlog-icon-setting", "ADD")
    gear:SetScript("OnClick", function() ns.OpenOptions() end)
    gear:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.OPTIONS_TITLE)
        GameTooltip:Show()
    end)
    gear:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Encoger la ventana al mini ropero (UI/Mini.lua), con el boton de minimizar del juego
    local shrink = CreateFrame("Button", nil, frame)
    shrink:SetSize(22, 22)
    shrink:SetPoint("TOPRIGHT", -47, 0)
    shrink:SetFrameLevel(frame.CloseButton:GetFrameLevel())
    shrink:SetNormalAtlas("RedButton-Condense")
    shrink:SetPushedAtlas("RedButton-Condense-Pressed")
    shrink:SetHighlightAtlas("RedButton-Highlight", "ADD")
    shrink:SetScript("OnClick", function(self)
        ns.ShowMini(self)
        frame:Hide()
    end)
    shrink:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.MINI)
        GameTooltip:AddLine(L.MINI_BUTTON_TOOLTIP, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    shrink:SetScript("OnLeave", function() GameTooltip:Hide() end)

    wear = CreateFrame("Button", "TransmogOutfitsForeverWear", frame, "SharedButtonLargeTemplate,SecureActionButtonTemplate")
    wear:SetSize(230, 34)
    -- Centrado bajo el visor, pero anclado a la ventana: el juego no deja que un boton seguro
    -- dependa de una textura
    wear:SetPoint("BOTTOM", frame, "BOTTOM", LIST_WIDTH / 2, 16)
    wear:SetFrameLevel(panel:GetFrameLevel() + 30)
    wear:RegisterForClicks("AnyUp")
    wear:SetAttribute("useOnKeyDown", false)
    wear:SetAttribute("type", "outfit")
    wear:Hide()

    frame:SetScript("OnShow", function()
        PlaySound(SOUNDKIT.UI_TRANSMOG_OPEN_WINDOW)
        SetPortraitTexture(face, "player")
        face:SetTexCoord(0.03125, 0.96875, 0.03125, 0.96875)
        open[ns.myGUID] = true
        lastActive = nil
        scene:TransitionToModelSceneID(ns.SCENE_ID, CAMERA_TRANSITION_TYPE_IMMEDIATE, CAMERA_MODIFICATION_TYPE_DISCARD, true)
        shown = nil
        ns.OnChanged()
        controls:UpdateLayout() -- el zoom depende de la camara, que ya existe
        if selGUID == ns.myGUID and selID then ns.ReadFirst(selID) end
    end)
    frame:SetScript("OnHide", function()
        PlaySound(SOUNDKIT.UI_TRANSMOG_CLOSE_WINDOW)
        search:SetText("")
        search:ClearFocus()
        ns.CloseFinder()
    end)

    local reopen, waiting
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:RegisterEvent("TRANSMOG_COLLECTION_ITEM_UPDATE")
    frame:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then
            reopen = self:IsShown()
            self:Hide()
        elseif event == "PLAYER_REGEN_ENABLED" then
            if reopen then self:Show() end
            reopen = false
        elseif pending and not waiting and self:IsShown() then
            waiting = true
            C_Timer.After(0.2, function() waiting = false; if pending then Dress() end end)
        end
    end)
    ns.ApplyScale()
end

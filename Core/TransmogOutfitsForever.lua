local ADDON_NAME, ns = ...
local L = ns.L
local T = C_TransmogOutfitInfo

-- ==========================================
-- ATUENDOS GUARDADOS DE TODOS LOS PERSONAJES
-- ==========================================
-- El juego solo da la lista de atuendos (nombre e icono) y las piezas del que se esta
-- "viendo". Para leerlas todas se van viendo uno a uno con ChangeViewedOutfit, que no
-- cambia lo que lleva puesto el personaje. Se guardan por personaje para poder
-- verlos desde los demas.
--
-- TransmogOutfitsForeverDB = {
--     minimap = {}, scale = 1, pos = { punto, punto de la pantalla, x, y },
--     mini = { shown, pinned, vertical, preview, lock, scale, x, y }, -- mini ropero (UI/Mini.lua)
--     chars = { [GUID] = { name, realm, class, raceID, raceFile, sex, seen, outfits = {
--         { id, index, name, icon, sit, slots = { [ranura] = { id, sec, ill, tex, worn, hidden } } } } } },
--     copies = { outfits = { { id, guid, name, class, raceID, raceFile, sex, seen, slots }, ... } },
-- }
-- Una copia (el atuendo de un jugador inspeccionado) es a la vez su atuendo y su personaje.

ns.BRAND = "|cffd597ff"
ns.NAME = "Transmog Outfits Forever"
ns.COPIES = "copies" -- en el sitio del GUID: los atuendos copiados

local APPEARANCE, ILLUSION = Enum.TransmogType.Appearance, Enum.TransmogType.Illusion
local NO_OPTION = Enum.TransmogOutfitSlotOption.None
local HIDDEN = Enum.TransmogOutfitDisplayType.Hidden
local ASSIGNED = Enum.TransmogOutfitDisplayType.Assigned
local SHOULDER, MAINHAND, OFFHAND, RANGED = 3, 16, 17, 18
-- Los datos de un atuendo que no se ha visto en la sesion llegan un poco despues de pedirlo
local SETTLE = 1

-- Ranura del personaje -> ranura del atuendo
ns.SLOTS = {
    { 1, "Head" }, { SHOULDER, "ShoulderRight" }, { 15, "Back" }, { 5, "Chest" }, { 4, "Body" },
    { 19, "Tabard" }, { 9, "Wrist" }, { 10, "Hand" }, { 6, "Waist" }, { 7, "Legs" }, { 8, "Feet" },
    { MAINHAND, "WeaponMainHand" }, { OFFHAND, "WeaponOffHand" }, { RANGED, "WeaponRanged" },
}

function ns.Print(msg) print(ns.BRAND .. ns.NAME .. "|r: " .. msg) end

-- ------------------------------------------
-- Leer las piezas
-- ------------------------------------------

-- Una ranura puede llevar varias apariencias (arma de una mano, de dos...): la que toca con
-- lo que hay equipado, como hace la ventana del juego
-- ponytail: solo se guarda esa; guardar todas si alguien pide ver las demas
local function SlotOption(slot)
    local first
    local equipped = T.GetEquippedSlotOptionFromTransmogSlot(slot)
    for _, option in ipairs(T.GetOptionsForSlot(slot) or {}) do
        if option.enabled then
            if option.type == equipped then return equipped end
            first = first or option.type
        end
    end
    return first or NO_OPTION
end

local function ReadSlot(inv, slot)
    local secondary
    if inv == SHOULDER then -- las hombreras pueden ser distintas
        local link = T.GetLinkedSlotInfo(slot)
        if link then slot, secondary = link.primarySlotInfo.slot, link.secondarySlotInfo.slot end
    end
    local option = SlotOption(slot)
    local info = T.GetViewedOutfitSlotInfo(slot, APPEARANCE, option)
    if not info then return end

    local piece = { id = info.transmogID, tex = info.texture }
    if info.displayType == HIDDEN then
        piece.hidden = true
    elseif info.displayType ~= ASSIGNED then
        piece.worn = true -- sin asignar: se ve lo que lleve puesto
        if piece.id == 0 then
            local item = GetInventoryItemLink("player", inv)
            local _, source = nil, nil
            if item then _, source = C_TransmogCollection.GetItemInfo(item) end
            if not source then return end -- ranura vacia
            piece.id, piece.tex = source, GetInventoryItemTexture("player", inv)
        elseif C_TransmogCollection.IsAppearanceHiddenVisual(piece.id) then
            return -- ranura vacia: el juego da la apariencia invisible (Blizzard_TransmogTemplates.lua)
        end
    end
    if secondary then
        local other = T.GetViewedOutfitSlotInfo(secondary, APPEARANCE, option)
        if other and other.transmogID ~= 0 and other.transmogID ~= piece.id then piece.sec = other.transmogID end
    end
    if inv == MAINHAND or inv == OFFHAND then
        local illusion = T.GetViewedOutfitSlotInfo(slot, ILLUSION, option)
        if illusion and illusion.transmogID ~= 0 then piece.ill = illusion.transmogID end
    end
    return piece
end

function ns.ReadViewed()
    local slots = {}
    for _, s in ipairs(ns.SLOTS) do
        slots[s[1]] = ReadSlot(s[1], Enum.TransmogOutfitSlot[s[2]])
    end
    return slots
end

function ns.FindOutfit(char, id)
    for _, outfit in ipairs(char.outfits) do
        if outfit.id == id then return outfit end
    end
end

-- Las piezas de un atuendo en un texto: para saber si dos son iguales
function ns.Signature(outfit)
    local parts = {}
    for _, s in ipairs(ns.SLOTS) do
        local p = outfit and outfit.slots and outfit.slots[s[1]]
        parts[#parts + 1] = p and table.concat({ p.id, p.sec or 0, p.ill or 0 }, ":") or "-"
    end
    return table.concat(parts, ",")
end

local function Changed()
    if ns.OnChanged then ns.OnChanged() end
    if ns.UpdateMini then ns.UpdateMini() end
end

-- Guarda las piezas del atuendo que se esta viendo, salvo que tenga cambios sin pagar.
-- Devuelve false si el juego no ha dado ninguna.
local function SaveViewed()
    if T.HasPendingOutfitTransmogs() then return true end
    local outfit = ns.FindOutfit(ns.me, T.GetCurrentlyViewedOutfitID())
    local slots = outfit and ns.ReadViewed()
    if not slots or not next(slots) then return false end
    outfit.slots = slots
    Changed()
    return true
end

-- ------------------------------------------
-- Recorrer los atuendos
-- ------------------------------------------
local queue, reading = {}, nil

-- Con la ventana de transfigurar abierta manda ella: solo se guarda lo que el jugador va viendo
local function AtVendor() return TransmogFrame ~= nil and TransmogFrame:IsShown() end

local function ReadNext()
    reading = nil
    if AtVendor() then return end
    local id = table.remove(queue, 1)
    if not id then return end
    local turn = {}
    reading = turn
    turn.id = id
    T.ChangeViewedOutfit(id)
    C_Timer.After(SETTLE, function()
        if reading ~= turn then return end -- se ha pedido otro entretanto
        if AtVendor() then reading = nil return end
        ns.needVendor = T.GetCurrentlyViewedOutfitID() ~= id or not SaveViewed()
        if ns.needVendor then
            -- El juego no deja verlos aqui: se iran guardando en el transfigurador
            reading = nil
            wipe(queue)
            return Changed()
        end
        ReadNext()
    end)
end

-- Lee este atuendo antes que los demas (el que se acaba de elegir en la ventana)
function ns.ReadFirst(id)
    if AtVendor() or (reading and reading.id == id) then return end
    if reading then table.insert(queue, 1, reading.id) end
    for i = #queue, 1, -1 do
        if queue[i] == id then table.remove(queue, i) end
    end
    table.insert(queue, 1, id)
    ReadNext()
end

-- Lista de atuendos del juego -> ns.me.outfits, sin perder las piezas ya leidas
function ns.Sync()
    local list = T.GetOutfitsInfo()
    -- Vacia al entrar, antes de que lleguen los datos: no se borra lo que hubiera
    if not list or #list == 0 then return Changed() end
    local outfits = {}
    for _, info in ipairs(list) do
        if not info.isDisabled then
            local old = ns.FindOutfit(ns.me, info.outfitID)
            outfits[#outfits + 1] = { id = info.outfitID, index = info.playerFacingOutfitIndex,
                name = info.name, icon = info.icon, slots = old and old.slots,
                sit = table.concat(info.situationCategories or {}, ", ") } -- "Ciudad, Mazmorras"...
        end
    end
    table.sort(outfits, function(a, b) return a.index < b.index end)
    ns.me.outfits = outfits
    Changed()
end

-- onlyNew: solo los que no se han leido nunca
function ns.Scan(onlyNew)
    ns.Sync()
    wipe(queue)
    for _, outfit in ipairs(ns.me.outfits) do
        if not (onlyNew and outfit.slots) then queue[#queue + 1] = outfit.id end
    end
    ReadNext()
end

-- ------------------------------------------
-- Personajes
-- ------------------------------------------
local function LoadMe()
    local guid = UnitGUID("player")
    local me = ns.db.chars[guid] or { outfits = {} }
    ns.db.chars[guid] = me
    ns.me, ns.myGUID = me, guid
    me.name, me.realm = UnitName("player"), GetRealmName()
    me.class = select(2, UnitClass("player"))
    local _, raceFile, raceID = UnitRace("player")
    me.raceFile, me.raceID, me.sex = raceFile, raceID, UnitSex("player")
    me.seen = time()
end

-- El personaje actual y despues los demas por nombre: { { guid, char }, ... }
function ns.Characters()
    local list = {}
    for guid, char in pairs(ns.db.chars) do
        if #char.outfits > 0 or guid == ns.myGUID then list[#list + 1] = { guid, char } end
    end
    table.sort(list, function(a, b)
        if (a[1] == ns.myGUID) ~= (b[1] == ns.myGUID) then return a[1] == ns.myGUID end
        if a[2].name ~= b[2].name then return a[2].name < b[2].name end
        return a[1] < b[1]
    end)
    return list
end

function ns.Forget(guid)
    if guid == ns.myGUID then return end
    ns.db.chars[guid] = nil
    Changed()
end

-- ------------------------------------------
-- Atuendos copiados de otros jugadores
-- ------------------------------------------

-- list: C_TransmogCollection.GetInspectItemTransmogInfoList(), lo que se ve en cada ranura. No dice
-- que esta transfigurado: se sabe porque no es la apariencia del objeto que lleva equipado.
function ns.ReadInspected(unit, list)
    local slots = {}
    for _, s in ipairs(ns.SLOTS) do
        local inv = s[1]
        local info, item = list[inv], GetInventoryItemLink(unit, inv)
        local _, source
        if item then _, source = C_TransmogCollection.GetItemInfo(item) end
        local id = info and info.appearanceID or 0
        if id == 0 then id = source or 0 end
        local hidden = id ~= 0 and C_TransmogCollection.IsAppearanceHiddenVisual(id)
        if id ~= 0 and (item or not hidden) then -- sin objeto y sin nada que ver: ranura vacia
            local piece = { id = id, tex = C_TransmogCollection.GetSourceIcon(id),
                hidden = hidden or nil, worn = id == source or nil }
            if inv == SHOULDER and info and info.secondaryAppearanceID ~= 0 and info.secondaryAppearanceID ~= id then
                piece.sec = info.secondaryAppearanceID
            elseif (inv == MAINHAND or inv == OFFHAND) and info and info.illusionID ~= 0 then
                piece.ill = info.illusionID
            end
            slots[inv] = piece
        end
    end
    return slots
end

-- Guarda el atuendo de un jugador inspeccionado. Devuelve su id, o nil si el juego no ha dado nada.
function ns.CopyInspected(unit, list)
    local copy = { guid = UnitGUID(unit), name = GetUnitName(unit, true), class = select(2, UnitClass(unit)),
        sex = UnitSex(unit), seen = time(), slots = ns.ReadInspected(unit, list) }
    if not next(copy.slots) then return end
    local _, raceFile, raceID = UnitRace(unit)
    copy.raceFile, copy.raceID = raceFile, raceID
    local outfits, last = ns.db.copies.outfits, 0
    for i, old in ipairs(outfits) do
        if old.guid == copy.guid and ns.Signature(old) == ns.Signature(copy) then
            copy.id, outfits[i] = old.id, copy -- el mismo otra vez: no se repite
            return copy.id
        end
        last = math.max(last, old.id)
    end
    copy.id = last + 1
    table.insert(outfits, 1, copy) -- el ultimo, arriba
    return copy.id
end

function ns.ForgetCopy(id)
    local outfits = ns.db.copies.outfits
    for i = #outfits, 1, -1 do
        if outfits[i].id == id then table.remove(outfits, i) end
    end
    Changed()
end

-- Tienes esa apariencia? Con este objeto o con otro que de el mismo aspecto
function ns.HasLook(id)
    local info = C_TransmogCollection.GetAppearanceInfoBySource(id)
    if info then return info.appearanceIsCollected end
    return C_TransmogCollection.PlayerHasTransmogItemModifiedAppearance(id)
end

-- ------------------------------------------
-- Eventos, comando y menu de addons
-- ------------------------------------------
local function Later(delay, fn) -- varios avisos seguidos = una sola llamada
    local waiting
    return function()
        if waiting then return end
        waiting = true
        C_Timer.After(delay, function() waiting = false; fn() end)
    end
end
local SaveSoon, ScanSoon = Later(0.1, SaveViewed), Later(1, ns.Scan)
local ScanNewSoon = Later(1, function() ns.Scan(true) end)

local EVENTS = {
    PLAYER_LOGIN = function()
        LoadMe()
        ns.CreateMain()
        ns.CreateMini()
        ns.CreateMinimapButton()
        ns.CreateOptions()
        ns.HookInspect()
        C_Timer.After(5, ns.Scan)
    end,
    TRANSMOG_OUTFITS_CHANGED = ScanNewSoon,       -- comprado, renombrado...
    TRANSMOG_DISPLAYED_OUTFIT_CHANGED = Changed,  -- cambiado de atuendo
    VIEWED_TRANSMOG_OUTFIT_SLOT_REFRESH = SaveSoon,
    VIEWED_TRANSMOG_OUTFIT_SECONDARY_SLOTS_CHANGED = SaveSoon,
    VIEWED_TRANSMOG_OUTFIT_SLOT_SAVE_SUCCESS = SaveSoon,
    PLAYER_INTERACTION_MANAGER_FRAME_HIDE = function(kind)
        if kind == Enum.PlayerInteractionType.Transmogrifier then ScanSoon() end
    end,
}

local events = CreateFrame("Frame")
ns.events = events
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, ...)
    if event ~= "ADDON_LOADED" then return EVENTS[event](...) end
    if ... ~= ADDON_NAME then return end
    self:UnregisterEvent("ADDON_LOADED")
    TransmogOutfitsForeverDB = TransmogOutfitsForeverDB or {}
    ns.db = TransmogOutfitsForeverDB
    ns.db.minimap = ns.db.minimap or {} -- lo rellena LibDBIcon (hide, posicion)
    -- A la izquierda del minimapa: en 225, lo normal de LibDBIcon, se amontonan los de otros addons
    ns.db.minimap.minimapPos = ns.db.minimap.minimapPos or 180
    ns.db.chars = ns.db.chars or {}
    ns.db.copies = ns.db.copies or { outfits = {} }
    ns.db.scale = ns.db.scale or 1
    ns.db.mini = ns.db.mini or { preview = true, scale = 1 }
    for name in pairs(EVENTS) do self:RegisterEvent(name) end
end)

function TransmogOutfitsForever_OnAddonCompartmentClick(_, button)
    if button == "RightButton" then ns.OpenOptions() else ns.Toggle() end
end

BINDING_HEADER_TRANSMOGOUTFITSFOREVER = ns.NAME
BINDING_NAME_TRANSMOGOUTFITSFOREVER_TOGGLE = L.BINDING_TOGGLE

SLASH_TRANSMOGOUTFITSFOREVER1 = "/tof"
SlashCmdList.TRANSMOGOUTFITSFOREVER = function(msg)
    msg = msg:lower()
    if msg:find("^%s*opt") then ns.OpenOptions() elseif msg:find("^%s*mini") then ns.ToggleMini() else ns.Toggle() end
end

local _, ns = ...
local L = ns.L
local T = C_TransmogOutfitInfo

-- ==========================================
-- MINI ROPERO
-- ==========================================
-- Un solo icono, el del atuendo puesto, que se arrastra a cualquier sitio. Al pasarle el raton sale
-- una tira con los atuendos del personaje y se recoge sola; con un clic en el icono se queda fija.
-- Clic en un atuendo: ponerselo; en el que se lleva puesto: volver al equipo.
--
-- A diferencia de la ventana, sigue en pantalla en combate. Cada atuendo es un boton seguro con sus
-- atributos ya puestos, y quien abre y cierra la tira es codigo seguro del juego (_onenter, _onclick
-- y RegisterAutoHide). Lo demas (moverlo, colocar los botones, mostrarlo) el juego no lo deja en
-- combate: Layout lo apunta y lo hace al acabar.

local HEAD, ICON, STEP, PAD = 44, 34, 38, 5 -- con una sola fila, la tira es tan alta como el icono
local PER_LINE = 8
local PREVIEW_WIDTH, PREVIEW_HEIGHT = 210, 320

local SIZES = { 70, 85, 100, 115, 130, 150 } -- en el menu; en las Opciones, de 5 en 5

-- Salen igual en el menu del icono y en las Opciones: hacia donde se despliega y ajustes de si o no
ns.MINI_DIRECTIONS = { { false, "MINI_HORIZONTAL" }, { true, "MINI_VERTICAL" } }
ns.MINI_TOGGLES = { { "preview", "MINI_PREVIEW" }, { "lock", "MINI_LOCK" } }

local head, tray, preview
local buttons = {}
local dirty = false -- falta colocar algo al salir de combate
local moving = false
local lastActive

-- ------------------------------------------
-- Vista previa y textos de ayuda
-- ------------------------------------------

-- Hacia donde hay sitio, segun la mitad de la pantalla en la que este: derecha, abajo
local function Room()
    local x, y = head:GetCenter()
    local scale = head:GetScale()
    return (x or 0) * scale < UIParent:GetWidth() / 2, (y or 0) * scale > UIParent:GetHeight() / 2
end

-- Al lado de la tira (o del icono) que no la tapa: debajo o encima; con la tira vertical, a un lado
local function PlaceBeside(tip, anchor)
    local right, down = Room()
    tip:ClearAllPoints()
    if ns.db.mini.vertical then
        local v = down and "TOP" or "BOTTOM"
        tip:SetPoint(v .. (right and "LEFT" or "RIGHT"), anchor, v .. (right and "RIGHT" or "LEFT"), right and 6 or -6, 0)
    else
        local h = right and "LEFT" or "RIGHT"
        tip:SetPoint((down and "TOP" or "BOTTOM") .. h, anchor, (down and "BOTTOM" or "TOP") .. h, 0, down and -6 or 6)
    end
end

local function OpenTooltip(owner, anchor)
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    PlaceBeside(GameTooltip, anchor)
end

local function HideTips()
    GameTooltip:Hide()
    preview:Hide()
end

local function DressPreview()
    local actor = preview.scene.previousActor
    preview.waiting = actor and preview.outfit.slots and ns.DressActor(actor, preview.outfit.slots) or false
end

local function CreatePreview()
    preview = CreateFrame("Frame", nil, UIParent, "TooltipBackdropTemplate")
    preview:SetSize(PREVIEW_WIDTH, PREVIEW_HEIGHT)
    preview:SetFrameStrata("TOOLTIP")
    preview:SetClampedToScreen(true)
    preview:Hide()
    local w, h = PREVIEW_WIDTH - 8, PREVIEW_HEIGHT - 8
    preview.back = preview:CreateTexture(nil, "BORDER")
    preview.back:SetPoint("TOPLEFT", 4, -4)
    preview.back:SetPoint("BOTTOMRIGHT", -4, 4)
    -- El centro del fondo de la clase, sin deformarlo
    local i = C_Texture.GetAtlasInfo("dressingroom-background-" .. ns.me.class:lower())
    if i then
        local wide = (i.rightTexCoord - i.leftTexCoord) * math.min(1, w / h * i.height / i.width)
        local middle = (i.leftTexCoord + i.rightTexCoord) / 2
        preview.back:SetTexture(i.file)
        preview.back:SetTexCoord(middle - wide / 2, middle + wide / 2, i.topTexCoord, i.bottomTexCoord)
    end
    for _, edge in ipairs({ { "TOP", 0, 0.85 }, { "BOTTOM", 0.85, 0 } }) do -- sombra detras de los textos
        local shade = preview:CreateTexture(nil, "ARTWORK")
        shade:SetPoint(edge[1] .. "LEFT", 4, edge[1] == "TOP" and -4 or 4)
        shade:SetSize(w, 56)
        shade:SetColorTexture(1, 1, 1)
        shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, edge[2]), CreateColor(0, 0, 0, edge[3]))
    end

    preview.scene = CreateFrame("ModelScene", nil, preview, "PanningModelSceneMixinTemplate")
    preview.scene:SetPoint("TOPLEFT", 4, -22)
    preview.scene:SetPoint("BOTTOMRIGHT", -4, 22)
    preview.scene:EnableMouse(false)
    preview.scene:EnableMouseWheel(false)
    local over = CreateFrame("Frame", nil, preview)
    over:SetAllPoints()
    over:SetFrameLevel(preview.scene:GetFrameLevel() + 10)
    preview.name = over:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    preview.name:SetPoint("TOP", 0, -12)
    preview.name:SetWidth(w - 12)
    preview.name:SetWordWrap(false)
    preview.action = over:CreateFontString(nil, "ARTWORK", "GameFontGreenSmall")
    preview.action:SetPoint("BOTTOM", 0, 12)
    preview.action:SetWidth(w - 12)

    preview:SetScript("OnShow", function(self)
        self.scene:TransitionToModelSceneID(ns.SCENE_ID, CAMERA_TRANSITION_TYPE_IMMEDIATE, CAMERA_MODIFICATION_TYPE_DISCARD, true)
        ns.LoadActor(self.scene, ns.me)
    end)
    preview:RegisterEvent("TRANSMOG_COLLECTION_ITEM_UPDATE")
    local soon = false
    preview:SetScript("OnEvent", function(self)
        if soon or not (self.waiting and self:IsShown()) then return end
        soon = true
        C_Timer.After(0.2, function()
            soon = false
            if self.waiting and self:IsShown() then DressPreview() end
        end)
    end)
end

local function OutfitEnter(self)
    self.over:Show()
    if moving then return end
    local outfit = ns.FindOutfit(ns.me, self.id)
    if not outfit then return end
    local action = T.GetActiveOutfitID() == outfit.id and L.SHOW_GEAR or L.WEAR
    if ns.db.mini.preview and outfit.slots then
        preview.outfit = outfit
        PlaceBeside(preview, tray)
        preview:Show() -- el cuerpo se carga una vez; de un atuendo a otro solo cambia la ropa
        preview.name:SetText(outfit.name)
        preview.action:SetText(action)
        DressPreview()
    else
        OpenTooltip(self, tray)
        GameTooltip:SetText(outfit.name)
        if outfit.sit and outfit.sit ~= "" then GameTooltip:AddLine(outfit.sit, 0.8, 0.8, 0.8, true) end
        GameTooltip:AddLine(action, 0, 1, 0)
        GameTooltip:Show()
    end
end

local function HeadEnter(self)
    self.over:Show()
    if moving then return end
    local outfit = ns.FindOutfit(ns.me, T.GetActiveOutfitID())
    OpenTooltip(self, self)
    GameTooltip:SetText(outfit and outfit.name or ns.BRAND .. ns.NAME .. "|r")
    if #ns.me.outfits == 0 then GameTooltip:AddLine(L.EMPTY, 1, 1, 1, true) end
    GameTooltip:AddLine(L.MINI_CLICK, 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(L.MM_RIGHT, 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
end

-- ------------------------------------------
-- Moverlo
-- ------------------------------------------

local function StartMoving()
    if ns.db.mini.lock or InCombatLockdown() then return end
    moving = true
    HideTips()
    head:StartMoving()
end

local function StopMoving()
    if not moving then return end
    moving = false
    head:StopMovingOrSizing()
    head:SetUserPlaced(false) -- la guarda el addon
    local x, y = head:GetCenter()
    ns.db.mini.x, ns.db.mini.y = x * head:GetScale(), y * head:GetScale()
    ns.LayoutMini()
    -- Al moverse, el juego deja de vigilar la tira: se vuelve a abrir para que se recoja sola
    if tray:IsShown() then head:Execute(head:GetAttribute("_onenter")) end
end

-- ------------------------------------------
-- Crear los botones
-- ------------------------------------------

-- El dibujo va en un marco aparte, sin proteger: se puede animar y cambiar en combate
local function CreateArt(button, size, border, active)
    local art = CreateFrame("Frame", nil, button)
    art:SetAllPoints()
    local function Layer(layer, atlas, s, sub)
        local t = art:CreateTexture(nil, layer, nil, sub)
        if atlas then t:SetAtlas(atlas) end
        t:SetSize(s, s)
        t:SetPoint("CENTER")
        return t
    end
    button.icon = Layer("BACKGROUND", nil, size * 0.84)
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    Layer("BORDER", border, size)
    if active then button.active = Layer("ARTWORK", active, size * 1.05) end
    button.over = Layer("OVERLAY", border, size)
    button.over:SetBlendMode("ADD")
    button.over:Hide()

    button.pop = art:CreateAnimationGroup()
    button.pop:SetToFinalAlpha(true)
    local fade, grow = button.pop:CreateAnimation("Alpha"), button.pop:CreateAnimation("Scale")
    fade:SetFromAlpha(0)
    fade:SetToAlpha(1)
    grow:SetScaleFrom(1.5, 1.5)
    grow:SetScaleTo(1, 1)
    button.steps = { fade, grow }
    for _, a in ipairs(button.steps) do
        a:SetDuration(0.18)
        a:SetSmoothing("OUT")
    end
    button:RegisterForDrag("LeftButton") -- se arrastra de cualquier parte
    button:SetScript("OnDragStart", StartMoving)
    button:SetScript("OnDragStop", StopMoving)
    button:HookScript("OnLeave", function(self)
        self.over:Hide()
        HideTips()
    end)
end

local function GetButton(i)
    if buttons[i] then return buttons[i] end
    local b = CreateFrame("Button", nil, tray, "SecureActionButtonTemplate")
    b:SetSize(ICON, ICON)
    b:RegisterForClicks("LeftButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type", "outfit")
    b:SetAttribute("action", "toggle") -- el que ya se lleva puesto, lo quita
    CreateArt(b, ICON + 4, "transmog-outfit-spellframe", "transmog-outfit-spellframe-active")
    for _, a in ipairs(b.steps) do a:SetStartDelay((i - 1) % PER_LINE * 0.03) end
    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints()
    b.cooldown:SetDrawBling(false)
    b.cooldown:SetHideCountdownNumbers(true)
    b:HookScript("OnEnter", OutfitEnter)
    b:HookScript("PostClick", function() PlaySound(SOUNDKIT.UI_TRANSMOG_ITEM_CLICK) end)
    buttons[i] = b
    return b
end

-- El juego no deja cambiarse dos veces seguidas: la misma espera que pinta el transfigurador
local function UpdateCooldown()
    local left = C_Spell.GetSpellCooldownDuration(Constants.TransmogOutfitDataConsts.EQUIP_TRANSMOG_OUTFIT_MANUAL_SPELL_ID, true)
    for _, b in ipairs(buttons) do
        if left then b.cooldown:SetCooldownFromDurationObject(left) else b.cooldown:Clear() end
    end
end

-- ------------------------------------------
-- Colocar y refrescar
-- ------------------------------------------

function ns.LayoutMini()
    if InCombatLockdown() then
        dirty = true
        return
    end
    dirty = false
    local db = ns.db.mini
    local scale = db.scale
    head:SetScale(scale)
    head:ClearAllPoints()
    if db.x then
        head:SetPoint("CENTER", UIParent, "BOTTOMLEFT", db.x / scale, db.y / scale)
    else
        head:SetPoint("CENTER")
    end
    head:SetShown(db.shown == true)

    local right, down = Room()
    local v, h = down and "TOP" or "BOTTOM", right and "LEFT" or "RIGHT"
    local n = #ns.me.outfits
    for i, outfit in ipairs(ns.me.outfits) do
        local b = GetButton(i)
        local col, row = (i - 1) % PER_LINE, math.floor((i - 1) / PER_LINE)
        if db.vertical then col, row = row, col end
        b.id = outfit.id
        b:SetAttribute("outfit-index", outfit.index)
        b:ClearAllPoints()
        b:SetPoint(v .. h, (right and 1 or -1) * (PAD + col * STEP), (down and -1 or 1) * (PAD + row * STEP))
        b:Show()
    end
    for i = n + 1, #buttons do buttons[i]:Hide() end

    local long, lines = math.min(n, PER_LINE), math.ceil(n / PER_LINE)
    if db.vertical then long, lines = lines, long end
    tray:SetSize(math.max(1, long * STEP - STEP + ICON + PAD * 2), math.max(1, lines * STEP - STEP + ICON + PAD * 2))
    tray:SetAlpha(n > 0 and 1 or 0)
    tray:ClearAllPoints()
    if db.vertical then
        tray:SetPoint(v .. h, head, (down and "BOTTOM" or "TOP") .. h)
    else
        tray:SetPoint(v .. h, head, v .. (right and "RIGHT" or "LEFT"))
    end
end

-- Han cambiado los atuendos o el que se lleva puesto
function ns.UpdateMini()
    if not head then return end
    if not moving then ns.LayoutMini() end
    local active = T.GetActiveOutfitID()
    local worn = ns.FindOutfit(ns.me, active)
    head.icon:SetTexture(worn and ns.OutfitIcon(worn) or ns.ICON)
    for _, b in ipairs(buttons) do
        local outfit = ns.FindOutfit(ns.me, b.id)
        if outfit then b.icon:SetTexture(ns.OutfitIcon(outfit)) end
        b.active:SetShown(b.id == active)
    end
    if lastActive and lastActive ~= active then head.pop:Restart() end
    lastActive = active
end

function ns.SetMini(key, value)
    ns.db.mini[key] = value
    ns.UpdateMini()
end

-- from: el boton de la ventana. La primera vez sale justo ahi, como si la ventana se encogiera.
function ns.ShowMini(from)
    local db = ns.db.mini
    if from and not db.x then
        local x, y = from:GetCenter()
        local scale = from:GetEffectiveScale() / UIParent:GetEffectiveScale()
        db.x, db.y = x * scale, y * scale
    end
    ns.SetMini("shown", true)
    head.pop:Restart()
end

function ns.ToggleMini()
    if InCombatLockdown() then return ns.Print(L.IN_COMBAT) end
    if ns.db.mini.shown then ns.SetMini("shown", false) else ns.ShowMini() end
end

function ns.ResetMini()
    ns.db.mini = { preview = true, scale = 1 }
    if not InCombatLockdown() then
        head:SetAttribute("pinned", nil)
        tray:Hide()
    end
    ns.UpdateMini()
end

local function OpenMenu()
    MenuUtil.CreateContextMenu(head, function(_, root)
        root:CreateTitle(L.MINI)
        root:CreateButton(L.MINI_OPEN, ns.Toggle)
        root:CreateDivider()
        for _, way in ipairs(ns.MINI_DIRECTIONS) do
            root:CreateRadio(L[way[2]], function() return (ns.db.mini.vertical == true) == way[1] end,
                function() ns.SetMini("vertical", way[1]) end)
        end
        local sizes = root:CreateButton(L.MINI_SCALE)
        for _, percent in ipairs(SIZES) do
            sizes:CreateRadio(percent .. "%", function() return math.floor(ns.db.mini.scale * 100 + 0.5) == percent end,
                function() ns.SetMini("scale", percent / 100) end)
        end
        root:CreateDivider()
        for _, toggle in ipairs(ns.MINI_TOGGLES) do
            local key = toggle[1]
            root:CreateCheckbox(L[toggle[2]], function() return ns.db.mini[key] == true end,
                function() ns.SetMini(key, not ns.db.mini[key]) end)
        end
        root:CreateDivider()
        root:CreateButton(L.OPTIONS_TITLE, function() ns.OpenOptions() end)
        root:CreateButton(L.MINI_HIDE, ns.ToggleMini)
    end)
end

-- ------------------------------------------
-- Crearlo
-- ------------------------------------------

function ns.CreateMini()
    head = CreateFrame("Button", "TransmogOutfitsForeverMini", UIParent, "SecureHandlerClickTemplate,SecureHandlerEnterLeaveTemplate")
    head:SetSize(HEAD, HEAD)
    head:SetFrameStrata("MEDIUM")
    head:SetMovable(true)
    head:SetClampedToScreen(true)
    head:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    head:Hide()
    CreateArt(head, HEAD + 6, "transmog-gearslot-transmogrified")

    tray = CreateFrame("Frame", nil, head, "SecureFrameTemplate")
    tray:Hide()
    local back = tray:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetAtlas("transmog-outfit-card")
    tray:SetScript("OnShow", function()
        UpdateCooldown()
        for _, b in ipairs(buttons) do b.pop:Restart() end
    end)
    tray:SetScript("OnHide", HideTips)

    head:SetFrameRef("tray", tray)
    head:SetAttribute("pinned", ns.db.mini.pinned)
    head:SetAttribute("_onenter", [[
        if self:GetAttribute("pinned") then return end
        local tray = self:GetFrameRef("tray")
        tray:Show()
        tray:RegisterAutoHide(0.4)
        tray:AddToAutoHide(self)
    ]])
    head:SetAttribute("_onclick", [[
        if button ~= "LeftButton" then return end
        local tray = self:GetFrameRef("tray")
        local pinned = not self:GetAttribute("pinned")
        self:SetAttribute("pinned", pinned)
        if pinned then
            tray:UnregisterAutoHide()
            tray:Show()
        else
            tray:Hide()
        end
        self:CallMethod("OnPin", pinned)
    ]])
    function head:OnPin(pinned) ns.db.mini.pinned = pinned or nil end
    head:HookScript("OnEnter", HeadEnter)
    head:HookScript("OnClick", function(_, button)
        HideTips()
        if button == "RightButton" then OpenMenu() else PlaySound(SOUNDKIT.UI_TRANSMOG_GEAR_SLOT_CLICK) end
    end)
    CreatePreview()

    head:RegisterEvent("PLAYER_REGEN_DISABLED")
    head:RegisterEvent("PLAYER_REGEN_ENABLED")
    head:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    head:HookScript("OnEvent", function(_, event)
        if event == "SPELL_UPDATE_COOLDOWN" then
            if tray:IsVisible() then UpdateCooldown() end
        elseif event == "PLAYER_REGEN_DISABLED" then
            StopMoving() -- en combate ya no dejaria soltarlo
        elseif dirty then
            ns.UpdateMini()
        end
    end)
    ns.UpdateMini()
    if ns.db.mini.pinned then tray:Show() end
end

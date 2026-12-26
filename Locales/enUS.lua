local ADDON_NAME, ns = ...

-- ==========================================
-- IDIOMA POR DEFECTO (enUS / enGB)
-- ==========================================
-- Este fichero define TODAS las claves. Los demas Locales/<idioma>.lua se
-- cargan despues y sobrescriben las suyas; lo que falte se queda en ingles.

local L = ns.L or {}
ns.L = L

L["VERSION"] = "Version:"
L["AUTHOR"] = "Author:"
L["LINKS"] = "Links"
L["COMMANDS"] = "Commands"
L["SELECT"] = "Select"
L["SELECT_TOOLTIP"] = "Selects the whole link so you can copy it with Ctrl+C. WoW does not let addons write to the clipboard, so the last step is yours."
L["GENERAL"] = "General"
L["DEFAULTS"] = "Reset to defaults"
L["MINIMAP_HEADER"] = "Minimap"
L["SHOW_MINIMAP"] = "Minimap button"
L["SHOW_MINIMAP_TOOLTIP"] = "Shows the button on the minimap. Left click opens the window, right click the options."
L["MM_LEFT"] = "Left click: open or close"
L["MM_RIGHT"] = "Right click: options"
L["IN_COMBAT"] = "can't be opened in combat."
L["PAD_MOVE"] = "Move"
L["PAD_SELECT"] = "Select"
L["PAD_TOGGLE"] = "Tick"
L["PAD_CLOSE"] = "Close"
L["PAD_BACK"] = "Back"
L["PAD_CLOSE_MENU"] = "Close menu"
L["PAD_SCROLL"] = "Scroll"
L["ABOUT_DESC"] = "See the saved transmog outfits of all your characters in 3D and change yours anywhere, without going to the transmogrifier. Log in once with each character and their outfits stay saved here."
L["CMD_TOGGLE"] = "Opens or closes the window."
L["CMD_OPTIONS"] = "Opens the options."
L["BINDING_TOGGLE"] = "Open or close the window"
L["OPTIONS_TITLE"] = "Transmog Outfits Forever Options"
L["WINDOW"] = "Window"
L["SCALE"] = "Window size"
L["SCALE_TOOLTIP"] = "Makes the window bigger or smaller."
L["DEFAULTS_TOOLTIP"] = "Shows the minimap button again and restores the window size."
L["WEAR"] = "Wear outfit"
L["SHOW_GEAR"] = "Show my gear"
L["WORN_NOW"] = "Wearing it now"
L["EMPTY"] = "You have no saved outfits yet. Create them at a transmogrifier."
L["READING"] = "Reading the pieces..."
L["NEED_VENDOR"] = "Pieces not read yet. Open a transmogrifier with this character and click each outfit once."
L["ALT_HINT"] = "To wear it, log in with %s."
L["ALTS_TIP"] = "Log in once with each character to see their outfits here."
L["PIECE_WORN"] = "Not assigned: shows whatever is equipped."
L["PIECE_HIDDEN"] = "Hidden"
L["WEAPON_TOGGLE"] = "Click: show this weapon on the model"
L["ROW_TOOLTIP"] = "Click: preview. Drag: put it on your action bar."
L["CHAR_TOOLTIP"] = "Right click: forget this character"
L["LAST_SEEN"] = "Last read: %s"
L["DELETE_CONFIRM"] = "Forget the outfits of %s? They come back the next time you log in with that character."

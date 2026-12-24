-- ForeverTouch: its texts in the game client's language. Own code, after the way ConsolePort
-- 3.3.20 does it (ConsolePort/Utils/Locale.lua and ConsolePort/Locale/*.lua): English is the base,
-- each language overrides the texts it has, and a missing text falls back to English. ConsolePort
-- loads one file per language through the .toc's [TextLocale] token; ForeverTouch has few texts,
-- so both languages live here and GetLocale() picks one.
-- No frames are created here, so tests/test_forever_touch.lua can load it outside the game.
local _, ns = ...
ns = ns or {}

local Locale = {}
ns.Locale = Locale

-- Command words stay as typed (/ft on, off, reset); every command has an English and a Spanish
-- name (Layout.lua COMMANDS), so each language's help names its own.
Locale.enUS = {
	BINDING_UP = "Camera up",
	BINDING_DOWN = "Camera down",
	BINDING_LEFT = "Camera left (no turning)",
	BINDING_RIGHT = "Camera right (no turning)",

	AFTER_COMBAT = "this will be applied when combat ends.",
	ROUND_UNAVAILABLE = "round look not available: %s",
	NO_GAME_MENU = "can't find the game menu button; use Esc.",
	OUT_OF_COMBAT_ONLY = "this button only works out of combat now.",
	STEP_ERROR = "error applying %s: %s",
	LOADING = "still loading, try again in a few seconds.",
	IMITO = "the WoW Imito addons are also on and draw their own buttons; turn them off in the AddOns list to use ForeverTouch.",

	TITLE_MOVER = "ForeverTouch: drag the buttons with your finger",
	TITLE = "ForeverTouch",
	TAB_MOVER = "Move",
	TAB_OPTIONS = "Options",
	TAB_ADVANCED = "Advanced",
	BUTTON_UNDO = "Undo",
	BUTTON_RESET = "Reset",
	BUTTON_DONE = "Done",
	MOVER_RING = "Buttons",
	MOVER_ROW = "Menu",
	MOVER_TOOLBAR = "Menu and bags",
	NOTHING_TO_UNDO = "nothing to undo.",
	NO_EDIT_IN_COMBAT = "you can't move things in combat.",
	EDITOR_OFF = "the addon is off; use /ft on to move the buttons.",
	EDITOR_HINT = "drag the buttons or the green boxes; tap Done when you finish.",
	EDITOR_COMBAT = "editor closed for combat; what you already moved stays.",
	EDITOR_DONE = "done. The game saves the changes when you leave through its menu, log out or /reload; if you close it from the launcher, they are lost.",

	YES = "Yes",
	NO = "No",
	CONFIRM = "Sure? Tap again",
	ROW_SIZE = "Button size",
	ROW_CAMERA = "Camera stick",
	ROW_SPEED = "Camera speed",
	ROW_MINIMAP = "Minimap button",
	ROW_TOOLTIPS = "Tooltips",
	TIP_OFF = "off",
	TIP_NOCOMBAT = "no combat",
	TIP_ALWAYS = "always",
	TIP_TARGET = "Target the nearest enemy",
	TIP_BAGS = "Bags",
	TIP_MAP = "World map",
	ROW_ROUND = "Round buttons (with /reload)",
	ROW_EFFECTS = "Test the proc glow",
	ROW_RESET = "Factory settings",
	BUTTON_RESET_ALL = "Reset everything",
	RESET_WARNING = "this also erases where you placed every button, and Undo can't bring it back; tap again to go on.",
	ROW_OFF = "Turn ForeverTouch off (reloads)",
	BUTTON_OFF = "Turn off",
	CAMERA_TURN = "turn",
	CAMERA_ORBIT = "orbit",
	CAMERA_OFF = "off",

	RELOAD_TO_APPLY = "type /reload to apply it.",
	NOT_ROUND = "the buttons are not round (/ft round on and /reload).",
	RESET_DONE = "factory settings restored.",
	OFF_RELOAD = "turned off; reloading the interface to give Blizzard's bars back.",
	ON = "turned on.",
	OFF = "turned off.",
	SCALE_NOW = "current scale %.2f.",
	SCALE_SET = "scale %.2f.",
	CAMERA_MODE = "camera mode: %s (use turn, orbit or off).",
	CAMERA_SET = "camera: %s.",
	SPEED_NOW = "current speed %.1f.",
	SPEED_SET = "camera speed %.1f.",
	EFFECTS_ON = "proc glow on for the buttons; /ft effects again turns it off.",
	EFFECTS_OFF = "test glow off.",
	MINIMAP_HIDDEN = "minimap button hidden; /ft minimap shows it again.",
	MINIMAP_SHOWN = "minimap button shown.",

	BAGS_TITLE = "%s's bags",
	BAGS_SIZE = "Size",
	BAGS_COLUMNS = "Columns",
	BAGS_ON = "all bags in one window; /ft bags again gives the game's own back.",
	BAGS_OFF = "bags as the game shows them, the next time you open them; /ft bags again puts them in one window.",
	BAGS_RESET = "bags back to their first size and place.",
	BAGS_COMBAT = "that waits until combat ends.",
	BAGS_GAMEPAD = "with the game's gamepad interface the bags stay as the game draws them.",
	BAGS_BAGNON = "Bagnon is on, so the bags are Bagnon's.",
	BAGS_MISSING = "can't find the game's bag window.",

	HELP_ONOFF = "|cffffff00/ft on|r or |cffffff00/ft off|r: show or hide the touch buttons (off reloads the interface and gives Blizzard's bars back).",
	HELP_TOOLBAR = "Bottom: tap the experience bar (the thin golden bar at max level) to see the menu and the bags; they hide a second after you tap elsewhere.",
	HELP_EDIT = "|cffffff00/ft edit|r (or ForeverTouch's round button on the minimap, or its entry in the AddOns button): opens the editor to drag each button; |cffffff00/ft lock|r closes it.",
	HELP_MINIMAP = "|cffffff00/ft minimap|r: hides or shows the minimap button (drag it along the edge to move it).",
	HELP_OPTIONS = "|cffffff00/ft options|r: opens the editor on the Options tab (size, camera, minimap button, tooltips); Advanced has round buttons, a test glow and factory settings.",
	HELP_SCALE = "|cffffff00/ft scale 1.2|r: size (%.1f to %.1f).",
	HELP_CAMERA = "|cffffff00/ft camera turn|r, |cffffff00orbit|r or |cffffff00off|r: what the camera stick does.",
	HELP_SPEED = "|cffffff00/ft speed 1.5|r: camera speed.",
	HELP_ROUND = "|cffffff00/ft round on|r or |cffffff00off|r: round or square buttons (with /reload).",
	HELP_EFFECTS = "|cffffff00/ft effects|r: shows or hides the proc glow on every button, to see it without waiting for a proc.",
	HELP_BAGS = "|cffffff00/ft bags|r: all bags in one window, or the game's own; drag its title to move it, and its gear changes the size; |cffffff00/ft bags reset|r: its first size and place.",
	HELP_RESET = "|cffffff00/ft reset|r: back to the factory place and size.",
}

Locale.esES = {
	BINDING_UP = "Cámara arriba",
	BINDING_DOWN = "Cámara abajo",
	BINDING_LEFT = "Cámara izquierda (sin girar)",
	BINDING_RIGHT = "Cámara derecha (sin girar)",

	AFTER_COMBAT = "se aplicará al salir de combate.",
	ROUND_UNAVAILABLE = "aspecto redondo no disponible: %s",
	NO_GAME_MENU = "no encuentro el botón del menú del juego; usa Esc.",
	OUT_OF_COMBAT_ONLY = "ahora este botón solo funciona fuera de combate.",
	STEP_ERROR = "error al aplicar %s: %s",
	LOADING = "todavía cargando, prueba en unos segundos.",
	IMITO = "los addons de WoW Imito también están activos y dibujan sus propios botones; desactívalos en la lista de AddOns para usar ForeverTouch.",

	TITLE_MOVER = "ForeverTouch: arrastra los botones con el dedo",
	TITLE = "ForeverTouch",
	TAB_MOVER = "Mover",
	TAB_OPTIONS = "Opciones",
	TAB_ADVANCED = "Avanzado",
	BUTTON_UNDO = "Deshacer",
	BUTTON_RESET = "Restablecer",
	BUTTON_DONE = "Listo",
	MOVER_RING = "Botones",
	MOVER_ROW = "Menú",
	MOVER_TOOLBAR = "Menú y bolsas",
	NOTHING_TO_UNDO = "no hay nada que deshacer.",
	NO_EDIT_IN_COMBAT = "no se puede mover en combate.",
	EDITOR_OFF = "el addon está desactivado; usa /ft on para mover los botones.",
	EDITOR_HINT = "arrastra los botones o los recuadros verdes; toca Listo al terminar.",
	EDITOR_COMBAT = "editor cerrado por el combate; lo que ya moviste se queda.",
	EDITOR_DONE = "listo. El juego guarda los cambios al salir desde su menú, al cerrar sesión o con /reload; si lo cierras desde el launcher, se pierden.",

	YES = "Sí",
	NO = "No",
	CONFIRM = "¿Seguro? Otra vez",
	ROW_SIZE = "Tamaño de los botones",
	ROW_CAMERA = "Stick de cámara",
	ROW_SPEED = "Velocidad de la cámara",
	ROW_MINIMAP = "Botón del minimapa",
	ROW_TOOLTIPS = "Textos de ayuda",
	TIP_OFF = "no",
	TIP_NOCOMBAT = "sin combate",
	TIP_ALWAYS = "siempre",
	TIP_TARGET = "Seleccionar al enemigo más cercano",
	TIP_BAGS = "Bolsas",
	TIP_MAP = "Mapa del mundo",
	ROW_ROUND = "Botones redondos (con /reload)",
	ROW_EFFECTS = "Probar el brillo de proc",
	ROW_RESET = "Valores de fábrica",
	BUTTON_RESET_ALL = "Restablecer todo",
	RESET_WARNING = "esto también borra dónde colocaste cada botón, y Deshacer no lo recupera; toca otra vez para seguir.",
	ROW_OFF = "Quitar ForeverTouch (recarga)",
	BUTTON_OFF = "Desactivar",
	CAMERA_TURN = "girar",
	CAMERA_ORBIT = "orbitar",
	CAMERA_OFF = "no",

	RELOAD_TO_APPLY = "escribe /reload para aplicarlo.",
	NOT_ROUND = "los botones no son redondos (/ft redondo on y /reload).",
	RESET_DONE = "valores de fábrica restaurados.",
	OFF_RELOAD = "desactivado; recargando la interfaz para devolver las barras de Blizzard.",
	ON = "activado.",
	OFF = "desactivado.",
	SCALE_NOW = "escala actual %.2f.",
	SCALE_SET = "escala %.2f.",
	CAMERA_MODE = "modo de cámara: %s (usa girar, orbitar u off).",
	CAMERA_SET = "cámara: %s.",
	SPEED_NOW = "velocidad actual %.1f.",
	SPEED_SET = "velocidad de cámara %.1f.",
	EFFECTS_ON = "brillo de proc encendido en los botones; /ft efectos otra vez lo apaga.",
	EFFECTS_OFF = "brillo de prueba apagado.",
	MINIMAP_HIDDEN = "botón del minimapa oculto; /ft minimapa lo vuelve a mostrar.",
	MINIMAP_SHOWN = "botón del minimapa visible.",

	BAGS_TITLE = "Bolsas de %s",
	BAGS_SIZE = "Tamaño",
	BAGS_COLUMNS = "Columnas",
	BAGS_ON = "todas las bolsas en una ventana; /ft bolsas otra vez devuelve las del juego.",
	BAGS_OFF = "bolsas como las muestra el juego, la próxima vez que las abras; /ft bolsas otra vez las junta en una ventana.",
	BAGS_RESET = "bolsas con el tamaño y el sitio del principio.",
	BAGS_COMBAT = "eso espera a que termine el combate.",
	BAGS_GAMEPAD = "con la interfaz de mando del juego, las bolsas se quedan como las dibuja el juego.",
	BAGS_BAGNON = "Bagnon está activo, así que las bolsas son las de Bagnon.",
	BAGS_MISSING = "no encuentro la ventana de bolsas del juego.",

	HELP_ONOFF = "|cffffff00/ft on|r o |cffffff00/ft off|r: mostrar u ocultar los botones táctiles (off recarga la interfaz y devuelve las barras de Blizzard).",
	HELP_TOOLBAR = "Abajo: toca la barra de experiencia (la barrita dorada al nivel máximo) para ver el menú y las bolsas; se esconden un segundo después de tocar fuera.",
	HELP_EDIT = "|cffffff00/ft mover|r (o el botón redondo de ForeverTouch en el minimapa, o su entrada en el botón de AddOns): abre el editor para arrastrar cada botón; |cffffff00/ft fijar|r lo cierra.",
	HELP_MINIMAP = "|cffffff00/ft minimapa|r: oculta o muestra el botón del minimapa (se arrastra por el borde para cambiarlo de sitio).",
	HELP_OPTIONS = "|cffffff00/ft opciones|r: abre el editor en la pestaña Opciones (tamaño, cámara, botón del minimapa, textos de ayuda); Avanzado tiene botones redondos, brillo de prueba y valores de fábrica.",
	HELP_SCALE = "|cffffff00/ft escala 1.2|r: tamaño (%.1f a %.1f).",
	HELP_CAMERA = "|cffffff00/ft camara girar|r, |cffffff00orbitar|r u |cffffff00off|r: qué hace el stick de cámara.",
	HELP_SPEED = "|cffffff00/ft velocidad 1.5|r: velocidad de la cámara.",
	HELP_ROUND = "|cffffff00/ft redondo on|r u |cffffff00off|r: botones redondos o cuadrados (con /reload).",
	HELP_EFFECTS = "|cffffff00/ft efectos|r: muestra u oculta el brillo de proc en todos los botones, para verlo sin esperar un proc.",
	HELP_BAGS = "|cffffff00/ft bolsas|r: todas las bolsas en una ventana, o las del juego; arrastra su título para moverla, y su engranaje cambia el tamaño; |cffffff00/ft bolsas reset|r: su tamaño y su sitio del principio.",
	HELP_RESET = "|cffffff00/ft reset|r: volver a la posición y el tamaño de fábrica.",
}

-- Latin American Spanish clients use the Spanish texts (ConsolePort keeps esMX as its own file;
-- ForeverTouch's texts read the same in both).
Locale.ALIASES = { esMX = "esES" }

-- The help lines, in the order /ft shows them.
Locale.HELP = { "HELP_ONOFF", "HELP_TOOLBAR", "HELP_EDIT", "HELP_MINIMAP", "HELP_OPTIONS", "HELP_SCALE",
	"HELP_CAMERA", "HELP_SPEED", "HELP_ROUND", "HELP_EFFECTS", "HELP_BAGS", "HELP_RESET" }

-- The texts for a client language: its own, then English, then the key itself, so a missing
-- text never shows as nothing.
function Locale.For(code)
	local own = Locale[Locale.ALIASES[code] or code]
	if type(own) ~= "table" or own == Locale.ALIASES or own == Locale.HELP then own = nil end
	return setmetatable({}, { __index = function(_, key)
		return (own and own[key]) or Locale.enUS[key] or key
	end })
end

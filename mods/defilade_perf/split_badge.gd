extends CanvasLayer
## Split badge: a small line at the top of the window, under the match clock, that says whether the battle runs in its own process.
## Read-only: it reads the game's own split state (MpSplit.i, SoloSplit.i, Net) and asks MpSplit.wanted_lobby in a
## lobby. Checked once a second; hidden in the menus.
##
##   in a battle  SPLIT ON      the multiplayer split runs the battle in its own process (MpSplit.i.active)
##                SOLO SPLIT ON the single-player split does (SoloSplit.i.child_pid)
##                SPLIT OFF     this window runs the battle itself
##                (grey)        the battle runs on another player's PC
##   in a lobby   SPLIT READY / NO SPLIT and why, or that the battle runs on another PC

const MP_SPLIT := "res://scripts/core/mp_split.gd"
const SOLO_SPLIT := "res://scripts/core/solo_split.gd"
const LOBBY_HOST := "res://scripts/core/lobby_host.gd"
const NET := "res://scripts/core/net.gd"
const CHECK_S := 1.0
const ON := Color(0.55, 0.95, 0.55)
const OFF := Color(1.0, 0.7, 0.35)
const ELSE := Color(0.8, 0.8, 0.8)
## the top edge of the badge: under the game's match clock, which ends near y 42 on a 1080 p window
const TOP := 50.0

var api = null
## show the line on screen (the panel's switch); the state is kept up to date either way, the panel reads it
var shown := true
## [text, colour] of the last check
var last := ["", ELSE]
var _wait := 0.0
var _panel: PanelContainer
var _label: Label


func _ready() -> void:
	layer = 120
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0.6)
	box.set_corner_radius_all(4)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	_panel.add_theme_stylebox_override("panel", box)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 13)
	_panel.add_child(_label)
	add_child(_panel)
	_panel.visible = false


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = CHECK_S
	var said := _state()
	last = said
	_panel.visible = shown and said[0] != ""
	if not _panel.visible:
		return
	_label.text = said[0]
	_label.add_theme_color_override("font_color", said[1])
	# centred at the top, under the match clock; the bottom-left corner holds the game's own bars
	_panel.reset_size()
	var view := get_viewport().get_visible_rect().size
	_panel.position = Vector2(roundf((view.x - _panel.size.x) / 2.0), TOP)


## [text, colour]; "" hides the badge.
func _state() -> Array:
	if _in_battle():
		return _battle_state()
	var lb := get_tree().root.get_node_or_null("Main/NetLobby")
	if lb and lb.has_method("in_lobby") and bool(lb.call("in_lobby")):
		return _lobby_state(lb)
	return ["", ELSE]


func _battle_state() -> Array:
	var mp: Script = _s(MP_SPLIT)
	var i = mp.get("i") if mp else null
	if i is Object and is_instance_valid(i) and bool(i.get("active")):
		return ["SPLIT ON  ·  battle in its own process", ON]
	var ss: Script = _s(SOLO_SPLIT)
	var si = ss.get("i") if ss else null
	if si is Object and is_instance_valid(si) and int(si.get("child_pid")) > 0:
		return ["SOLO SPLIT ON  ·  battle in its own process", ON]
	var net: Script = _s(NET)
	if net and bool(net.is_client()) and bool(net.puppet()):
		return ["battle on the host's PC", ELSE]
	return ["SPLIT OFF  ·  battle in this window", OFF]


func _lobby_state(lb: Node) -> Array:
	var mp: Script = _s(MP_SPLIT)
	if mp == null or not bool(mp.get("on")):
		return ["NO SPLIT  ·  the game has it off", OFF]
	if bool(mp.wanted_lobby(lb)):
		return ["SPLIT READY  ·  the battle will run in its own process", ON]
	var owner := bool(lb.call("i_am_owner")) if lb.has_method("i_am_owner") else false
	var lh: Script = _s(LOBBY_HOST)
	var runs_here := lh != null and str(lh.call("chosen", lb)) == _my_id()
	if not runs_here and not owner:
		return ["the battle will run on another player's PC", ELSE]
	if lb.has_method("front_game") and bool(lb.call("front_game")):
		return ["NO SPLIT  ·  FRONTLINES runs in the host's window", OFF]
	if runs_here and not owner:
		return ["NO SPLIT  ·  the battle runs here but the lobby is someone else's", OFF]
	if owner and not runs_here:
		return ["NO SPLIT  ·  RUNS ON is another player's PC", OFF]
	return ["NO SPLIT  ·  the game does not split this mode", OFF]


## A battle is up when Main has men or vehicles (the menu backdrop has neither).
func _in_battle() -> bool:
	var g = api.get_game() if api else null
	if g == null:
		return false
	var men = g.get("soldiers")
	var hulls = g.get("vehicles")
	return (men is Array and not men.is_empty()) or (hulls is Array and not hulls.is_empty())


func _my_id() -> String:
	if not Engine.has_singleton("Steam"):
		return ""
	var steam = Engine.get_singleton("Steam")
	return str(steam.getSteamID()) if steam.has_method("getSteamID") else ""


func _s(path: String) -> Script:
	return load(path) if ResourceLoader.exists(path) else null

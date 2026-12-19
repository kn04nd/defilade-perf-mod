extends CanvasLayer
## The mod's own control panel, in the window only.
##   - a floating "PERF" button: drag it anywhere (it stays there), click it to open or close the panel; its opacity is
##     set from the panel. Its text colour sums up the state: green when the battle runs split and keeps real time,
##     orange when it falls behind or runs in this window, grey out of a match.
##   - the panel: the live state of this window and, when the battle runs in its own process, of that process (read
##     from the status file it writes every second), and every switch of the mod. A switch changed here reaches a
##     running split battle within a second (main.gd, settings.gd); the ones marked "next match" or "at game start"
##     only take effect then.

const LAYER := 125
const BATTLE_STATUS := "user://defilade_perf/status_battle.json"
const STALE_S := 3.5
const REFRESH_S := 0.5
const DRAG_PX := 6.0
const GREEN := Color(0.56, 0.95, 0.56)
const ORANGE := Color(1.0, 0.7, 0.35)
const RED := Color(1.0, 0.45, 0.4)
const GREY := Color(0.75, 0.75, 0.75)

## [key, label, hint]
const SWITCHES := [
	["hull_crew", "Vehicles on every core", "The vehicles' drive runs on the spare cores. Takes effect at once."],
	["battle_physics", "Physics 30 → 20 Hz while the match falls behind", "RTS/Survival only, and only while the match plays in slow motion. Takes effect at once."],
	["fast_placement", "Faster mine/trench placement test", "Same answers, ~50× faster: no more hitches when the AI lays mines. Takes effect at once."],
	["fast_smoke", "Faster smoke drawing", "Same picture, one upload per frame. Takes effect at once."],
	["fast_nests", "Faster machine-gun nests", "Same targets picked, a much cheaper search for enemies. Takes effect at once."],
	["fast_outposts", "Faster outposts", "Same decisions by outpost runners and medics, a cheaper search for men. Takes effect at once."],
	["eco_anim", "Cheaper animation when short of frames (visual)", "With the split: men away from the camera move their limbs at 10 Hz instead of 20 while the window is under 40 fps. Visual only."],
	["share_cores", "Share the cores between window and battle", "With the split: the window uses 1/3 of the cores, the battle the rest. Takes effect at once."],
	["window_20hz", "Window physics at 20 Hz", "With the split: the same rate as the battle's snapshots. Takes effect at once."],
	["solo_split", "Split in single player (RTS)", "The battle runs in its own process. Takes effect next match."],
	["mp_split", "Split in multiplayer (host)", "The host's battle runs in its own process. Takes effect next match."],
	["os_priority", "Higher Windows priority", "Above normal, no power throttling. Takes effect at game start."],
	["split_badge", "Show the SPLIT line under the match clock", ""],
	["split_hint", "Warn in the lobby when there is no split", ""],
	["exp_sight_cores", "EXPERIMENTAL: men's sight on every core", "The game never shipped this on; it may have bugs."],
	["exp_qm_split", "EXPERIMENTAL: split in quick-match rooms", "The game turned this off on purpose; it may cause trouble."],
]
## the switches "restore defaults" turns on (everything that is safe; the experimental ones stay off)
const PERF_KEYS := ["hull_crew", "battle_physics", "fast_placement", "fast_smoke", "fast_nests", "fast_outposts",
	"eco_anim", "share_cores", "window_20hz", "solo_split", "mp_split", "os_priority"]

var api = null
var main = null

var _root: Control
var _btn: PanelContainer
var _btn_label: Label
var _panel: PanelContainer
var _scroll: ScrollContainer
var _status: RichTextLabel
var _alpha: HSlider
var _checks := {}
var _press := false
var _drag := false
var _press_at := Vector2.ZERO
var _grab := Vector2.ZERO
var _hover := false
var _wait := 0.0
var _battle_last := {}


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_make_button()
	_make_panel()
	_panel.visible = bool(main.settings.get_value("panel_open"))
	_place_button(_saved_pos())
	_refresh()


# ---------------------------------------------------------------------------------------------------------------
# The floating button
# ---------------------------------------------------------------------------------------------------------------

func _make_button() -> void:
	_btn = PanelContainer.new()
	_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_btn.tooltip_text = "Defilade Perf: click to open, drag to move"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.1, 0.92)
	sb.border_color = Color(1, 1, 1, 0.35)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	_btn.add_theme_stylebox_override("panel", sb)
	_btn_label = Label.new()
	_btn_label.text = "PERF"
	_btn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_btn_label.add_theme_font_size_override("font_size", 14)
	_btn.add_child(_btn_label)
	_btn.gui_input.connect(_on_btn_input)
	_btn.mouse_entered.connect(_on_hover.bind(true))
	_btn.mouse_exited.connect(_on_hover.bind(false))
	_root.add_child(_btn)
	_apply_alpha()


func _on_hover(on: bool) -> void:
	_hover = on
	_apply_alpha()


func _on_btn_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press = true
			_drag = false
			_press_at = e.global_position
			_grab = e.global_position - _btn.position
		else:
			if _press and not _drag:
				_set_open(not _panel.visible)
			elif _drag:
				main.settings.set_value("button_pos", [_btn.position.x, _btn.position.y])
			_press = false
			_drag = false
		_btn.accept_event()
	elif e is InputEventMouseMotion and _press:
		if not _drag and e.global_position.distance_to(_press_at) > DRAG_PX:
			_drag = true
		if _drag:
			_place_button(e.global_position - _grab)
		_btn.accept_event()


func _apply_alpha() -> void:
	var a := float(main.settings.get_value("button_alpha"))
	# fully visible while the mouse is on it or the panel is open, so it can always be found and read
	_btn.modulate.a = 1.0 if (_hover or (_panel != null and _panel.visible)) else clampf(a, 0.1, 1.0)


func _saved_pos() -> Vector2:
	var p = main.settings.get_value("button_pos")
	var view := _view()
	if p is Array and p.size() == 2 and float(p[0]) >= 0.0:
		return Vector2(float(p[0]), float(p[1]))
	return Vector2(view.x - 90.0, view.y * 0.32)


func _place_button(at: Vector2) -> void:
	_btn.reset_size()
	var view := _view()
	_btn.position = Vector2(clampf(at.x, 0.0, maxf(0.0, view.x - _btn.size.x)), clampf(at.y, 0.0, maxf(0.0, view.y - _btn.size.y)))
	_place_panel()


func _view() -> Vector2:
	return get_viewport().get_visible_rect().size if get_viewport() else Vector2(1920, 1080)


# ---------------------------------------------------------------------------------------------------------------
# The panel
# ---------------------------------------------------------------------------------------------------------------

func _make_panel() -> void:
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.08, 0.94)
	sb.border_color = Color(1, 1, 1, 0.25)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", sb)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_scroll)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(420, 0)
	box.add_theme_constant_override("separation", 6)
	_scroll.add_child(box)

	var head := HBoxContainer.new()
	var title := Label.new()
	title.text = "Defilade Perf %s" % str(main.get("VERSION"))
	title.add_theme_font_size_override("font_size", 17)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "  ×  "
	close.flat = true
	close.pressed.connect(func(): _set_open(false))
	head.add_child(close)
	box.add_child(head)

	box.add_child(_section("STATUS"))
	_status = RichTextLabel.new()
	_status.bbcode_enabled = true
	_status.fit_content = true
	_status.scroll_active = false
	_status.selection_enabled = false
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.add_theme_font_size_override("normal_font_size", 13)
	_status.add_theme_font_size_override("bold_font_size", 13)
	box.add_child(_status)

	box.add_child(HSeparator.new())
	box.add_child(_section("SWITCHES"))
	for sw in SWITCHES:
		var c := CheckButton.new()
		c.text = sw[1]
		c.button_pressed = main.settings.on(sw[0])
		c.add_theme_font_size_override("font_size", 13)
		var key: String = sw[0]
		c.toggled.connect(func(v: bool): _switch(key, v))
		box.add_child(c)
		_checks[key] = c
		if String(sw[2]) != "":
			var h := Label.new()
			h.text = sw[2]
			h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			h.add_theme_font_size_override("font_size", 11)
			h.add_theme_color_override("font_color", GREY)
			box.add_child(h)

	box.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	var al := Label.new()
	al.text = "Button opacity"
	al.add_theme_font_size_override("font_size", 13)
	row.add_child(al)
	_alpha = HSlider.new()
	_alpha.min_value = 0.1
	_alpha.max_value = 1.0
	_alpha.step = 0.05
	_alpha.value = float(main.settings.get_value("button_alpha"))
	_alpha.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_alpha.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_alpha.value_changed.connect(_on_alpha)
	_alpha.drag_ended.connect(_on_alpha_done)
	row.add_child(_alpha)
	box.add_child(row)

	var reset := Button.new()
	reset.text = "Restore defaults (best performance)"
	reset.pressed.connect(_reset)
	box.add_child(reset)
	_root.add_child(_panel)


func _on_alpha(v: float) -> void:
	main.settings.data["button_alpha"] = v
	_apply_alpha()
	# the button is shown at full opacity while the panel is open: flash the chosen opacity so it can be judged
	_btn.modulate.a = clampf(v, 0.1, 1.0)


func _on_alpha_done(_changed: bool) -> void:
	main.settings.save()
	_apply_alpha()


func _section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(0.6, 0.75, 1.0))
	return l


func _switch(key: String, v: bool) -> void:
	main.settings.set_value(key, v)
	main.settings_changed()
	if api:
		api.log_info("panel: %s %s" % [key, "on" if v else "off"])
	_wait = 0.0


func _reset() -> void:
	for sw in SWITCHES:
		var key: String = sw[0]
		var v: bool = key in PERF_KEYS or bool(main.settings.get("DEFAULTS").get(key, false))
		main.settings.data[key] = v
		(_checks[key] as CheckButton).set_pressed_no_signal(v)
	main.settings.save()
	main.settings_changed()
	_wait = 0.0


func _set_open(open: bool) -> void:
	_panel.visible = open
	main.settings.set_value("panel_open", open)
	_place_panel()
	_apply_alpha()
	_wait = 0.0


## Beside the button, on the side with more room, inside the window.
func _place_panel() -> void:
	if _panel == null or not _panel.visible:
		return
	var view := _view()
	_scroll.custom_minimum_size = Vector2(440, minf(view.y * 0.8, 720.0))
	_panel.reset_size()
	var ps := _panel.size
	var x := _btn.position.x - ps.x - 8.0 if _btn.position.x + _btn.size.x * 0.5 > view.x * 0.5 else _btn.position.x + _btn.size.x + 8.0
	var y := _btn.position.y
	_panel.position = Vector2(clampf(x, 0.0, maxf(0.0, view.x - ps.x)), clampf(y, 0.0, maxf(0.0, view.y - ps.y)))


# ---------------------------------------------------------------------------------------------------------------
# Live state
# ---------------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = REFRESH_S
	_refresh()


func _refresh() -> void:
	var w: Dictionary = main.status
	var b := _battle_status()
	var split = _split_state()
	var colour := GREY
	if bool(w.get("in_battle", false)):
		var rt := float((b if not b.is_empty() else w).get("realtime", 1.0))
		colour = GREEN if (not b.is_empty() and rt >= 0.95) else (ORANGE if rt >= 0.85 or b.is_empty() else RED)
	_btn_label.add_theme_color_override("font_color", colour)
	if not _panel.visible:
		return
	_place_button(_btn.position)
	var t := ""
	t += "[b]Split:[/b] %s\n" % _c(split[0] if split[0] != "" else "no match", split[1])
	if not b.is_empty():
		t += "\n[b]Battle[/b] (its own process)\n" + _process_lines(b, true)
		t += "\n[b]Window[/b]\n" + _process_lines(w, false)
	else:
		t += "\n[b]This process[/b] (window)\n" + _process_lines(w, true)
	t += "\n[b]Windows:[/b] %s" % (_c("above-normal priority, no power throttling", GREEN) if bool(w.get("priority", false)) else _c("not changed", GREY))
	if not bool(w.get("overrides_ok", true)):
		t += "\n" + _c("Game version v%s: the node overrides (placement, smoke, nests, outposts) stay off; they were made for v0.1.250." % str(w.get("game", "?")), ORANGE)
	_status.text = t
	for key in _checks:
		(_checks[key] as CheckButton).set_pressed_no_signal(main.settings.on(key))


## Lines for one process. runs_battle: this process simulates (the split's battle, or a window without the split).
func _process_lines(s: Dictionary, runs_battle: bool) -> String:
	if not bool(s.get("in_battle", false)):
		return "  no match · %d fps\n" % int(s.get("fps", 0))
	var out := ""
	var hz := int(s.get("hz", 0))
	if runs_battle:
		var rt := float(s.get("realtime", -1.0))
		var rt_c := GREEN if rt >= 0.95 else (ORANGE if rt >= 0.85 else RED)
		var adj := ""
		if bool(s.get("phys_low", false)):
			adj = _c(" (mod's 20 Hz step ON: the match was falling behind)", GREEN)
		elif not bool(s.get("phys_on", false)):
			adj = _c(" (step switched off)", GREY)
		out += "  Simulation: %s of real time · physics %d Hz%s\n" % [_c("%.2f×" % rt if rt >= 0.0 else "-", rt_c), hz, adj]
	else:
		out += "  Physics %d Hz%s\n" % [hz, _c(" (mod's 20 Hz)", GREEN) if hz == 20 and main.settings.on("window_20hz") else ""]
	out += "  %d fps · physics %.1f ms · %d men, %d vehicles\n" % [int(s.get("fps", 0)), float(s.get("physics_ms", 0.0)),
		int(s.get("men", 0)), int(s.get("hulls", 0))]
	if runs_battle:
		if bool(s.get("hull_on", false)):
			out += "  Vehicles on every core: %s · %d phases/s, %.0f vehicles a phase\n" % [_c("ON", GREEN),
				int(s.get("hull_phases_s", 0)), float(s.get("hull_per_phase", 0.0))]
		else:
			out += "  Vehicles on every core: %s\n" % _c("OFF", ORANGE)
		out += "  Men in parallel (the game's own): %s · %d phases/s%s\n" % [_c("yes", GREEN) if bool(s.get("tick_on", false)) else _c("no", ORANGE),
			int(s.get("tick_phases_s", 0)), _c(" · sight on every core (EXPERIMENTAL)", ORANGE) if bool(s.get("looks_on", false)) else ""]
	var tasks: Array = s.get("tasks", [0, 0, 0])
	out += "  Cores for the crews: %d of %d%s\n" % [int(tasks[0]) if tasks.size() > 0 else 0, int(s.get("cpu", 0)),
		_c(" (shared with the battle)", GREEN) if not runs_battle and tasks.size() > 0 and int(tasks[0]) < int(s.get("cpu", 0)) else ""]
	var tr: Array = s.get("trench", [false, 0])
	var sm: Array = s.get("smoke", [false, 0])
	out += "  Faster placement: %s · Faster smoke: %s\n" % [
		(_c("ON", GREEN) + " (%d tests)" % int(tr[1])) if bool(tr[0]) else _c("off", GREY),
		(_c("ON", GREEN)) if bool(sm[0]) else _c("off", GREY)]
	if runs_battle:
		var ne: Array = s.get("nests", [0, 0])
		var po: Array = s.get("outposts", [0, 0])
		out += "  Faster nests: %s · Faster outposts: %s\n" % [_fast_line(ne, "fast_nests"), _fast_line(po, "fast_outposts")]
	return out


## [nodes swapped, calls through the override] of one kind of node override.
func _fast_line(st: Array, key: String) -> String:
	if not main.settings.on(key):
		return _c("off", GREY)
	if st.size() < 2 or int(st[0]) == 0:
		return _c("none in this match", GREY)
	return _c("ON", GREEN) + " (%d swapped, %d calls)" % [int(st[0]), int(st[1])]


## The split battle's status, when it is fresh; {} otherwise (no split, or the battle ended).
func _battle_status() -> Dictionary:
	if not FileAccess.file_exists(BATTLE_STATUS):
		return {}
	# read while the battle process swaps the file in, the text can be empty: keep the last whole one (JSON.parse
	# does not log an error for it, JSON.parse_string does)
	var j := JSON.new()
	var text := FileAccess.get_file_as_string(BATTLE_STATUS)
	if not text.is_empty() and j.parse(text) == OK and j.data is Dictionary:
		_battle_last = j.data
	var d: Dictionary = _battle_last
	if d.is_empty():
		return {}
	if Time.get_unix_time_from_system() - float(d.get("t", 0.0)) > STALE_S:
		return {}
	if not bool(main.status.get("puppet", false)):
		return {}
	return d


func _split_state() -> Array:
	var badge = main.get_node_or_null("SplitBadge")
	if badge and badge.get("last") is Array:
		var l: Array = badge.last
		var c: Color = l[1]
		return [String(l[0]), GREEN if c.g > 0.9 else (ORANGE if c.r > 0.9 else GREY)]
	return ["", GREY]


func _c(text: String, colour: Color) -> String:
	return "[color=#%s]%s[/color]" % [colour.to_html(false), text]

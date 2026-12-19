extends Node
## Defilade Perf 1.0: more of the game's work on every core, less work on the thread that limits the frame rate,
## with the game's own results. Written against Defilade v0.1.250 (Godot 4.7.1 defilade_mt7z), from a study of the
## game's scripts (file:line references are to that version). Controlled from its own floating button and panel
## (panel.gd), not from F9.
##
## In the process that runs the battle (single player, the split's headless battle, a multiplayer host; Net.puppet()
## is false):
##   HullCrew.mp_on = true, here = false, min_hulls = 6   the vehicles' drive (Vehicle._tick_b) on the worker pool.
##        The game keeps it off on any network host (HOST_SHIP = false, hull_crew.gd:83), and the split's battle is a
##        host. 0.4 set here = true, which runs the same work one vehicle at a time on the main thread
##        (hull_crew.gd:221-223): fixed in 0.5.
##   phys_adapt.gd  physics 30 -> 20 Hz in an RTS-like battle while it cannot keep 30 Hz (it plays in slow motion).
## In a window that shows a split battle (a puppet):
##   the crews held to part of the worker pool, so the two processes do not fight over the same 12 threads;
##   WindowTick.hold = 20, see _want_statics.
## Everywhere: the node overrides in overrides/ (same answers, less work) and os_tune.gd (Windows scheduling).
##
## Settings live in settings.gd (one file for every process): the battle process reads them every second, so a switch
## changed in the panel reaches a battle that is running. Each process writes its state every second to
## user://defilade_perf/status_<window|battle>.json, which the panel shows.

const HULL_CREW := "res://scripts/core/hull_crew.gd"
const SOLDIER := "res://scripts/units/soldier.gd"
const TICK_CREW := "res://scripts/core/tick_crew.gd"
const POSE_CREW := "res://scripts/units/pose_crew.gd"
const NET_PACK := "res://scripts/core/net_pack.gd"
const WINDOW_TICK := "res://scripts/core/window_tick.gd"
const SOLO_SPLIT := "res://scripts/core/solo_split.gd"
const MP_SPLIT := "res://scripts/core/mp_split.gd"
const NET := "res://scripts/core/net.gd"
const TRENCH := "res://scripts/world/trench.gd"
const PUFFS := "res://scripts/fx/puff_batch.gd"
const VERSION := "1.0.0"
const BUILD_STAMP := "res://scripts/core/build_stamp.gd"
## the game versions the node overrides were copied from: on any other version the game's code may have changed, so
## they stay off (the statics are checked one by one and still apply)
const OVERRIDES_FOR := ["0.1.250"]
const CHECK_S := 1.0
## the window's share of the worker pool while it shows a split battle: the rest is left to the battle process
const WINDOW_SHARE := 0.34
const STATUS := "user://defilade_perf/status_%s.json"
## a test run: compare the overrides with the game's code and log the result
const SELFTEST := "user://defilade_perf/selftest"
## more lines in the log (the physics step's state every 10 s), nothing else changes
const DEBUG := "user://defilade_perf/debug"

var settings = null
var game_version := "?"
var overrides_ok := false
var os_priority_asked := false
var status := {}

var _api = null
var _wait := 0.0
var _said := {}
var _held := {}
var _selftest := false
var _test_t := 0.0
var _pf0 := -1
var _pt0 := 0
var _hull_phases0 := 0
## the window's adaptive animation (eco_anim) is on now
var _eco_on := false
## the window's frame rate goes under ECO_IN for the adaptive animation to start, over ECO_OUT for it to stop
const ECO_IN := 40.0
const ECO_OUT := 58.0
## it stays on at least ECO_HOLD_S, and goes off only after ECO_OUT_S in a row over ECO_OUT (no flicker)
const ECO_HOLD_S := 30.0
const ECO_OUT_S := 10.0
var _eco_since := 0.0
var _eco_high := 0.0
var _tick_phases0 := 0


func _mod_init(api) -> void:
	_api = api
	settings = _api.load_script("settings.gd").new()
	_selftest = FileAccess.file_exists(SELFTEST)
	game_version = _game_version()
	overrides_ok = game_version in OVERRIDES_FOR
	if overrides_ok:
		_load_overrides()
	else:
		_api.log_warn("game v%s: the faster versions of the game's code stay off (made for v%s)" % [game_version, ", ".join(OVERRIDES_FOR)])
	if settings.on("os_priority"):
		os_priority_asked = true
		_api.load_script("os_tune.gd").apply(OS.get_process_id(), func(m): _api.log_info(m))
	get_tree().node_added.connect(_on_node_added)
	_parts()
	_sweep()
	_split_policy()
	_api.log_info("Defilade Perf %s up (%s)%s" % [VERSION, _role(), " - SELF TEST" if _selftest else ""])


## The panel calls this after it changed a setting (it already saved it); the battle process gets here through
## settings.reload_if_changed().
func settings_changed() -> void:
	_parts()
	_sweep()
	_split_policy()
	_wait = 0.0


## Mounts or frees the parts.
func _parts() -> void:
	var headless := DisplayServer.get_name() == "headless"
	_part("PhysAdapt", "phys_adapt.gd", settings.on("battle_physics"))
	_part("SplitHint", "split_hint.gd", not headless and settings.on("split_hint"))
	_part("SplitBadge", "split_badge.gd", not headless)
	var badge := get_node_or_null("SplitBadge")
	if badge:
		badge.set("shown", settings.on("split_badge"))
	_part("Panel", "panel.gd", not headless)


func _part(node_name: String, file: String, want: bool) -> void:
	var n := get_node_or_null(node_name)
	if want and n == null:
		n = _api.load_script(file).new()
		n.name = node_name
		n.set("api", _api)
		if "main" in n:
			n.set("main", self)
		if (_selftest or FileAccess.file_exists(DEBUG)) and n.get("debug") != null:
			n.set("debug", true)
		add_child(n)
	elif not want and n != null:
		if n.has_method("restore"):
			n.restore()
		n.queue_free()


func _process(delta: float) -> void:
	if _selftest:
		_self_test(delta)
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = CHECK_S
	if DisplayServer.get_name() == "headless" and settings.reload_if_changed():
		_api.log_info("settings changed in the window: applied to the %s" % _role())
		settings_changed()
	_want_statics()
	_split_policy()
	_sweep()
	_write_status()


# ---------------------------------------------------------------------------------------------------------------
# Statics: held while their switch is on, put back to the game's own value when it is off or no longer applies.
# ---------------------------------------------------------------------------------------------------------------

## This process's statics for this second.
##   HullCrew  the vehicles' drive on the worker pool, in the process that runs the battle.
##   TickCrew/PoseCrew/NetPack.tasks  in a window that shows a split battle, its crews on WINDOW_SHARE of the pool
##        (at least 2: 1 would run them inline, tick_crew.gd:404). The game ships the hook (SoloSplit._hold_crews,
##        --splitcrews) but no default, and both processes run a 12-thread pool on a 12-thread CPU.
##   WindowTick.hold = 20  the split window's physics at the rate of the battle's snapshots (SNAP_HZ = 20); the game
##        goes there on its own when the window falls behind (window_tick.gd:289-332).
##   MpSplit  in the window, the multiplayer split switches (read when a lobby starts its match).
func _want_statics() -> void:
	var want := {}
	var puppet := _is_puppet()
	var battle := _in_battle()
	if battle and not puppet:
		if settings.on("hull_crew"):
			want[HULL_CREW + "|mp_on"] = true
			want[HULL_CREW + "|here"] = false
			want[HULL_CREW + "|min_hulls"] = 6
		if settings.on("exp_sight_cores"):
			want[TICK_CREW + "|looks_on"] = true
	if battle and puppet:
		if settings.on("share_cores"):
			var n := maxi(2, int(round(OS.get_processor_count() * WINDOW_SHARE)))
			want[TICK_CREW + "|tasks"] = n
			want[POSE_CREW + "|tasks"] = n
			want[NET_PACK + "|tasks"] = n
		if settings.on("window_20hz"):
			want[WINDOW_TICK + "|hold"] = 20
		# visual only, in a window that only draws the battle: the limbs of men not posed every frame update every
		# 2nd tick (10 Hz) instead of every tick, while the window is short of frames (soldier.gd:6632, the game's
		# own lab switch; frame-posed near men, throwers and positions are not affected)
		var fps := Engine.get_frames_per_second()
		var now := Time.get_ticks_msec() / 1000.0
		_eco_high = _eco_high + CHECK_S if fps > ECO_OUT else 0.0
		if not settings.on("eco_anim"):
			_eco_on = false
		elif not _eco_on and fps > 0.0 and fps < ECO_IN:
			_eco_on = true
			_eco_since = now
		elif _eco_on and _eco_high >= ECO_OUT_S and now - _eco_since >= ECO_HOLD_S:
			_eco_on = false
		if _eco_on:
			want[SOLDIER + "|lab_pose_every"] = 2
	else:
		_eco_on = false
	if DisplayServer.get_name() != "headless":
		if settings.on("exp_qm_split"):
			want[MP_SPLIT + "|qm_split_old"] = true
		if not settings.on("mp_split"):
			want[MP_SPLIT + "|on"] = false
	for key in want:
		_hold(key, want[key])
	for key in _held.keys():
		if not want.has(key):
			_release(key)


func _hold(key: String, value) -> void:
	var path := key.get_slice("|", 0)
	var prop := key.get_slice("|", 1)
	if not ResourceLoader.exists(path):
		return
	var s: Script = load(path)
	var now = s.get(prop)
	if now == null:
		return
	if not _held.has(key):
		_held[key] = now
		_api.log_info("%s.%s = %s on the %s (was %s)" % [path.get_file(), prop, value, _role(), now])
	if now != value:
		s.set(prop, value)


func _release(key: String) -> void:
	var path := key.get_slice("|", 0)
	var prop := key.get_slice("|", 1)
	var s: Script = load(path)
	s.set(prop, _held[key])
	_api.log_info("%s.%s back to %s on the %s" % [path.get_file(), prop, _held[key], _role()])
	_held.erase(key)


## The single-player split, for the next match: the game's own SoloSplit.on, and DefiladeSE's single_process_sp,
## which DefiladeSE applies out of a match and would otherwise turn it back off.
func _split_policy() -> void:
	if DisplayServer.get_name() == "headless" or _in_battle() or not ResourceLoader.exists(SOLO_SPLIT):
		return
	var ss: Script = load(SOLO_SPLIT)
	if bool(ss.get("is_child")):
		return
	var want: bool = settings.on("solo_split")
	var se := get_tree().root.get_node_or_null("DefiladeSE")
	if se == null:
		se = get_parent()
	if se != null and se.get("config") is Dictionary and bool(se.config.get("single_process_sp", true)) == want:
		se.config["single_process_sp"] = not want
		if se.has_method("save_config"):
			se.save_config()
	if bool(ss.get("on")) != want:
		ss.set("on", want)
		_api.log_info("single-player split %s for the next match" % ("on" if want else "off"))


# ---------------------------------------------------------------------------------------------------------------
# Node overrides: an object of the game's class gets a subclass that does the same work faster (overrides/*.gd).
# Calls to a script's methods are looked up by name on the object, so the game's own calls reach the override.
#   TrenchNet.can_place_surface  one per match (game.trench)
#   PuffBatch._flush             two per match (game._puffs, game._puffs_below)
#   MgNest._pick                 every machine-gun nest (game.nests), host only
#   OutpostRunners._think, OutpostMedics._think   every outpost's (Outpost.live), host only
# ---------------------------------------------------------------------------------------------------------------

## base script path -> [subclass file, setting, what]
const OVERRIDES := {
	"res://scripts/world/trench.gd": ["overrides/trench_fast.gd", "fast_placement", "TrenchNet.can_place_surface"],
	"res://scripts/fx/puff_batch.gd": ["overrides/puff_fast.gd", "fast_smoke", "PuffBatch._flush"],
	"res://scripts/units/mg_nest.gd": ["overrides/nest_fast.gd", "fast_nests", "MgNest._pick"],
	"res://scripts/logistics/outpost_runners.gd": ["overrides/runners_fast.gd", "fast_outposts", "OutpostRunners._think"],
	"res://scripts/logistics/outpost_medics.gd": ["overrides/medics_fast.gd", "fast_outposts", "OutpostMedics._think"],
}
const OUTPOST := "res://scripts/logistics/outpost.gd"

## base path -> compiled subclass; filled at start when the game version is the one they were copied from
var _fast := {}
## subclass -> base path
var _base_of := {}
## what -> objects that have the faster version now
var swapped := {}


func _load_overrides() -> void:
	for base in OVERRIDES:
		var sub: GDScript = _api.load_script(OVERRIDES[base][0])
		if sub != null:
			_fast[base] = sub
			_base_of[sub] = base


func _on_node_added(n: Node) -> void:
	var s = n.get_script()
	if s is Script and _fast.has(s.resource_path):
		# after the game's own setup of the node (PuffBatch.setup / MgNest.setup run right after add_child)
		_fit_later.call_deferred(n)


func _fit_later(n: Node) -> void:
	if is_instance_valid(n):
		_fit(n)


## The objects already up (the menu's backdrop battle, nests and outposts built since, a switch changed in the panel).
## Called once a second.
func _sweep() -> void:
	var g = _api.get_game() if _api else null
	if g == null or _fast.is_empty():
		return
	for k in ["trench", "_puffs", "_puffs_below"]:
		var n = g.get(k)
		if n is Object and is_instance_valid(n):
			_fit(n)
	if _is_puppet():
		return
	var nests = g.get("nests")
	if nests is Array:
		for n in nests:
			if n is Object and is_instance_valid(n):
				_fit(n)
	if ResourceLoader.exists(OUTPOST):
		var live = (load(OUTPOST) as Script).get("live")
		if live is Array:
			for o in live:
				if o == null or not is_instance_valid(o):
					continue
				var r = o.get("runners")
				if r is Object and is_instance_valid(r):
					_fit(r)
					var m = r.get("medics")
					if m is Object and is_instance_valid(m):
						_fit(m)


## Gives an object the faster subclass when its switch is on, and the game's own script back when it is off.
func _fit(o: Object) -> void:
	var s = o.get_script()
	if s == null:
		return
	var base: String = _base_of[s] if _base_of.has(s) else (s.resource_path if s is Script else "")
	if not _fast.has(base):
		return
	var spec: Array = OVERRIDES[base]
	var on: bool = overrides_ok and settings.on(spec[1])
	if on and s != _fast[base]:
		_swap(o, _fast[base], spec[2], true)
	elif not on and s == _fast[base]:
		_swap(o, load(base), spec[2], false)


## Gives the object another script and puts back every script variable it had (the subclasses add only their own
## counters, dp_*, so nothing of the game's state is lost either way). The subclasses' _init takes defaults and only
## stores what is put back right after; none of these classes has setters.
func _swap(o: Object, to: Script, what: String, fast: bool) -> void:
	var keep := {}
	for prop in o.get_property_list():
		if int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE and not String(prop.name).begins_with("dp_"):
			keep[prop.name] = o.get(prop.name)
	o.set_script(to)
	if o.get_script() != to:
		_api.log_error("%s: the script swap failed on the %s" % [what, _role()])
		return
	for k in keep:
		o.set(k, keep[k])
	if fast and _selftest and "dp_check" in o:
		o.set("dp_check", true)
	swapped[what] = int(swapped.get(what, 0)) + (1 if fast else -1)
	var key := "%s|%s" % [what, fast]
	if not _said.has(key):
		_said[key] = true
		_api.log_info("%s: %s on the %s" % [what, "the faster version" if fast else "the game's own version", _role()])


## Calls that went through the faster version of `what`, over the objects that have it now.
func _fast_calls(what: String) -> int:
	var g = _api.get_game()
	if g == null:
		return 0
	var objs: Array = []
	if what == "MgNest._pick":
		var nests = g.get("nests")
		if nests is Array:
			objs = nests
	elif what == "OutpostRunners._think" and ResourceLoader.exists(OUTPOST):
		var live = (load(OUTPOST) as Script).get("live")
		if live is Array:
			for o in live:
				if o != null and is_instance_valid(o) and o.get("runners") != null:
					objs.append(o.runners)
	var n := 0
	for o in objs:
		if o is Object and is_instance_valid(o) and o.get("dp_calls") != null:
			n += int(o.get("dp_calls"))
	return n


# ---------------------------------------------------------------------------------------------------------------
# Status for the panel
# ---------------------------------------------------------------------------------------------------------------

func _write_status() -> void:
	var now := Time.get_ticks_usec()
	var pf := Engine.get_physics_frames()
	var hz := Engine.physics_ticks_per_second
	var realtime := -1.0
	if _pf0 >= 0 and now > _pt0:
		realtime = float(pf - _pf0) / ((now - _pt0) / 1.0e6 * hz)
	_pf0 = pf
	_pt0 = now
	var g = _api.get_game()
	var men = g.get("soldiers") if g else null
	var hulls = g.get("vehicles") if g else null
	var hc: Script = load(HULL_CREW) if ResourceLoader.exists(HULL_CREW) else null
	var tc: Script = load(TICK_CREW) if ResourceLoader.exists(TICK_CREW) else null
	var pc: Script = load(POSE_CREW) if ResourceLoader.exists(POSE_CREW) else null
	var np: Script = load(NET_PACK) if ResourceLoader.exists(NET_PACK) else null
	var hull_phases := int(hc.get("phases")) if hc else 0
	var hull_ticked := int(hc.get("ticked")) if hc else 0
	var tick_phases := int(tc.get("phases")) if tc else 0
	var phys = get_node_or_null("PhysAdapt")
	status = {
		"t": Time.get_unix_time_from_system(),
		"version": VERSION,
		"game": game_version,
		"role": _role(),
		"in_battle": _in_battle(),
		"puppet": _is_puppet(),
		"fps": Engine.get_frames_per_second(),
		"hz": hz,
		"realtime": realtime,
		"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"men": men.size() if men is Array else 0,
		"hulls": hulls.size() if hulls is Array else 0,
		"cpu": OS.get_processor_count(),
		"hull_on": hc != null and bool(hc.get("on")) and bool(hc.get("mp_on")) and not bool(hc.get("here")),
		"hull_phases_s": hull_phases - _hull_phases0,
		"hull_per_phase": float(hull_ticked) / maxf(1.0, hull_phases),
		"hull_wait_ms": float(hc.get("last_us")) / 1000.0 if hc else 0.0,
		"tick_on": tc != null and bool(tc.get("on")),
		"tick_phases_s": tick_phases - _tick_phases0,
		"looks_on": tc != null and bool(tc.get("looks_on")),
		"tasks": [_tasks(tc), _tasks(pc), _tasks(np)],
		"trench": _node_state("trench", "res://scripts/world/trench.gd"),
		"smoke": _node_state("_puffs", "res://scripts/fx/puff_batch.gd"),
		"nests": [int(swapped.get("MgNest._pick", 0)), _fast_calls("MgNest._pick")],
		"outposts": [int(swapped.get("OutpostRunners._think", 0)), _fast_calls("OutpostRunners._think")],
		"eco_anim": _eco_on,
		"phys_on": phys != null,
		"phys_low": phys != null and int(phys.get("_rate_set")) == 20 and hz == 20,
		"phys_downs": int(phys.get("downs")) if phys else 0,
		"priority": os_priority_asked,
		"overrides_ok": overrides_ok,
	}
	_hull_phases0 = hull_phases
	_tick_phases0 = tick_phases
	var role := "battle" if DisplayServer.get_name() == "headless" else "window"
	var path := STATUS % role
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(status))
		f.close()
		if DirAccess.rename_absolute(path + ".tmp", path) != OK:
			DirAccess.remove_absolute(path)
			DirAccess.rename_absolute(path + ".tmp", path)


func _tasks(s: Script) -> int:
	if s == null or s.get("tasks") == null:
		return 0
	var t := int(s.get("tasks"))
	return OS.get_processor_count() if t < 0 else t


## [fast version on, calls through it]; the node is game.<key>.
func _node_state(key: String, base: String) -> Array:
	var g = _api.get_game()
	var n = g.get(key) if g else null
	var fast = _fast.get(base)
	if not (n is Object and is_instance_valid(n)) or fast == null:
		return [fast != null and settings.on(OVERRIDES[base][1]), 0]
	return [n.get_script() == fast, int(n.get("dp_calls")) if n.get("dp_calls") != null else 0]


# ---------------------------------------------------------------------------------------------------------------

func _self_test(delta: float) -> void:
	_test_t += delta
	if _test_t < 30.0:
		return
	_test_t = 0.0
	var g = _api.get_game()
	if g == null:
		return
	var rf = _fast.get("res://scripts/logistics/outpost_runners.gd")
	var men = g.get("soldiers")
	if rf != null and men is Array and men.size() > 20:
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		var same := 0
		var differed := 0
		var t_game := 0
		var t_mod := 0
		for k in 400:
			var s0: Node3D = men[rng.randi() % men.size()]
			var at: Vector3 = s0.global_position + Vector3(rng.randf_range(-40, 40), 0, rng.randf_range(-40, 40))
			var radius: float = [55.0, 75.0, 78.0, 150.0, 7.3, 16.0][k % 6]
			var t0 := Time.get_ticks_usec()
			var a: Array = g.near(at, radius)
			var t1 := Time.get_ticks_usec()
			var b: Array = rf._dp_near(g, at, radius)
			var t2 := Time.get_ticks_usec()
			t_game += t1 - t0
			t_mod += t2 - t1
			if a == b:
				same += 1
			else:
				differed += 1
		_api.log_info("SELFTEST near parity (%s): %d same, %d differed, game %d us, mod %d us, %d men" % [_role(), same,
			differed, t_game, t_mod, men.size()])
	var t = g.get("trench")
	if t is Node and is_instance_valid(t) and t.has_method("dp_parity"):
		var r: Dictionary = t.dp_parity(3000)
		_api.log_info("SELFTEST trench parity (%s): %s; live calls checked %d, differed %d" % [_role(), JSON.stringify(r),
			int(t.get("dp_checked")), int(t.get("dp_differed"))])
	for k in ["_puffs", "_puffs_below"]:
		var p = g.get(k)
		if p is Node and is_instance_valid(p) and p.get("dp_check") != null:
			_api.log_info("SELFTEST %s (%s): flushes compared %d, differed %d, live %d" % [k, _role(),
				int(p.get("dp_checked")), int(p.get("dp_differed")), int(p.call("live_count"))])


func _game_version() -> String:
	if not ResourceLoader.exists(BUILD_STAMP):
		return "?"
	return str((load(BUILD_STAMP) as Script).get_script_constant_map().get("VERSION", "?"))


func _is_puppet() -> bool:
	if not ResourceLoader.exists(NET):
		return true
	var net: Script = load(NET)
	return bool(net.puppet())


## A battle is up when Main has men or vehicles (the menu backdrop has neither).
func _in_battle() -> bool:
	var g = _api.get_game()
	if g == null:
		return false
	var men = g.get("soldiers")
	var hulls = g.get("vehicles")
	return (men is Array and not men.is_empty()) or (hulls is Array and not hulls.is_empty())


func _role() -> String:
	if DisplayServer.get_name() == "headless":
		return "battle process"
	return "puppet window" if _is_puppet() else "window"


func _mod_unload() -> void:
	for key in _held.keys():
		_release(key)
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)

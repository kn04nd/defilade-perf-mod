extends Node
## Adaptive physics rate for the process that runs an RTS-like battle (cfg.is_rts_like()): the split's headless
## battle, and a window that runs its battle itself (a multiplayer host without the split, a spectated match).
## Never in a window that shows another process's battle (a puppet: the game's WindowTick does that one) and never in
## modes where the player steers a man himself (Hunt, Royale...), where a slower step could be felt.
##
## The game drops a window's physics from 30 to 20 Hz when it falls behind (WindowTick, window_tick.gd:289-332), but
## it judges by how long the window waits on the GPU, and a headless battle never waits: it keeps 30 Hz while CatchUp
## lets it run only 2 steps a frame (catch_up.gd) at 10 frames a second, 20 of its 30 steps a second, so the whole
## match plays in slow motion (measured: 0.62-0.85 of real time at ~240 men). At 20 Hz a third of the per-second
## physics work goes and the match keeps real time; the window draws the same 20 Hz snapshots either way.
##
## Judged every WINDOW_S on the physics steps that ran against the rate asked for (1.0 = real time).
##   down to LOW: under BEHIND for ENTER_S in a row;
##   back to BASE: all steps ran and the frames would carry BASE with room (frames a second x the steps CatchUp lets a
##        frame take >= UP_ROOM x BASE) for LEAVE_S in a row.
## At most one change per BOUNCE_DOWN_S / BOUNCE_UP_S. Frames longer than HITCH_S (loading) restart the window. When the game sets the
## rate itself (a match start, its own 60 <-> 30 Hz rule), that rate is the new starting point.

const WINDOW_TICK := "res://scripts/core/window_tick.gd"
const NET := "res://scripts/core/net.gd"
const BASE := 30
const LOW := 20
const BEHIND := 0.9
const UP_ROOM := 1.25
const WINDOW_S := 1.0
const ENTER_S := 3.0
const LEAVE_S := 10.0
## going down waits less than going up: a match behind real time plays in slow motion for everyone
const BOUNCE_DOWN_S := 10.0
const BOUNCE_UP_S := 30.0
const HITCH_S := 1.0

var api = null
var debug := false
var _t0 := -1
var _steps0 := 0
var _frames := 0
var _low_s := 0.0
var _high_s := 0.0
var _last_change := -1.0e9
var _rate_set := 0
var _said_t := 0.0
var downs := 0
var ups := 0


func _process(delta: float) -> void:
	if delta > HITCH_S or not _in_battle():
		_restart()
		return
	var now := Time.get_ticks_usec()
	if _t0 < 0:
		_restart()
		return
	_frames += 1
	var span := (now - _t0) / 1.0e6
	if span < WINDOW_S:
		return
	var hz := Engine.physics_ticks_per_second
	if _rate_set != 0 and hz != _rate_set:
		_rate_set = 0
		_low_s = 0.0
		_high_s = 0.0
	var steps := Engine.get_physics_frames()
	var ratio := float(steps - _steps0) / (span * hz)
	var fps := _frames / span
	_t0 = now
	_steps0 = steps
	_frames = 0
	var t := now / 1.0e6
	if hz == BASE:
		_low_s = _low_s + span if ratio < BEHIND else 0.0
		if _low_s >= ENTER_S and t - _last_change >= BOUNCE_DOWN_S:
			_set_rate(LOW, "%d %% of the physics steps ran, %.0f frames a second" % [roundi(ratio * 100.0), fps])
			downs += 1
	elif hz == LOW and _rate_set == LOW:
		var room := fps * Engine.max_physics_steps_per_frame / float(BASE)
		_high_s = _high_s + span if (ratio >= 0.99 and room >= UP_ROOM) else 0.0
		if _high_s >= LEAVE_S and t - _last_change >= BOUNCE_UP_S:
			_set_rate(BASE, "%.0f frames a second carry %d Hz" % [fps, BASE])
			ups += 1
	if debug and t - _said_t >= 10.0:
		_said_t = t
		api.log_info("phys_adapt: %d Hz, ran %.2f, %.0f fps, max steps %d, behind %.1f s, room %.1f s" % [
			hz, ratio, fps, Engine.max_physics_steps_per_frame, _low_s, _high_s])


func _restart() -> void:
	_t0 = Time.get_ticks_usec()
	_steps0 = Engine.get_physics_frames()
	_frames = 0


func _set_rate(hz: int, why: String) -> void:
	Engine.physics_ticks_per_second = hz
	_rate_set = hz
	# keep the game's own record in step, so its [perf] line and anything reading WindowTick.hz agree
	if ResourceLoader.exists(WINDOW_TICK):
		var wt: Script = load(WINDOW_TICK)
		if wt.get("hz") != null:
			wt.set("hz", hz)
	_last_change = Time.get_ticks_usec() / 1.0e6
	_low_s = 0.0
	_high_s = 0.0
	if api:
		api.log_info("battle physics %d Hz: %s" % [hz, why])


## Back to the game's rate (the switch turned off).
func restore() -> void:
	if _rate_set == LOW and Engine.physics_ticks_per_second == LOW:
		_set_rate(BASE, "restored")


## An RTS-like battle runs here: Main has men (the menu backdrop has none), the match is RTS-like, this is not a puppet.
func _in_battle() -> bool:
	var g = api.get_game() if api else null
	if g == null:
		return false
	var men = g.get("soldiers")
	if not (men is Array and not men.is_empty()) or bool(g.get("_menu_backdrop")):
		return false
	var cfg = g.get("cfg")
	if cfg == null or not cfg.has_method("is_rts_like") or not bool(cfg.is_rts_like()):
		return false
	return not bool((load(NET) as Script).call("puppet"))

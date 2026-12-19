extends RefCounted
## The mod's own settings, shared by every process of the game through one file in the game's user folder
## (user://defilade_perf/settings.json). The window writes it when a switch changes in the panel; the split's battle
## process only reads it, and picks a change up within a second (reload_if_changed). Defaults put performance first.

const DIR := "user://defilade_perf"
const PATH := "user://defilade_perf/settings.json"

## key -> default. Every switch here can be changed while a match runs unless noted in its hint (panel.gd).
const DEFAULTS := {
	"hull_crew": true,        # vehicles' drive on every core (process that runs the battle)
	"battle_physics": true,   # RTS battle physics 30 -> 20 Hz while it falls behind
	"fast_placement": true,   # TrenchNet.can_place_surface override
	"fast_smoke": true,       # PuffBatch._flush override
	"fast_nests": true,       # MgNest._pick override (machine-gun nests' target search)
	"fast_outposts": true,    # OutpostRunners/OutpostMedics._think overrides
	"eco_anim": true,         # split window: limbs at 10 Hz while the window is short of frames (visual only)
	"share_cores": true,      # split window keeps to a third of the pool
	"window_20hz": true,      # split window physics at the 20 Hz snapshot rate
	"solo_split": true,       # single-player RTS battle in its own process (next match)
	"mp_split": true,         # multiplayer host's battle in its own process (next match)
	"os_priority": true,      # Windows priority + no power throttling (at game start)
	"split_badge": true,      # the line under the match clock
	"split_hint": true,       # lobby warning when the split will not start
	"exp_sight_cores": false, # EXPERIMENTAL: men's sight on every core
	"exp_qm_split": false,    # EXPERIMENTAL: split in quick-match rooms
	"button_pos": [-1.0, -1.0],
	"button_alpha": 0.55,
	"panel_open": false,
}

var data := {}
var _text := ""


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	load_now()


func load_now() -> void:
	data = DEFAULTS.duplicate(true)
	if FileAccess.file_exists(PATH):
		_apply(FileAccess.get_file_as_string(PATH))


## Takes the values of a whole settings file. A text that is not one (empty, or read while another process swaps the
## file in) changes nothing and returns false; JSON.parse, unlike JSON.parse_string, does not log an error for it.
func _apply(text: String) -> bool:
	var j := JSON.new()
	if text.is_empty() or j.parse(text) != OK or not (j.data is Dictionary):
		return false
	_text = text
	var got: Dictionary = j.data
	for k in got:
		if DEFAULTS.has(k) and typeof(got[k]) == typeof(DEFAULTS[k]):
			data[k] = got[k]
	return true


## True when another process wrote the file since we last read it (the battle process calls this every second;
## the file is ~1 KB, and the text is compared because file times only have whole seconds).
func reload_if_changed() -> bool:
	if not FileAccess.file_exists(PATH):
		return false
	var t := FileAccess.get_file_as_string(PATH)
	if t == _text or t.is_empty():
		return false
	return _apply(t)


func on(key: String) -> bool:
	return bool(data.get(key, DEFAULTS.get(key, false)))


func get_value(key: String):
	return data.get(key, DEFAULTS.get(key))


func set_value(key: String, value) -> void:
	data[key] = value
	save()


func save() -> void:
	var tmp := PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	_text = JSON.stringify(data, "\t")
	f.store_string(_text)
	f.close()
	# a whole file or none for the reader: write aside, then swap it in
	if DirAccess.rename_absolute(tmp, PATH) != OK:
		DirAccess.remove_absolute(PATH)
		if DirAccess.rename_absolute(tmp, PATH) != OK:
			var g := FileAccess.open(PATH, FileAccess.WRITE)
			if g:
				g.store_string(_text)

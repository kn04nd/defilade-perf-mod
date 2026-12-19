extends Node
## Lobby hint: tells the player, before START, when the battle would run on this PC without the multiplayer split
## (MpSplit) and why, so a host can fix the lobby instead of playing the whole match at a third of the frame rate.
## Read-only: it calls the game's own query functions (MpSplit.wanted_lobby, LobbyHost.chosen, NetLobby queries).
##
## Seen online on v0.1.249: the split starts for SKIRMISH RTS when the PC that runs the battle also owns the lobby;
## it does not start when the owner hands the battle to another player ("Runs on"), nor for FRONTLINES, nor for a
## quick match.

const MP_SPLIT := "res://scripts/core/mp_split.gd"
const LOBBY_HOST := "res://scripts/core/lobby_host.gd"
const CHECK_S := 2.0

var api = null
var _wait := 0.0
var _said := ""
var _pending := ""


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = CHECK_S
	var why := _why_no_split()
	# say it once it held for two checks in a row: the lobby settles for a moment after each change
	var seen := why == _pending
	_pending = why
	if why == _said or not seen:
		return
	_said = why
	if why != "" and api:
		api.notify("No multiplayer split this match: %s" % why, "warning", 8.0)
		api.log_info("split hint: %s" % why)


## "" when there is nothing to say (no lobby, the split will start, or the battle runs on another PC that owns it).
func _why_no_split() -> String:
	var lb := get_tree().root.get_node_or_null("Main/NetLobby")
	if lb == null or not lb.has_method("in_lobby") or not bool(lb.call("in_lobby")):
		return ""
	if not ResourceLoader.exists(MP_SPLIT) or not ResourceLoader.exists(LOBBY_HOST):
		return ""
	var mp: Script = load(MP_SPLIT)
	if not bool(mp.get("on")) or bool(mp.wanted_lobby(lb)):
		return ""
	var owner := bool(lb.call("i_am_owner")) if lb.has_method("i_am_owner") else false
	var runs_here := str(load(LOBBY_HOST).call("chosen", lb)) == _my_id()
	if lb.has_method("front_game") and bool(lb.call("front_game")):
		return "FRONTLINES always runs the battle inside the host's window." if runs_here or owner else ""
	if runs_here and not owner:
		return "the battle runs on your PC but the lobby is someone else's. Create the lobby yourself and let them join."
	if owner and not runs_here:
		return "the battle runs on another player's PC. Set RUNS ON to you, or let that player create the lobby."
	if runs_here:
		return "the game does not split this mode."
	return ""


func _my_id() -> String:
	if not Engine.has_singleton("Steam"):
		return ""
	var steam = Engine.get_singleton("Steam")
	return str(steam.getSteamID()) if steam.has_method("getSteamID") else ""

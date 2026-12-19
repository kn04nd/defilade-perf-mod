extends TrenchNet
## TrenchNet with a faster can_place_surface (res://scripts/world/trench.gd:4492), the same answer.
##
## The game's version ends by testing the cell against every box the arena ever made in the match
## (game.arena.boxes: walls, traps, rubble, nests, fobs...). Boxes are never taken out of that array, only marked
## dead, so the test gets slower all match long. The AI pays it for every cell it tries: a general laying a mine tries
## up to 35 cells around every flag and base (RtsMines._ring), the engineer tries every cell of its arcs, which is
## where the 120-580 ms "[mines] ... stakes a mine" hitches of a long RTS match come from.
##
## Here the box test only reads the boxes the arena's own grid (Arena.box_indices_in, 14 m cells) lists around the
## cell. That grid lists every box under each cell its footprint touches, and boxes only shrink or move up after they
## are listed (Arena._resize_box, the dead-box zeroing, the lift at arena.gd:2088), so every box the full scan could
## hit is in the list: the answer is the same. Everything before the box test is the game's code, unchanged.

## set by the mod's self-test: compare every answer with the game's own version (slow, for testing only)
var dp_check := false
## calls through this version (shown in the mod's panel)
var dp_calls := 0
var dp_checked := 0
var dp_differed := 0


func can_place_surface(c: Vector2i, ignore_walls := false, ignore_traps := false, way_ok := false) -> bool:
	dp_calls += 1
	var got := _dp_place_surface(c, ignore_walls, ignore_traps, way_ok)
	if dp_check:
		dp_checked += 1
		if got != super.can_place_surface(c, ignore_walls, ignore_traps, way_ok):
			dp_differed += 1
	return got


func _dp_place_surface(c: Vector2i, ignore_walls: bool, ignore_traps: bool, way_ok: bool) -> bool:
	if not in_bounds(c) or cells.has(c) or works.has(c) or wire.has(c) or mines.has(c) or traps.has(c):
		return false
	var w := centre_of(c)
	if absf(w.x) > half - CELL or absf(w.z) > half - CELL:
		return false
	if Terraces.on and Terraces.rock_near(w, CELL * 0.75):
		return false
	if _carve_near(w, CELL * 0.5):
		return false
	if not _runs_clear(c, RUNS_SURFACE_CLEAR):
		return false
	if game == null or game.arena == null:
		return true
	if (not way_ok and _on_way(w)) or _on_point(w, CELL * 0.5):
		return false
	var r := CELL * 0.5
	var skip_dead := dead_box_fix()
	var arena = game.arena
	var boxes: Array = arena.boxes
	var n := boxes.size()
	for i in arena.box_indices_in(Rect2(w.x - r, w.z - r, r * 2.0, r * 2.0)):
		if i >= n:
			continue
		var b: Dictionary = boxes[i]
		if ignore_walls and b.get("wall", false):
			continue
		if ignore_traps and b.get("trap", false):
			continue
		if skip_dead and b.get("dead", false):
			continue
		var bc: Vector3 = b.center
		var bs: Vector3 = b.size
		if absf(w.x - bc.x) < bs.x * 0.5 + r and absf(w.z - bc.z) < bs.z * 0.5 + r:
			return false
	return true


## Self-test: the game's answer and this one for `count` cells spread over the map, with the time each took.
func dp_parity(count: int) -> Dictionary:
	var same := 0
	var differed := 0
	var t_game := 0
	var t_mine := 0
	var span := int(half / CELL) - 2
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for k in count:
		var c := cell_of(Vector3(rng.randf_range(-span, span) * CELL, 0.0, rng.randf_range(-span, span) * CELL))
		var flags := [k % 2 == 0, k % 3 == 0, k % 5 == 0]
		var t0 := Time.get_ticks_usec()
		var a := super.can_place_surface(c, flags[0], flags[1], flags[2])
		var t1 := Time.get_ticks_usec()
		var b := _dp_place_surface(c, flags[0], flags[1], flags[2])
		var t2 := Time.get_ticks_usec()
		t_game += t1 - t0
		t_mine += t2 - t1
		if a == b:
			same += 1
		else:
			differed += 1
	var boxes = game.arena.boxes if game != null and game.arena != null else []
	return {"cells": count, "same": same, "differed": differed, "boxes": boxes.size(),
		"game_us": t_game, "mod_us": t_mine}

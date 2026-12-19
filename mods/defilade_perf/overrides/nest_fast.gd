extends MgNest
## MgNest with a faster _pick (res://scripts/units/mg_nest.gd:2852), the same target.
##
## A manned machine-gun nest looks for a target every LOOK = 0.55 s with Game.near(position, sight 78 m)
## (game.gd:37088), which walks every 4 m bin of the square, occupied or not: 41 x 41 = 1681 dictionary probes a call.
## Late in a long match the engineers, outposts and generals have built dozens of nests: this was the "nest" line of the
## profiler, 37 ms of the battle's main thread a second at ~335 men. _dp_near returns the same men in the same order
## from the same bins, reading only the bins that hold men. _pick is the game's code line for line otherwise; it draws
## no random numbers.

var dp_calls := 0


static func _dp_near(g: Node, at: Vector3, radius: float) -> Array:
	var bins: Dictionary = g.get("_bins")
	if bins.is_empty():
		return g.get("soldiers")
	var r := int(ceil(radius / 4.0))
	var w := 2 * r + 1
	if w * w <= bins.size() * 2:
		return g.call("near", at, radius)
	var cx := int(floor(at.x / 4.0))
	var cz := int(floor(at.z / 4.0))
	var codes := PackedInt32Array()
	for k: Vector2i in bins:
		var dx := k.x - cx
		var dz := k.y - cz
		if dx >= -r and dx <= r and dz >= -r and dz <= r:
			codes.append((dz + r) * w + (dx + r))
	codes.sort()
	var out: Array = []
	for c in codes:
		out.append_array(bins[Vector2i(cx + c % w - r, cz + c / w - r)])
	return out


func _pick() -> Soldier:
	dp_calls += 1
	var origin: Vector3 = _muzzle.global_position if _muzzle != null else global_position + Vector3.UP * BORE_H

	var best: Soldier = null
	var best_d := _cls.sight_range * _cls.sight_range
	var pool: Array = game.soldiers
	if game.has_method("near"):
		var got: Array = _dp_near(game, global_position, _cls.sight_range)
		if not got.is_empty():
			pool = got
	var space := get_world_3d().direct_space_state

	var dark_r := NightSight.dark_reach(_cls.kind, _cls.sight_range)
	var dark2 := dark_r * dark_r if dark_r < INF else INF
	for other: Soldier in pool:


		if other.team == team or other.dead or other.downed or other.surrendered or other.stowed() or other.below or other.hidden_from(global_position):

			continue
		var d2: float = global_position.distance_squared_to(other.global_position)
		if d2 > best_d or (d2 > dark2 and not NightSight.shown(other)):
			continue
		var to: Vector3 = other.chest_position()
		if not _in_arc(atan2(to.x - global_position.x, to.z - global_position.z)):
			continue
		var q := PhysicsRayQueryParameters3D.create(origin, to,
			Soldier.LAYER_WORLD)
		q.collide_with_areas = false
		if not space.intersect_ray(q).is_empty():
			continue
		best_d = d2
		best = other
	return best

extends OutpostRunners
## OutpostRunners with a faster _think (res://scripts/logistics/outpost_runners.gd:534), the same result.
##
## Every outpost thinks twice a second and asks Game.near(centre, ALERT_R = 55 m) for the men around it. Game.near
## (game.gd:37088) walks every 4 m bin of the square, occupied or not: (2 x 14 + 1)^2 = 841 dictionary probes a call.
## Late in an RTS match the AI holds a dozen or more outposts, and with their medics (medics_fast.gd) this was the
## "outposts" line of the profiler: 49 ms of the battle's main thread a second at ~335 men.
## _dp_near returns the same men in the same order from the same bins, but only looks at the bins that hold men (a
## few hundred). _think is the game's code line for line, with only that call changed.

var dp_calls := 0


## Defaults, because a script swap calls _init() without arguments; it only stores the outpost, which the mod then
## puts back with every other variable.
func _init(p: Outpost = null) -> void:
	super(p)


## Game.near(at, radius), the same array: bins in dz-major, dx-minor order, each bin's men in bin order; the game's
## soldiers array itself when there are no bins yet, as the original returns it.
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


func _think() -> void:
	dp_calls += 1
	var g: Node = post.game

	var foe := false
	_foe_d = INF
	if g.has_method("near"):
		var around: Array = _dp_near(g, post.centre, ALERT_R)
		for o in around:
			if o == null or not is_instance_valid(o):
				continue
			var e: Soldier = o
			if e.team == post.team or e.dead or e.downed or e.surrendered:
				continue
			var ed := e.global_position.distance_to(post.centre)
			if ed <= ALERT_R:
				foe = true
				_foe_d = minf(_foe_d, ed)
	_alert = foe

	if _guard != null and not men.has(_guard):
		_guard = null
	if not post.built or men.size() < 2:
		_guard = null
	elif _guard == null:
		var best: Man = null
		var best_d := INF
		for m: Man in men:
			if m.act != Act.IDLE:
				continue
			var d: float = m.brain.body.global_position.distance_to(post.centre)
			if d < best_d:
				best_d = d
				best = m
		if best != null and best_d < 30.0:
			_guard = best

	if _guard != null and _guard.act == Act.GUARD:
		var gs: Soldier = _guard.brain.body
		var busy: bool = (_alert and _guard.brain.get("_target") != null) or _guard.brain.suspended
		_glasses(_guard, gs, not busy)
	if shelter != null:
		shelter.think()


	OutpostFight.think(post)

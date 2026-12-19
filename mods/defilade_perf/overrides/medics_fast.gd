extends OutpostMedics
## OutpostMedics with a faster _think (res://scripts/logistics/outpost_medics.gd:231), the same result.
##
## While its medevac pair is free, every outpost looks for downed men twice a second: Game.near(centre, REACH = 75 m),
## 1521 bin probes, then OutpostAid.widen, which asks Game.near(centre, ALONG = 150 m): 5929 bin probes a call, most of
## them empty (game.gd:37088). The AI buys a medevac pair for every built outpost (rts_outposts.gd:379-384).
## Both calls go through _dp_near (runners_fast.gd: the same men in the same order, only occupied bins read), and widen
## is the game's OutpostAid.widen (outpost_aid.gd:92) line for line with only its near call changed. _think is the
## game's code line for line otherwise.

var dp_calls := 0


## Defaults, because a script swap calls _init() without arguments; it only stores two references, which the mod
## then puts back with every other variable.
func _init(p: Outpost = null, r: OutpostRunners = null) -> void:
	super(p, r)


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


## OutpostAid.widen (outpost_aid.gd:92-121), its near call through _dp_near.
static func _dp_widen(p: Outpost, around: Array, inside: float) -> Array:
	if not OutpostAid.on or p == null or p.game == null:
		return around
	var g: Node = p.game
	var tr: TrenchNet = g.get("trench") as TrenchNet
	if tr == null or tr.runs == null or not g.has_method("near"):
		return around
	var sys: int = tr.runs.system_at(Vector2(p.centre.x, p.centre.z))
	if sys < 0:
		return around
	var out: Array = around
	var copied := false
	var far: Array = _dp_near(g, p.centre, OutpostAid.ALONG)
	for o in far:
		if o == null or not is_instance_valid(o):
			continue
		var c: Soldier = o
		if c.team != p.team or c.dead or not c.downed:
			continue
		var at: Vector3 = c.global_position

		if at.distance_to(p.centre) <= inside or around.has(c):
			continue
		if tr.runs.sdf(at.x, at.z) >= 0.0 or tr.runs.system_at(Vector2(at.x, at.z)) != sys:
			continue
		if not copied:
			out = around.duplicate()
			copied = true
		out.append(c)
	return out


func _think() -> void:
	dp_calls += 1
	var g: Node = post.game
	var tr: TrenchNet = g.get("trench") as TrenchNet
	if tr == null or tr.runs == null or not g.has_method("near"):
		return
	var sq := squad()



	for c0 in sq.rescuer.keys():
		var r0 = sq.rescuer[c0]
		if c0 == null or r0 == null or not is_instance_valid(c0) or not is_instance_valid(r0):
			sq.end_rescue(c0)
		elif c0.body.dead or not c0.body.downed or r0.body.dead or r0.body.downed:
			if (r0.body.dead or r0.body.downed) and not c0.body.dead and c0.body.downed:
				RopeRescue.rescuer_hit(sq, c0, r0)
			sq.end_rescue(c0)

	for cb in _roped.keys():
		if cb == null or not is_instance_valid(cb) or cb.body == null or not is_instance_valid(cb.body) or cb.body.dead or not cb.body.downed or cb.body.being_healed:

			_roped.erase(cb)
			sq.rope_wanted.erase(cb)
	if RopeRescue.enabled and not sq.rope_wanted.is_empty():
		RopeRescue.assign(sq)
	var free: Array = []
	for m in men:
		if _free(m):
			free.append(m)
	if free.is_empty():
		return
	var around: Array = _dp_near(g, post.centre, REACH)


	around = _dp_widen(post, around, REACH)
	var down: Array = []
	for o in around:
		if o == null or not is_instance_valid(o):
			continue
		var c: Soldier = o
		if c.team != post.team or c.dead or not c.downed or c.surrendered:
			continue
		if c.being_healed or c.being_dragged or c.evac_job != null or c.evac_claim != null or c.rope_by != null or c.rescue_holder != null or c.carrier != null:

			continue
		if c.brain == null or not is_instance_valid(c.brain) or _roped.has(c.brain):
			continue
		if not c.rescue_ready():
			continue
		down.append(c)
	if down.is_empty():
		return
	down.sort_custom(func(a: Soldier, b: Soldier) -> bool:
		return a.global_position.distance_squared_to(post.centre) < b.global_position.distance_squared_to(post.centre))
	for c: Soldier in down:
		if free.is_empty():
			break
		var at := c.global_position
		var out: float = tr.runs.sdf(at.x, at.z)

		var best: OutpostRunners.Man = null
		var best_d := INF
		for m in free:
			var d: float = (m as OutpostRunners.Man).brain.body.global_position.distance_to(at)
			if d < best_d:
				best_d = d
				best = m
		if best == null:
			break
		if out < 0.0:
			if sq.order_rescue(best.brain, c.brain):
				best.act = Act.OUT
				best.t = 0.0
				free.erase(best)
				sent += 1
		elif out <= ROPE_REACH and RopeRescue.enabled:
			var mid: Vector2 = tr.runs.ridge_point(Vector2(at.x, at.z), ROPE_REACH + 2.0)
			if mid == Vector2.INF:
				continue
			best.goal = Vector3.INF
			best.dropped_dir = Vector3(mid.x, -TrenchNet.DEPTH, mid.y)
			best.act = Act.TO_ROPE
			best.t = 0.0
			_roped[c.brain] = best
			free.erase(best)
			roped += 1

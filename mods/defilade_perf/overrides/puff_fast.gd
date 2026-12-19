extends PuffBatch
## PuffBatch with a faster _flush (res://scripts/fx/puff_batch.gd:217), the same picture.
##
## The game's _flush runs every drawn frame (PuffBatch.advance) and makes two RenderingServer calls per live puff
## (set_instance_transform, set_instance_color). With the separate render thread each call is queued to that thread
## one by one, so a battle with ~1500 smoke puffs pays ~3000 queued calls a frame. Here the rows are written into the
## batch's own float buffer (the layout of PuffBatch._write: a scaled identity basis, the position, the colour) and
## handed over in one MultiMesh.buffer set. The rows, the visible count and the bounds are the same.

var dp_check := false
## flushes through this version (shown in the mod's panel)
var dp_calls := 0
var dp_checked := 0
var dp_differed := 0


func _flush() -> void:
	dp_calls += 1
	if dp_check and active_slots.size() > 0:
		_dp_compare()
		return
	_dp_flush()


func _dp_flush() -> void:
	_flush_queued = false
	var n := active_slots.size()
	visible = n > 0
	if n == 0:
		_mm.visible_instance_count = 0
		return
	# take the buffer out of the member so writing it does not copy it
	var buf := _buffer
	_buffer = PackedFloat32Array()
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var o := 0
	for row in n:
		var i: int = active_slots[row]
		var s: float = draw_scale[i]
		var at: Vector3 = positions[i]
		var col: Color = tint[i]
		buf[o] = s
		buf[o + 1] = 0.0
		buf[o + 2] = 0.0
		buf[o + 3] = at.x
		buf[o + 4] = 0.0
		buf[o + 5] = s
		buf[o + 6] = 0.0
		buf[o + 7] = at.y
		buf[o + 8] = 0.0
		buf[o + 9] = 0.0
		buf[o + 10] = s
		buf[o + 11] = at.z
		buf[o + 12] = col.r
		buf[o + 13] = col.g
		buf[o + 14] = col.b
		buf[o + 15] = col.a
		o += STRIDE
		var extent := Vector3(s, s, s)
		lo = lo.min(at - extent)
		hi = hi.max(at + extent)
	_mm.buffer = buf
	_buffer = buf
	_mm.visible_instance_count = n
	var bounds := AABB(lo, (hi - lo).max(Vector3.ONE * 0.01))
	_mm.custom_aabb = bounds
	custom_aabb = bounds


## Self-test: the game's rows, then these rows, compared float by float (reads the buffer back: slow).
func _dp_compare() -> void:
	var n := active_slots.size()
	super._flush()
	var theirs := _mm.buffer
	var aabb_theirs := custom_aabb
	_dp_flush()
	var mine := _mm.buffer
	dp_checked += 1
	var same := aabb_theirs.is_equal_approx(custom_aabb)
	for k in n * STRIDE:
		if not is_equal_approx(theirs[k], mine[k]):
			same = false
			break
	if not same:
		dp_differed += 1

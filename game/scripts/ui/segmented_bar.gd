## A notched, segmented readout bar for the HUD. Segments fill left to right
## with a partial final cell, so the bar stays readable at any value without
## looking like a generic progress widget.
class_name SegmentedBar
extends Control

var value := 100.0:
	set(next):
		value = next
		queue_redraw()

var max_value := 100.0:
	set(next):
		max_value = maxf(next, 0.001)
		queue_redraw()

var segments := 10:
	set(next):
		segments = maxi(next, 1)
		queue_redraw()

var fill_color := Color("#E5484D"):
	set(next):
		fill_color = next
		queue_redraw()

var track_color := Color(0.035, 0.048, 0.066, 0.95)
var edge_color := Color(0.35, 0.44, 0.52, 0.28)
var gap := 2.0
var pulse := false

var _clock := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	set_process(false)


func _process(delta: float) -> void:
	_clock += delta
	queue_redraw()


func _draw() -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	var count := segments
	var total_gap := gap * float(count - 1)
	var segment_width := maxf((size.x - total_gap) / float(count), 1.0)
	var fraction := clampf(value / max_value, 0.0, 1.0)

	# The track is one long beveled slot; the lit cells sit inside it.
	var track := _bevel(Rect2(Vector2.ZERO, size), 2.0)
	draw_colored_polygon(track, track_color)
	var outline := track.duplicate()
	outline.append(track[0])
	draw_polyline(outline, edge_color, 1.0)

	var hot := pulse and fraction >= 0.8
	var shine := 0.0
	if hot:
		shine = 0.10 + 0.08 * sin(_clock * 7.0)

	for index in count:
		var lit := clampf(fraction * float(count) - float(index), 0.0, 1.0)
		if lit <= 0.0:
			continue
		var cell := Rect2(
			float(index) * (segment_width + gap) + 1.0,
			1.0,
			maxf(segment_width * lit - 2.0, 1.0),
			maxf(size.y - 2.0, 1.0)
		)
		var color := fill_color
		if lit < 1.0:
			# A partially filled cell fades toward the empty track so the tip
			# reads as an in-progress amount instead of a hard cutoff.
			color = color.lerp(track_color, 0.25)
		if shine > 0.0:
			color = color.lerp(Color.WHITE, shine)
		var points := _bevel(cell, 1.0)
		draw_colored_polygon(points, color)
		if cell.size.y > 5.0:
			draw_line(
				Vector2(cell.position.x + 1.0, cell.position.y + 1.0),
				Vector2(cell.position.x + cell.size.x - 1.0, cell.position.y + 1.0),
				color.lightened(0.24),
				1.0
			)


func _bevel(rect: Rect2, cut: float) -> PackedVector2Array:
	var c := minf(cut, minf(rect.size.x, rect.size.y) * 0.5)
	var x := rect.position.x
	var y := rect.position.y
	var w := rect.size.x
	var h := rect.size.y
	return PackedVector2Array([
		Vector2(x + c, y),
		Vector2(x + w - c, y),
		Vector2(x + w, y + c),
		Vector2(x + w, y + h - c),
		Vector2(x + w - c, y + h),
		Vector2(x + c, y + h),
		Vector2(x, y + h - c),
		Vector2(x, y + c),
	])


func set_hot(enabled: bool) -> void:
	if pulse == enabled:
		return
	pulse = enabled
	set_process(enabled)
	queue_redraw()

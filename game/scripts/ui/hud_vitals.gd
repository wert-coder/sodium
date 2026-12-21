class_name HudVitals
extends Control
## Bottom-left body readout. The named bars and condition label stay public so
## combat, movement, and the test suites keep their existing contract.

var vitals_panel: PanelContainer
var health_bar: SegmentedBar
var health_value_label: Label
var condition_label: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()


func _build() -> void:
	vitals_panel = PanelContainer.new()
	vitals_panel.name = "VitalsPanel"
	vitals_panel.anchor_left = 0.0
	vitals_panel.anchor_right = 0.0
	vitals_panel.anchor_top = 1.0
	vitals_panel.anchor_bottom = 1.0
	vitals_panel.offset_left = 24.0
	vitals_panel.offset_right = 344.0
	vitals_panel.offset_top = -166.0
	vitals_panel.offset_bottom = -68.0
	vitals_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals_panel.add_theme_stylebox_override(
		"panel", UIStyle.panel_box(UIStyle.TEAL, 12.0)
	)
	add_child(vitals_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	vitals_panel.add_child(box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 7)
	box.add_child(header)

	var icon := VitalsIcon.new()
	icon.kind = "health"
	icon.color = UIStyle.DANGER
	icon.custom_minimum_size = Vector2(14.0, 14.0)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(icon)

	var title := Label.new()
	title.text = "VITALS"
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color("#8B9CA8"))
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	condition_label = Label.new()
	condition_label.name = "ConditionLabel"
	condition_label.text = "STEADY"
	condition_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	condition_label.add_theme_font_size_override("font_size", 10)
	condition_label.add_theme_color_override("font_color", Color("#8FA5A0"))
	header.add_child(condition_label)

	var health_row := HBoxContainer.new()
	health_row.add_theme_constant_override("separation", 8)
	box.add_child(health_row)

	var health_tag := _vitals_tag("HP", UIStyle.DANGER)
	health_row.add_child(health_tag)

	health_bar = SegmentedBar.new()
	health_bar.name = "HealthBar"
	health_bar.max_value = 100.0
	health_bar.value = 100.0
	health_bar.segments = 10
	health_bar.fill_color = UIStyle.TEAL
	health_bar.custom_minimum_size = Vector2(0.0, 14.0)
	health_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	health_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	health_row.add_child(health_bar)

	health_value_label = Label.new()
	health_value_label.text = "100"
	health_value_label.custom_minimum_size = Vector2(42.0, 0.0)
	health_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	health_value_label.add_theme_font_size_override("font_size", 14)
	health_value_label.add_theme_color_override("font_color", Color("#D8E2E8"))
	health_row.add_child(health_value_label)


func _vitals_tag(text: String, color: Color) -> Label:
	var tag := Label.new()
	tag.text = text
	tag.custom_minimum_size = Vector2(20.0, 0.0)
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag.add_theme_font_size_override("font_size", 10)
	tag.add_theme_color_override("font_color", Color(color.r, color.g, color.b, 0.82))
	return tag


func set_health(value: float) -> void:
	if health_bar:
		health_bar.value = clampf(value, 0.0, 100.0)
		var fraction := health_bar.value / 100.0
		if fraction >= 0.6:
			health_bar.fill_color = UIStyle.TEAL
		elif fraction >= 0.3:
			health_bar.fill_color = UIStyle.GOLD.lerp(
				UIStyle.TEAL, (fraction - 0.3) / 0.3
			)
		else:
			health_bar.fill_color = UIStyle.DANGER.lerp(
				UIStyle.GOLD, fraction / 0.3
			)
	if health_value_label != null:
		health_value_label.text = "%d" % roundi(health_bar.value)
		health_value_label.add_theme_color_override(
			"font_color",
			Color("#F08A8D") if health_bar.value < 30.0 else Color("#D8E2E8")
		)


## Body-condition strip above the health bar. Empty text hides it.
func set_condition(text: String, color := Color("#8FA5A0")) -> void:
	if condition_label == null:
		return
	condition_label.text = text
	condition_label.add_theme_color_override("font_color", color)


class VitalsIcon extends Control:
	var kind := "health"
	var color := Color.WHITE

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var center := size * 0.5
		if kind == "health":
			var lobe := color
			lobe.a *= 0.92
			draw_circle(center + Vector2(-3.0, -2.2), 3.8, lobe)
			draw_circle(center + Vector2(3.0, -2.2), 3.8, lobe)
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(-6.9, 0.2),
				center + Vector2(6.9, 0.2),
				center + Vector2(0.0, 7.0),
			]), color)
		else:
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(-1.5, -7.0),
				center + Vector2(4.8, -7.0),
				center + Vector2(-1.0, 0.2),
				center + Vector2(3.8, 0.2),
				center + Vector2(-4.8, 7.0),
				center + Vector2(-0.6, 1.1),
				center + Vector2(-4.2, 1.1),
			]), color)

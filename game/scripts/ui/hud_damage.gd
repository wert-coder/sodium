class_name HudDamage
extends Control
## Full-screen damage tint shared by incoming fire and vehicle hits.
## Display-only: it never captures input and fades itself out.

const DAMAGE_FLASH_SECONDS := 0.3
## Reduced-motion keeps the edge cue but drops the full-screen pulse to about
## a third of its default brightness.
const REDUCED_FLASH_SCALE := 0.35

var damage_overlay: ColorRect
var _flash := 0.0
var _flash_color := Color(0.72, 0.06, 0.06)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	damage_overlay = ColorRect.new()
	damage_overlay.name = "DamageOverlay"
	damage_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	damage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_overlay.color = Color(0.72, 0.06, 0.06, 0.0)
	add_child(damage_overlay)


## Multiplier applied to the flash brightness. Defaults to full strength;
## reduced motion keeps the edge cue but softens the full-screen pulse.
func flash_scale() -> float:
	return REDUCED_FLASH_SCALE if AccessibilitySettings.is_reduce_motion() else 1.0


## Red screen edge when police fire lands on the player.
func flash_damage() -> void:
	_flash = DAMAGE_FLASH_SECONDS
	_flash_color = Color(0.72, 0.06, 0.06)
	if damage_overlay:
		damage_overlay.color = Color(_flash_color, 0.18 * flash_scale())


## Amber edge on a vehicle crash; the caller also updates the body strip.
func flash_vehicle() -> void:
	_flash_color = Color(0.82, 0.38, 0.08)
	_flash = DAMAGE_FLASH_SECONDS * 0.8
	if damage_overlay:
		damage_overlay.color = Color(_flash_color, 0.12 * flash_scale())


func _process(delta: float) -> void:
	if _flash <= 0.0:
		return
	_flash = maxf(0.0, _flash - delta)
	if damage_overlay:
		var flash_color := _flash_color
		flash_color.a = 0.18 * (_flash / DAMAGE_FLASH_SECONDS) * flash_scale()
		damage_overlay.color = flash_color

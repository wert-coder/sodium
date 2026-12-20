class_name ArrestPenalty
extends Node
## Owns the money and feedback consequence of an arrest (E6-6).
##
## PoliceDirector decides when a compliant suspect has been taken in and emits
## `player_arrested`. This node moves the player back to the safehouse, charges
## the fine once, flashes the BUSTED overlay, and autosaves the result. Keeping
## the cash rule here mirrors DeathPenalty and leaves the director free of
## economy state.

const OVERLAY_TITLE := "BUSTED"
const OVERLAY_HOLD := 2.2

var player: PlayerController = null
var hud: HUD = null
var police: PoliceDirector = null
var pending_fine := 0
var last_fine := 0
var total_fined := 0
var busts := 0

var _overlay_time := 0.0


func setup(
	player_ref: PlayerController,
	hud_ref: HUD,
	police_ref: PoliceDirector
) -> void:
	player = player_ref
	hud = hud_ref
	police = police_ref
	if police != null and not police.player_arrested.is_connected(_on_player_arrested):
		police.player_arrested.connect(_on_player_arrested)


func _process(delta: float) -> void:
	if _overlay_time <= 0.0:
		return
	_overlay_time = maxf(0.0, _overlay_time - delta)
	if _overlay_time <= 0.0 and hud != null:
		hud.hide_death()


func _on_player_arrested(_district: int, fine: int) -> void:
	pending_fine = fine
	busts += 1
	if player != null and player.has_method("arrest"):
		player.call("arrest")
	_settle()


func _settle() -> void:
	var fine := pending_fine
	pending_fine = 0
	last_fine = fine
	if fine > 0:
		GameState.add_money(-fine)
		total_fined += fine
	if hud != null:
		var detail := "Fine $%d — heat cleared" % fine
		if fine <= 0:
			detail = "No cash to fine — heat cleared"
		hud.show_death(OVERLAY_TITLE, detail, "Released at the safehouse — heat cleared")
		_overlay_time = OVERLAY_HOLD
	if fine > 0:
		GameState.show_toast("Busted — fine $%d" % fine)
	else:
		GameState.show_toast("Busted — no cash to lose")
	SaveManager.autosave("arrest")


## Hides the overlay immediately. Acceptance probes call this instead of
## waiting out the hold in real time.
func dismiss_overlay() -> void:
	_overlay_time = 0.0
	if hud != null:
		hud.hide_death()

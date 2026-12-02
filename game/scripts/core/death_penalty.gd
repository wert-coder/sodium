class_name DeathPenalty
extends Node
## Owns the money and feedback consequence of a death (E3-3).
##
## PlayerController owns health, the death hold, and the safehouse respawn.
## This node listens to its signals, previews the medical bill on the knockout
## overlay, charges it once when the player wakes, and autosaves the result.
## Keeping the cash rule here leaves the player controller free of economy state.

## Medical bill: 10% of cash on hand, capped so one death cannot wipe progress.
const CASH_RATE := 0.1
const CASH_CAP := 500
const OVERLAY_TITLE := "KNOCKED OUT"

var player: PlayerController = null
var hud: HUD = null
var pending_bill := 0
var last_bill := 0
var total_paid := 0


func setup(player_ref: PlayerController, hud_ref: HUD) -> void:
	player = player_ref
	hud = hud_ref
	if player == null:
		return
	if not player.died.is_connected(_on_player_died):
		player.died.connect(_on_player_died)
	if not player.respawned.is_connected(_on_player_respawned):
		player.respawned.connect(_on_player_respawned)


## The bill a death would charge right now. Pure calculation; money changes
## only when the player actually respawns.
func preview_bill() -> int:
	return mini(CASH_CAP, int(floor(float(GameState.money) * CASH_RATE)))


func _on_player_died() -> void:
	pending_bill = preview_bill()
	if hud == null:
		return
	var detail := "No cash to lose"
	if pending_bill > 0:
		detail = "Medical bill $%d" % pending_bill
	hud.show_death(OVERLAY_TITLE, detail)


func _on_player_respawned() -> void:
	var bill := pending_bill
	pending_bill = 0
	last_bill = bill
	if bill > 0:
		GameState.add_money(-bill)
		total_paid += bill
	if hud:
		hud.hide_death()
	if bill > 0:
		GameState.show_toast("Knocked out — medical bill $%d" % bill)
	else:
		GameState.show_toast("Knocked out — no cash to lose")
	SaveManager.autosave("respawn")

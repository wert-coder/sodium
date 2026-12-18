extends Node
## Global session state: money, notification history, and broadcast signals.
## Owns data only; never references scene nodes.

signal money_changed(amount: int)
signal toast(message: String)
signal notification(category: String, message: String)

const STARTING_MONEY := 250
const MAX_NOTIFICATIONS := 40

const CATEGORY_MISSION := "MISSION"
const CATEGORY_JOB := "JOB"
const CATEGORY_CONTACT := "CONTACT"
const CATEGORY_STORY := "STORY"
const CATEGORY_POLICE := "POLICE"
const CATEGORY_ECONOMY := "ECONOMY"
const CATEGORY_SYSTEM := "SYSTEM"

var money: int = STARTING_MONEY
## Newest last. The HUD toast and the job log both read this so a notification
## survives long enough to be reviewed instead of disappearing with the fade.
var notifications: Array[Dictionary] = []


func reset() -> void:
	set_money(STARTING_MONEY)


func add_money(amount: int) -> void:
	set_money(money + amount)


func set_money(amount: int) -> void:
	money = maxi(0, amount)
	money_changed.emit(money)


## Compatibility entry point for older callers: the category is inferred from
## the wording, then recorded and broadcast exactly like an explicit notify().
func show_toast(message: String) -> void:
	notify(infer_category(message), message)


## Records one categorised notification. Callers that know their domain should
## use this directly; show_toast() remains the low-friction path.
func notify(category: String, message: String) -> void:
	_append_notification(category, message)
	toast.emit(message)


## Records a notification without flashing the HUD toast. Secondary updates,
## such as a reputation tier reached by finishing a job, use this so they do
## not replace the job's own payout or failure message.
func record(category: String, message: String) -> void:
	_append_notification(category, message)


func _append_notification(category: String, message: String) -> void:
	var entry := {
		"category": category,
		"message": message,
		"time": Time.get_time_string_from_system(),
	}
	notifications.append(entry)
	while notifications.size() > MAX_NOTIFICATIONS:
		notifications.pop_front()
	notification.emit(category, message)


## Classifies a legacy toast so the log is still useful without touching every
## caller. Specific domains win over the generic money/system wording.
static func infer_category(message: String) -> String:
	var text := message.to_lower()
	if text.contains("story") or text.contains("act 1") or text.contains("chapter "):
		return CATEGORY_STORY
	if text.contains("mission") or text.contains("checkpoint"):
		return CATEGORY_MISSION
	if (
		text.contains("courier")
		or text.contains("theft")
		or text.contains("shakedown")
		or text.contains("debtor")
		or text.contains("parcel")
		or text.contains("vulture")
		or text.contains("car handed")
	):
		return CATEGORY_JOB
	if (
		text.contains("police")
		or text.contains("heat")
		or text.contains("wanted")
		or text.contains("siren")
		or text.contains("alarm")
		or text.contains("lock-up")
		or text.contains("lockup")
	):
		return CATEGORY_POLICE
	if (
		text.contains("$")
		or text.contains("ammo")
		or text.contains("rounds")
		or text.contains("repair")
		or text.contains("bought")
		or text.contains("sold")
		or text.contains("bill")
		or text.contains("cash")
		or text.contains("rested")
	):
		return CATEGORY_ECONOMY
	return CATEGORY_SYSTEM

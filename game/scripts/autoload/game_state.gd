extends Node
## Global session state: money and broadcast signals.
## Owns data only; never references scene nodes.

signal money_changed(amount: int)
signal toast(message: String)

const STARTING_MONEY := 250

var money: int = STARTING_MONEY


func reset() -> void:
	set_money(STARTING_MONEY)


func add_money(amount: int) -> void:
	set_money(money + amount)


func set_money(amount: int) -> void:
	money = maxi(0, amount)
	money_changed.emit(money)


func show_toast(message: String) -> void:
	toast.emit(message)

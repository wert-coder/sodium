class_name PromptManager
extends RefCounted
## Priority arbitration for one line of HUD text.
##
## A channel has one base line (the mission's own prompt or objective) and any
## number of non-empty owner claims. Higher priority wins; equal priorities
## keep the current behavior where the most recently registered source wins.
## A source updating its own text keeps its registration order, and claims
## from freed objects are dropped before any read.

const PRIORITY_CONTEXT := 10
const PRIORITY_ACTIVITY := 20
const PRIORITY_CRITICAL := 30

var _base := ""
var _claims: Dictionary = {}
var _next_order := 0


func set_base(text: String) -> bool:
	if _base == text:
		return false
	_base = text
	return true


func get_base() -> String:
	return _base


## Sets or clears one owner's claim. Returns true when the resolved state may
## have changed, so the HUD can skip redundant label writes.
func set_override(
	text: String,
	source: Object = null,
	priority: int = PRIORITY_ACTIVITY
) -> bool:
	var key: Object = source if source != null else self
	if text.is_empty():
		if not _claims.has(key):
			return false
		_claims.erase(key)
		return true
	var existing: Dictionary = _claims.get(key, {})
	if existing.is_empty():
		_next_order += 1
		_claims[key] = {
			"text": text,
			"priority": priority,
			"order": _next_order,
		}
		return true
	if (
		str(existing.get("text", "")) == text
		and int(existing.get("priority", 0)) == priority
	):
		return false
	existing["text"] = text
	existing["priority"] = priority
	_claims[key] = existing
	return true


## True when a live source other than `exclude` owns a non-empty claim.
func has_override(exclude: Object = null) -> bool:
	for key in _claims.keys():
		if not is_instance_valid(key):
			_claims.erase(key)
			continue
		if exclude != null and key == exclude:
			continue
		if not str(_claims[key].get("text", "")).is_empty():
			return true
	return false


## The winning raw string, or the base line when no claim is active.
func resolve() -> String:
	var claim := resolve_claim()
	if claim.is_empty():
		return _base
	return str(claim.get("text", ""))


## Winning claim as `{text, source, priority}`, or empty for the base line.
func resolve_claim() -> Dictionary:
	var best: Dictionary = {}
	var best_priority := -2147483648
	var best_order := -1
	for key in _claims.keys():
		if not is_instance_valid(key):
			_claims.erase(key)
			continue
		var claim: Dictionary = _claims[key]
		var priority := int(claim.get("priority", 0))
		var order := int(claim.get("order", 0))
		if (
			best.is_empty()
			or priority > best_priority
			or (priority == best_priority and order > best_order)
		):
			best = {
				"text": str(claim.get("text", "")),
				"source": key,
				"priority": priority,
			}
			best_priority = priority
			best_order = order
	return best


func active_priority() -> int:
	var claim := resolve_claim()
	return int(claim.get("priority", 0)) if not claim.is_empty() else 0


func claim_count() -> int:
	for key in _claims.keys():
		if not is_instance_valid(key):
			_claims.erase(key)
	return _claims.size()

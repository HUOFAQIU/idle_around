class_name WorkbenchUndoStack
extends RefCounted

const MAX_STEPS: int = 40

var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []


func clear() -> void:
	_undo.clear()
	_redo.clear()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func push(label: String, before: Dictionary, after: Dictionary, merge_key: String = "") -> bool:
	if before == after:
		return false
	if not merge_key.is_empty() and not _undo.is_empty():
		var top: Dictionary = _undo[_undo.size() - 1]
		if String(top.get("merge_key", "")) == merge_key:
			top["after"] = after.duplicate(true)
			top["label"] = label
			_redo.clear()
			if top["before"] == top["after"]:
				_undo.pop_back()
				return false
			return true
	_undo.append({
		"label": label,
		"before": before.duplicate(true),
		"after": after.duplicate(true),
		"merge_key": merge_key,
	})
	while _undo.size() > MAX_STEPS:
		_undo.remove_at(0)
	_redo.clear()
	return true


func pop_undo() -> Dictionary:
	if _undo.is_empty():
		return {}
	var step: Dictionary = _undo.pop_back()
	_redo.append(step)
	return step


func pop_redo() -> Dictionary:
	if _redo.is_empty():
		return {}
	var step: Dictionary = _redo.pop_back()
	_undo.append(step)
	return step

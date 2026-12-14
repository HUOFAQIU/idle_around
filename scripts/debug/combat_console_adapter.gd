class_name CombatConsoleAdapter extends RefCounted

var enabled: bool = true

var _bus: BattleEventBus


func _init(bus: BattleEventBus) -> void:
	_bus = bus
	if _bus != null:
		_bus.emitted.connect(_on_event)


func _on_event(event: BattleEvent) -> void:
	if not enabled or event.category != BattleEvent.CATEGORY_LOG:
		return
	var text := String(event.fields.get("text", ""))
	var color: Color = event.fields.get("color", Color.WHITE)
	print_rich("[color=#%s]%s[/color]" % [color.to_html(false), text])

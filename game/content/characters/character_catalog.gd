class_name CharacterCatalog
extends RefCounted

const CHARACTER_PATHS: Array[String] = [
	"res://game/content/characters/characters/little_nun.tres",
	"res://game/content/characters/characters/rabbit.tres",
	"res://game/content/characters/characters/wolf_warrior.tres",
	"res://game/content/characters/characters/san.tres",
]

static var _cache: Array[CharacterDefinition] = []


static func all() -> Array[CharacterDefinition]:
	if _cache.is_empty():
		for path in CHARACTER_PATHS:
			var character := ResourceLoader.load(path) as CharacterDefinition
			if character != null:
				_cache.append(character)
	return _cache.duplicate()


static func get_by_id(character_id: StringName) -> CharacterDefinition:
	for character in all():
		if character.id == character_id:
			return character
	return null


static func default_character() -> CharacterDefinition:
	var characters := all()
	return characters[0] if not characters.is_empty() else null

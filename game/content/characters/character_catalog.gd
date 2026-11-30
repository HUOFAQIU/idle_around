class_name CharacterCatalog
extends RefCounted

const SMALL_COAL_LAMP: CharacterDefinition = preload(
		"res://game/content/characters/characters/small_coal_lamp.tres")
const LOVE_CHAN: CharacterDefinition = preload(
		"res://game/content/characters/characters/love_chan.tres")


static func all() -> Array[CharacterDefinition]:
	var result: Array[CharacterDefinition] = [SMALL_COAL_LAMP, LOVE_CHAN]
	return result


static func get_by_id(character_id: StringName) -> CharacterDefinition:
	for character in all():
		if character.id == character_id:
			return character
	return null


static func default_character() -> CharacterDefinition:
	return SMALL_COAL_LAMP

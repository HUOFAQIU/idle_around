class_name CharacterCatalog
extends RefCounted

const SMALL_COAL_LAMP: CharacterDefinition = preload(
		"res://game/content/characters/characters/small_coal_lamp.tres")
const LITTLE_NUN: CharacterDefinition = preload(
		"res://game/content/characters/characters/little_nun.tres")
const RABBIT: CharacterDefinition = preload(
		"res://game/content/characters/characters/rabbit.tres")
const WOLF_WARRIOR: CharacterDefinition = preload(
		"res://game/content/characters/characters/wolf_warrior.tres")


static func all() -> Array[CharacterDefinition]:
	var result: Array[CharacterDefinition] = [
		SMALL_COAL_LAMP,
		LITTLE_NUN,
		RABBIT,
		WOLF_WARRIOR,
	]
	return result


static func get_by_id(character_id: StringName) -> CharacterDefinition:
	for character in all():
		if character.id == character_id:
			return character
	return null


static func default_character() -> CharacterDefinition:
	return SMALL_COAL_LAMP

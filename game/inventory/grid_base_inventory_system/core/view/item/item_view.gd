extends Control
class_name ItemView

const SoulOverlay := preload("res://game/inventory/grid_base_inventory_system/core/view/item/soul_item_overlay.gd")
const ITEM_NAME_FONT_RATIO : float = 0.2
const ITEM_NAME_MIN_FONT_SIZE : int = 12
const ITEM_NAME_MAX_FONT_SIZE : int = 20
const ITEM_NAME_OUTLINE_SIZE : int = 2

var stack_num_font: Font
var stack_num_font_size: int
var stack_num_margin: int = 4
var stack_num_color: Color = GameTheme.STACK_NUM

var data: ItemData
var base_size: int:
	set(value):
		if base_size == value:
			return
		base_size = value
		call_deferred("recalculate_size")
var _name_label: Label
var _soul_overlay: SoulOverlay


@warning_ignore("shadowed_variable")
func _init(
		data: ItemData,
		base_size: int,
		stack_num_font: Font = null,
		stack_num_font_size: int = 16,
		stack_num_margin: int = 2,
		stack_num_color: Color = GameTheme.STACK_NUM
) -> void:
	self.data = data
	self.base_size = base_size
	self.stack_num_font = stack_num_font if stack_num_font else get_theme_font("font")
	self.stack_num_font_size = stack_num_font_size
	self.stack_num_margin = stack_num_margin
	self.stack_num_color = stack_num_color
	recalculate_size()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if data.material:
		material = data.material.duplicate()
	elif GBIS.item_material:
		material = GBIS.item_material.duplicate()
	if data is SoulData:
		_soul_overlay = SoulOverlay.new(self, data as SoulData)
	data.sig_refresh.connect(_on_data_refresh)


func _ready() -> void:
	if _shows_name_label():
		_name_label = _make_name_label()
		_refresh_name_label()
	if _soul_overlay != null:
		_soul_overlay.attach()


func _exit_tree() -> void:
	if _soul_overlay != null:
		_soul_overlay.detach()


func recalculate_size() -> void:
	size = Vector2(data.columns * base_size, data.rows * base_size)
	queue_redraw()
	_refresh_name_label()
	if _soul_overlay != null:
		_soul_overlay.sync_visuals()


func _draw() -> void:
	if data.icon:
		draw_texture_rect(data.icon, Rect2(Vector2.ZERO, size), false)
	if data is StackableData:
		var text_size := stack_num_font.get_string_size(
				str(data.current_amount),
				HORIZONTAL_ALIGNMENT_RIGHT,
				-1,
				stack_num_font_size
		)
		var pos := Vector2(
				size.x - text_size.x - stack_num_margin,
				size.y - stack_num_font.get_descent(stack_num_font_size) - stack_num_margin
		)
		draw_string(
				stack_num_font,
				pos,
				str(data.current_amount),
				HORIZONTAL_ALIGNMENT_RIGHT,
				-1,
				stack_num_font_size,
				stack_num_color
		)
	if material is ShaderMaterial:
		var shader_mat := material as ShaderMaterial
		for param_name in data.shader_params.keys():
			if _soul_overlay != null and _soul_overlay.overrides_shader_param(String(param_name)):
				continue
			shader_mat.set_shader_parameter(param_name, data.shader_params[param_name])


func _on_data_refresh() -> void:
	queue_redraw()
	_refresh_name_label()
	if _soul_overlay != null:
		_soul_overlay.sync_visuals()


func _shows_name_label() -> bool:
	return (
			data is SoulData
			or data is MapItemData
	)


func _make_name_label() -> Label:
	var label := Label.new()
	label.name = "ItemNameLabel"
	label.text = data.item_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.clip_text = true
	label.add_theme_color_override("font_color", GameTheme.TEXT_PRIMARY)
	label.add_theme_color_override("font_outline_color", GameTheme.SOUL_NAME_OUTLINE)
	label.add_theme_constant_override("outline_size", ITEM_NAME_OUTLINE_SIZE)
	add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return label


func _refresh_name_label() -> void:
	if _name_label == null:
		return
	var font_size := clampi(
			roundi(size.x * ITEM_NAME_FONT_RATIO), ITEM_NAME_MIN_FONT_SIZE, ITEM_NAME_MAX_FONT_SIZE
	)
	_name_label.add_theme_font_size_override("font_size", font_size)
	if _name_label.text != data.item_name:
		_name_label.text = data.item_name

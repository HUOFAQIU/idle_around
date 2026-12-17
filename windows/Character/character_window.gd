class_name CharacterWindow
extends BaseWindow

signal open_all_vessels_requested
signal close_all_vessels_requested

const PROFILE_TITLE_FONT_SIZE: int = 24

var _vessel_open_query: Callable = Callable()
var _bound_grid: ContainerData = null

@onready var vessel_grid: InventoryView = $VBox/VesselGrid
@onready var info_label: RichTextLabel = $VBox/InfoLabel
@onready var vessel_section_label: Label = $VBox/VesselToolbar/VesselSectionLabel
@onready var open_all_vessels_button: Button = $VBox/VesselToolbar/OpenAllVesselsButton
@onready var close_all_vessels_button: Button = $VBox/VesselToolbar/CloseAllVesselsButton


func _init() -> void:
	input_ports = LinkPorts.NONE
	output_ports = LinkPorts.BOTTOM


func _ready() -> void:
	super()

	title = "人物窗口"
	vessel_section_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	vessel_section_label.add_theme_color_override("font_color", GameTheme.TEXT_SECONDARY)
	open_all_vessels_button.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	close_all_vessels_button.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	open_all_vessels_button.pressed.connect(open_all_vessels_requested.emit)
	close_all_vessels_button.pressed.connect(close_all_vessels_requested.emit)

	_bound_grid = Equipment.vessel_grid()
	vessel_grid.bind(_bound_grid)
	if _bound_grid != null:
		if not _bound_grid.item_added.is_connected(_on_vessel_grid_item_added):
			_bound_grid.item_added.connect(_on_vessel_grid_item_added)
		if not _bound_grid.item_removed.is_connected(_on_vessel_grid_item_removed):
			_bound_grid.item_removed.connect(_on_vessel_grid_item_removed)
		if not _bound_grid.cleared.is_connected(refresh_vessel_buttons):
			_bound_grid.cleared.connect(refresh_vessel_buttons)
	if not Inventory.sig_inv_refresh.is_connected(refresh_vessel_buttons):
		Inventory.sig_inv_refresh.connect(refresh_vessel_buttons)
	GameFlow.active_character_changed.connect(_on_active_character_changed)
	_render_profile()
	refresh_vessel_buttons()


func _exit_tree() -> void:
	if GameFlow.active_character_changed.is_connected(_on_active_character_changed):
		GameFlow.active_character_changed.disconnect(_on_active_character_changed)
	if Inventory.sig_inv_refresh.is_connected(refresh_vessel_buttons):
		Inventory.sig_inv_refresh.disconnect(refresh_vessel_buttons)
	if _bound_grid != null:
		if _bound_grid.item_added.is_connected(_on_vessel_grid_item_added):
			_bound_grid.item_added.disconnect(_on_vessel_grid_item_added)
		if _bound_grid.item_removed.is_connected(_on_vessel_grid_item_removed):
			_bound_grid.item_removed.disconnect(_on_vessel_grid_item_removed)
		if _bound_grid.cleared.is_connected(refresh_vessel_buttons):
			_bound_grid.cleared.disconnect(refresh_vessel_buttons)
		_bound_grid = null


func bind_vessel_open_query(query: Callable) -> void:
	_vessel_open_query = query
	refresh_vessel_buttons()


func refresh_vessel_buttons() -> void:
	if open_all_vessels_button == null or close_all_vessels_button == null:
		return
	var vessels := Equipment.equipped_vessels()
	if vessels.is_empty():
		open_all_vessels_button.disabled = true
		close_all_vessels_button.disabled = true
		return
	var open_count: int = 0
	if _vessel_open_query.is_valid():
		for vessel in vessels:
			if bool(_vessel_open_query.call(vessel)):
				open_count += 1
	open_all_vessels_button.disabled = open_count >= vessels.size()
	close_all_vessels_button.disabled = open_count == 0


func _on_vessel_grid_item_added(_item_data: ItemData, _grids: Array[Vector2i]) -> void:
	refresh_vessel_buttons()


func _on_vessel_grid_item_removed(_item_data: ItemData) -> void:
	refresh_vessel_buttons()


func _render_profile() -> void:
	var profile := GameFlow.get_player_profile()
	if profile == null:
		info_label.text = "未选择角色"
		return
	var max_health := int(floorf(profile.max_health))
	info_label.text = "\n".join(PackedStringArray([
		"[font_size=%d]%s[/font_size]" % [PROFILE_TITLE_FONT_SIZE, profile.display_name],
		"",
		"[font_size=%d]生命值：%d / %d[/font_size]" % [
			TooltipWindow.BODY_FONT_SIZE, max_health, max_health,
		],
		"[color=#%s]%s[/color]" % [GameTheme.PANEL_SEPARATOR.to_html(false), TooltipText.SEPARATOR],
	]))


func _on_active_character_changed(_character: CharacterDefinition) -> void:
	_render_profile()

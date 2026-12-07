class_name BattleSfxPool
extends RefCounted

const AUDIO_DIRS: Array[String] = [
	"res://windows/Battle/assets/audio/%s.wav",
	"res://assets/audio/%s.wav",
]
const DEFAULT_PRELOAD_SOUNDS: Array[String] = [
	"sword",
	"slam",
	"zap",
	"hit",
	"clash",
	"kill",
	"loot",
	"horn",
	"ui_click",
	"grass_rustle",
	"slime_hop",
	"step_soft",
]

const VOLUME_SCALE: float = 0.5

var muted: bool = false
var _owner: Node
var _streams: Dictionary = {}
var _missing_streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []


func init(owner: Node, sound_names: Array[String] = [], pool_size: int = 10) -> void:
	_owner = owner
	var preload_list := sound_names if not sound_names.is_empty() else DEFAULT_PRELOAD_SOUNDS
	for nm in preload_list:
		_resolve_stream(nm)
	for _i in range(pool_size):
		var ap := AudioStreamPlayer.new()
		owner.add_child(ap)
		_players.append(ap)
	_warmup_preloaded_streams()


func set_muted(v: bool) -> void:
	muted = v
	if muted:
		for ap in _players:
			if is_instance_valid(ap):
				ap.stop()


func toggle_mute() -> void:
	set_muted(not muted)
	if not muted:
		play("ui_click", 0.65)


func play(nm: String, vol: float = 0.6, pitch_mult: float = 1.0) -> void:
	if muted or nm.is_empty():
		return
	var stream := _resolve_stream(nm)
	if stream == null:
		return
	var ap: AudioStreamPlayer = null
	for p in _players:
		if is_instance_valid(p) and not p.playing:
			ap = p
			break
	if ap == null:
		if _owner == null or not is_instance_valid(_owner):
			return
		ap = AudioStreamPlayer.new()
		_owner.add_child(ap)
		_players.append(ap)
	ap.stream = stream
	ap.volume_db = linear_to_db(clampf(vol * VOLUME_SCALE, 0.005, 1.0))
	ap.pitch_scale = clampf(randf_range(0.92, 1.08) * pitch_mult, 0.35, 2.2)
	ap.play()


func _warmup_preloaded_streams() -> void:
	if _players.is_empty() or not is_instance_valid(_players[0]):
		return
	var ap := _players[0]
	ap.volume_db = -80.0
	for s in _streams.values():
		var stream := s as AudioStream
		if stream == null:
			continue
		ap.stream = stream
		ap.play()
		ap.stop()
	ap.stream = null
	ap.volume_db = 0.0


func _resolve_stream(nm: String) -> AudioStream:
	if _streams.has(nm):
		return _streams[nm] as AudioStream
	if _missing_streams.has(nm):
		return null
	for tmpl in AUDIO_DIRS:
		var path := tmpl % nm
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream != null:
				_streams[nm] = stream
				return stream
	_missing_streams[nm] = true
	push_warning("BattleSfxPool：未找到音效资源 %s.wav" % nm)
	return null

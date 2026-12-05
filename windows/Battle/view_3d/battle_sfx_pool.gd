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
]

var muted: bool = false
var _streams: Dictionary = {}
var _missing_streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_idx: int = 0
var _last_play_ms: Dictionary = {}


func init(owner: Node, sound_names: Array[String] = [], pool_size: int = 10) -> void:
	var preload_list := sound_names if not sound_names.is_empty() else DEFAULT_PRELOAD_SOUNDS
	for nm in preload_list:
		_resolve_stream(nm)
	for _i in range(pool_size):
		var ap := AudioStreamPlayer.new()
		owner.add_child(ap)
		_players.append(ap)
	_warmup_audio_device()


func set_muted(v: bool) -> void:
	muted = v
	if muted:
		for ap in _players:
			ap.stop()


func toggle_mute() -> void:
	set_muted(not muted)
	if not muted:
		play("ui_click", 0.65)


func play(nm: String, vol: float = 0.6) -> void:
	if muted or nm.is_empty() or _players.is_empty():
		return
	var stream := _resolve_stream(nm)
	if stream == null:
		return
	var now := Time.get_ticks_msec()
	var prev: int = int(_last_play_ms.get(nm, -1000))
	if now - prev < 65 and nm != "ui_click":
		return
	_last_play_ms[nm] = now
	var ap := _players[_next_idx % _players.size()]
	_next_idx += 1
	if ap.playing:
		ap.stop()
	ap.stream = stream
	ap.volume_db = linear_to_db(clampf(vol, 0.01, 1.0))
	ap.pitch_scale = randf_range(0.92, 1.08)
	ap.play()


func _warmup_audio_device() -> void:
	if _players.is_empty():
		return
	var silent := AudioStreamWAV.new()
	silent.format = AudioStreamWAV.FORMAT_16_BITS
	silent.mix_rate = 22050
	silent.stereo = false
	var buf := PackedByteArray()
	buf.resize(4410)
	silent.data = buf
	var ap := _players[0]
	ap.stream = silent
	ap.volume_db = -80.0
	ap.play()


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

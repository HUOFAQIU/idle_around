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

const VOLUME_SCALE: float = 0.5
const KEEPALIVE_MIX_RATE: int = 22050
const KEEPALIVE_SAMPLES: int = 22050
const KEEPALIVE_FREQ_HZ: float = 18.0
const KEEPALIVE_AMPLITUDE: float = 104.0

var muted: bool = false
var _owner: Node
var _streams: Dictionary = {}
var _missing_streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _keepalive_player: AudioStreamPlayer
var _keepalive_active: bool = true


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
	_setup_keepalive(owner)


func set_keepalive_active(active: bool) -> void:
	_keepalive_active = active
	_sync_keepalive()


func cleanup() -> void:
	_keepalive_active = false
	if _keepalive_player != null and is_instance_valid(_keepalive_player):
		_keepalive_player.stop()


func set_muted(v: bool) -> void:
	muted = v
	if muted:
		for ap in _players:
			if is_instance_valid(ap):
				ap.stop()
	_sync_keepalive()


func toggle_mute() -> void:
	set_muted(not muted)
	if not muted:
		play("ui_click", 0.65)


func play(nm: String, vol: float = 0.6) -> void:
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
	ap.pitch_scale = randf_range(0.92, 1.08)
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


func _setup_keepalive(owner: Node) -> void:
	if owner == null or not is_instance_valid(owner):
		return
	_keepalive_player = AudioStreamPlayer.new()
	owner.add_child(_keepalive_player)
	var keepalive_stream := AudioStreamWAV.new()
	keepalive_stream.format = AudioStreamWAV.FORMAT_16_BITS
	keepalive_stream.mix_rate = KEEPALIVE_MIX_RATE
	keepalive_stream.stereo = false
	keepalive_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	keepalive_stream.loop_begin = 0
	keepalive_stream.loop_end = KEEPALIVE_SAMPLES
	var buf := PackedByteArray()
	buf.resize(KEEPALIVE_SAMPLES * 2)
	# why: 18Hz 极低频 -50dB 整周期正弦波人耳不可闻且循环无跳变，可稳定击穿 HDMI/声卡静音休眠门限
	for i in range(KEEPALIVE_SAMPLES):
		var phase: float = TAU * KEEPALIVE_FREQ_HZ * float(i) / float(KEEPALIVE_SAMPLES)
		var sample: int = int(roundf(sin(phase) * KEEPALIVE_AMPLITUDE))
		buf.encode_s16(i * 2, sample)
	keepalive_stream.data = buf
	_keepalive_player.stream = keepalive_stream
	_keepalive_player.volume_db = 0.0
	_sync_keepalive()


func _sync_keepalive() -> void:
	if _keepalive_player == null or not is_instance_valid(_keepalive_player):
		return
	var should_play := _keepalive_active and not muted
	if should_play and not _keepalive_player.playing:
		_keepalive_player.play()
	elif not should_play and _keepalive_player.playing:
		_keepalive_player.stop()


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

extends Node
## Small pooled sound player for the vertical slice.
##
## Holds the original prototype WAVs, plays one-shots on the SFX bus, and owns
## the single player-car engine loop. Gameplay code calls this autoload by sound
## name; it never creates AudioStreamPlayers itself.

const VOICE_COUNT := 8

const SOUND_PATHS := {
	"footstep_1": preload("res://assets/audio/footstep_1.wav"),
	"footstep_2": preload("res://assets/audio/footstep_2.wav"),
	"footstep_3": preload("res://assets/audio/footstep_3.wav"),
	"ui_click": preload("res://assets/audio/ui_click.wav"),
	"ui_confirm": preload("res://assets/audio/ui_confirm.wav"),
	"cash": preload("res://assets/audio/cash.wav"),
	"door": preload("res://assets/audio/door.wav"),
	"error": preload("res://assets/audio/error.wav"),
	"impact": preload("res://assets/audio/impact.wav"),
	"melee_swing": preload("res://assets/audio/melee_swing.wav"),
	"melee_hit": preload("res://assets/audio/melee_hit.wav"),
	"melee_block": preload("res://assets/audio/melee_block.wav"),
	"melee_grab": preload("res://assets/audio/melee_grab.wav"),
	"pistol_shot": preload("res://assets/audio/pistol_shot.wav"),
	"pistol_reload": preload("res://assets/audio/pistol_reload.wav"),
	"pistol_empty": preload("res://assets/audio/pistol_empty.wav"),
	"engine": preload("res://assets/audio/engine_loop.wav"),
}

var _sounds: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _engine: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sounds = SOUND_PATHS.duplicate()
	_build_voices()
	_build_engine()


func _build_voices() -> void:
	for index in VOICE_COUNT:
		var player := AudioStreamPlayer.new()
		player.name = "Voice%d" % index
		player.bus = "SFX"
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_voices.append(player)


func _build_engine() -> void:
	var stream := (SOUND_PATHS["engine"] as AudioStreamWAV).duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	# Generated mono 16-bit WAV: two bytes per sample frame.
	stream.loop_end = stream.data.size() / 2
	_engine = AudioStreamPlayer.new()
	_engine.name = "Engine"
	_engine.bus = "SFX"
	_engine.stream = stream
	_engine.volume_db = -80.0
	_engine.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_engine)


func play(sound_name: String, volume_db := 0.0, pitch := 1.0) -> bool:
	if not _sounds.has(sound_name):
		push_warning("[Sfx] Unknown sound '%s'" % sound_name)
		return false
	if _voices.is_empty():
		return false
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stop()
	voice.stream = _sounds[sound_name]
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	voice.play()
	return true


func has_sound(sound_name: String) -> bool:
	return _sounds.has(sound_name)


func is_sound_audible(sound_name: String) -> bool:
	var stream := _sounds.get(sound_name) as AudioStreamWAV
	if stream == null or stream.data.is_empty():
		return false
	for offset in range(0, stream.data.size() - 1, 2):
		if absi(stream.data.decode_s16(offset)) > 1000:
			return true
	return false


func sound_names() -> Array:
	return _sounds.keys()


func active_voice_count() -> int:
	var count := 0
	for voice in _voices:
		if voice.playing:
			count += 1
	return count


func start_engine() -> void:
	if _engine == null or _engine.playing:
		return
	_engine.pitch_scale = 0.78
	_engine.volume_db = -16.0
	_engine.stream_paused = false
	_engine.play()


func stop_engine() -> void:
	if _engine != null:
		_engine.stop()


func set_engine_paused(paused: bool) -> void:
	if _engine != null and _engine.playing:
		_engine.stream_paused = paused


func update_engine(speed_ratio: float) -> void:
	if _engine == null or not _engine.playing:
		return
	var ratio := clampf(speed_ratio, 0.0, 1.0)
	_engine.pitch_scale = lerpf(0.78, 1.7, ratio)
	_engine.volume_db = lerpf(-16.0, -6.0, ratio)


func engine_playing() -> bool:
	return _engine != null and _engine.playing


func stop_all() -> void:
	for voice in _voices:
		voice.stop()
		voice.stream = null
	stop_engine()

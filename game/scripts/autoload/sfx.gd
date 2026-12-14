extends Node
## Small pooled sound player for the vertical slice.
##
## Holds the original prototype WAVs, plays one-shots on the SFX bus, and owns
## the single player-car engine loop. Gameplay code calls this autoload by sound
## name; it never creates AudioStreamPlayers itself.

const VOICE_COUNT := 8
const POSITIONAL_VOICES := 10
const MAX_SIRENS := 4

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
	"engine_stall": preload("res://assets/audio/engine_stall.wav"),
	"engine_restart": preload("res://assets/audio/engine_restart.wav"),
	"siren_loop": preload("res://assets/audio/siren_loop.wav"),
	"bullet_impact": preload("res://assets/audio/bullet_impact.wav"),
	"flesh_hit": preload("res://assets/audio/flesh_hit.wav"),
	"hitmarker": preload("res://assets/audio/hitmarker.wav"),
	"tyre_screech": preload("res://assets/audio/tyre_screech.wav"),
	"skid_loop": preload("res://assets/audio/skid_loop.wav"),
	"tyre_roll_loop": preload("res://assets/audio/tyre_roll_loop.wav"),
	"car_crash": preload("res://assets/audio/car_crash.wav"),
	"explosion": preload("res://assets/audio/explosion.wav"),
	"rain_loop": preload("res://assets/audio/rain_loop.wav"),
	"thunder": preload("res://assets/audio/thunder.wav"),
	"city_day_loop": preload("res://assets/audio/city_day_loop.wav"),
	"city_night_loop": preload("res://assets/audio/city_night_loop.wav"),
	"construction_loop": preload("res://assets/audio/construction_loop.wav"),
	"distant_siren": preload("res://assets/audio/distant_siren.wav"),
	"car_horn": preload("res://assets/audio/car_horn.wav"),
	"construction_clank": preload("res://assets/audio/construction_clank.wav"),
	"dog_bark": preload("res://assets/audio/dog_bark.wav"),
}

var _sounds: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _positional: Array[AudioStreamPlayer3D] = []
var _next_positional := 0
var _siren_players: Dictionary = {}
var _siren_stream: AudioStreamWAV
var _engine: AudioStreamPlayer
var _tyre_roll: AudioStreamPlayer
var _skid: AudioStreamPlayer
var _tyre_roll_level := 0.0
var _skid_level := 0.0
## E4-8 stall state. The engine loop is paused for a stall, while tyre beds keep
## rolling; a separate game-pause flag means closing a menu cannot restart a
## stalled engine.
var _engine_silenced := false
var _engine_game_paused := false
var _ambient_loops: Array[Node] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sounds = SOUND_PATHS.duplicate()
	_build_voices()
	_build_positional()
	_build_siren_stream()
	_build_engine()


func _build_voices() -> void:
	for index in VOICE_COUNT:
		var player := AudioStreamPlayer.new()
		player.name = "Voice%d" % index
		player.bus = "SFX"
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_voices.append(player)


func _build_positional() -> void:
	for index in POSITIONAL_VOICES:
		var player := AudioStreamPlayer3D.new()
		player.name = "WorldVoice%d" % index
		player.bus = "SFX"
		player.unit_size = 9.0
		player.max_distance = 70.0
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		player.panning_strength = 0.8
		add_child(player)
		_positional.append(player)


func _build_siren_stream() -> void:
	_siren_stream = (SOUND_PATHS["siren_loop"] as AudioStreamWAV).duplicate() as AudioStreamWAV
	_siren_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_siren_stream.loop_begin = 0
	# Generated mono 16-bit WAV: two bytes per sample frame.
	_siren_stream.loop_end = _siren_stream.data.size() / 2


func _build_engine() -> void:
	_engine = _build_loop_player("Engine", "engine")
	_tyre_roll = _build_loop_player("TyreRoll", "tyre_roll_loop")
	_skid = _build_loop_player("Skid", "skid_loop")


## Builds one of the three always-on car loops. The WAV is duplicated so the
## shared library copy keeps its own loop metadata untouched.
func _build_loop_player(node_name: String, sound_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.bus = "SFX"
	player.stream = _looped_stream(sound_name)
	player.volume_db = -80.0
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	return player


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


## Plays a one-shot at a world position on the shared 3D voice pool. Used for
## impacts and tyre cues that should pan and fall off with distance.
func play_at(
	sound_name: String,
	position: Vector3,
	volume_db := 0.0,
	pitch := 1.0,
	max_distance := 70.0,
	unit_size := 9.0,
	bus := "SFX"
) -> bool:
	if not _sounds.has(sound_name):
		push_warning("[Sfx] Unknown sound '%s'" % sound_name)
		return false
	if _positional.is_empty():
		return false
	var voice := _positional[_next_positional]
	_next_positional = (_next_positional + 1) % _positional.size()
	voice.stop()
	voice.stream = _sounds[sound_name]
	voice.global_position = position
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	voice.max_distance = max_distance
	voice.unit_size = unit_size
	voice.bus = bus
	voice.play()
	return true


## Starts a looping siren attached to a cruiser. The player is parented to the
## source, so the loop follows the car and uses 3D attenuation automatically.
func start_siren(source: Node3D) -> bool:
	if source == null or not is_instance_valid(source) or not source.is_inside_tree():
		return false
	var id := source.get_instance_id()
	var existing := _siren_players.get(id) as AudioStreamPlayer3D
	if is_instance_valid(existing):
		if not existing.playing:
			existing.play()
		return true
	_siren_players.erase(id)
	_prune_sirens()
	if _siren_players.size() >= MAX_SIRENS or _siren_stream == null:
		return false
	var player := AudioStreamPlayer3D.new()
	player.name = "Siren"
	player.bus = "SFX"
	player.stream = _siren_stream
	player.volume_db = -10.0
	player.unit_size = 12.0
	player.max_distance = 90.0
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.panning_strength = 0.9
	source.add_child(player)
	player.play()
	_siren_players[id] = player
	return true


func stop_siren(source: Node3D) -> void:
	if source == null:
		return
	var id := source.get_instance_id()
	var player := _siren_players.get(id) as AudioStreamPlayer3D
	_siren_players.erase(id)
	if is_instance_valid(player):
		player.stop()
		player.queue_free()


func siren_active(source: Node3D) -> bool:
	if source == null:
		return false
	var player := _siren_players.get(source.get_instance_id()) as AudioStreamPlayer3D
	return is_instance_valid(player) and player.playing


func active_siren_count() -> int:
	_prune_sirens()
	return _siren_players.size()


func _prune_sirens() -> void:
	for id in _siren_players.keys():
		var player := _siren_players[id] as AudioStreamPlayer3D
		if not is_instance_valid(player):
			_siren_players.erase(id)




## Duplicates a WAV and sets an exact forward loop. Shared by the siren, the
## engine, and the ambient beds so loop-point handling stays in one place.
func _looped_stream(sound_name: String) -> AudioStreamWAV:
	var source := _sounds.get(sound_name) as AudioStreamWAV
	if source == null or source.data.is_empty():
		return null
	var stream := source.duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = stream.data.size() / 2
	return stream


## Starts a non-positional looping bed on the Ambience bus. The caller owns the
## returned player and can fade or pause it through the helpers below.
func start_ambient_loop(sound_name: String, volume_db := -80.0) -> AudioStreamPlayer:
	var stream := _looped_stream(sound_name)
	if stream == null:
		push_warning("[Sfx] Unknown ambient sound '%s'" % sound_name)
		return null
	var player := AudioStreamPlayer.new()
	player.name = "Ambience_" + sound_name
	player.bus = "Ambience"
	player.stream = stream
	player.volume_db = volume_db
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	player.play()
	_ambient_loops.append(player)
	return player


## Starts a looping bed anchored in the world. Distant construction and other
## site beds use a wide unit size so they stay quiet but audible from a block
## away instead of sounding like a point source at the player's ear.
func start_ambient_loop_at(
	sound_name: String,
	position: Vector3,
	volume_db := -80.0,
	max_distance := 160.0,
	unit_size := 30.0
) -> AudioStreamPlayer3D:
	var stream := _looped_stream(sound_name)
	if stream == null:
		push_warning("[Sfx] Unknown ambient sound '%s'" % sound_name)
		return null
	var player := AudioStreamPlayer3D.new()
	player.name = "Ambience_" + sound_name
	player.bus = "Ambience"
	player.stream = stream
	player.volume_db = volume_db
	player.unit_size = unit_size
	player.max_distance = max_distance
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.panning_strength = 0.85
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	player.global_position = position
	player.play()
	_ambient_loops.append(player)
	return player


func set_ambient_volume(player, volume_db: float) -> void:
	if player is AudioStreamPlayer:
		(player as AudioStreamPlayer).volume_db = volume_db
	elif player is AudioStreamPlayer3D:
		(player as AudioStreamPlayer3D).volume_db = volume_db


func set_ambient_paused(player, paused: bool) -> void:
	if player is AudioStreamPlayer:
		(player as AudioStreamPlayer).stream_paused = paused
	elif player is AudioStreamPlayer3D:
		(player as AudioStreamPlayer3D).stream_paused = paused


func stop_ambient_loop(player) -> void:
	if player == null:
		return
	_ambient_loops.erase(player)
	if is_instance_valid(player):
		if player is AudioStreamPlayer:
			(player as AudioStreamPlayer).stop()
		elif player is AudioStreamPlayer3D:
			(player as AudioStreamPlayer3D).stop()
		player.queue_free()


func ambient_loop_count() -> int:
	var live: Array[Node] = []
	for player in _ambient_loops:
		if is_instance_valid(player):
			live.append(player)
	_ambient_loops = live
	return _ambient_loops.size()


func ambient_loop_playing(player) -> bool:
	if player is AudioStreamPlayer:
		return (player as AudioStreamPlayer).playing
	if player is AudioStreamPlayer3D:
		return (player as AudioStreamPlayer3D).playing
	return false


func active_positional_count() -> int:
	var count := 0
	for voice in _positional:
		if voice.playing:
			count += 1
	return count


func has_sound(sound_name: String) -> bool:
	return _sounds.has(sound_name)


func is_sound_audible(sound_name: String) -> bool:
	return is_stream_audible(_sounds.get(sound_name) as AudioStreamWAV)


## Decodes a generated WAV and reports whether it carries a sample above the
## quiet floor. Radio music uses this to verify station assets without adding
## every track to the one-shot library.
func is_stream_audible(stream: AudioStreamWAV) -> bool:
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


## Starts the engine, tyre-roll, and skid loops together. They share the
## player-car lifecycle so entering and exiting never leaves a stray bed on.
func start_engine() -> void:
	_engine_silenced = false
	_engine_game_paused = false
	if _engine != null and not _engine.playing:
		_engine.pitch_scale = 0.78
		_engine.volume_db = -16.0
		_engine.stream_paused = false
		_engine.play()
	if _tyre_roll != null and not _tyre_roll.playing:
		_tyre_roll.pitch_scale = 0.85
		_tyre_roll.volume_db = -80.0
		_tyre_roll.stream_paused = false
		_tyre_roll.play()
	if _skid != null and not _skid.playing:
		_skid.volume_db = -80.0
		_skid.stream_paused = false
		_skid.play()
	_tyre_roll_level = 0.0
	_skid_level = 0.0


func stop_engine() -> void:
	for player in [_engine, _tyre_roll, _skid]:
		if player != null:
			player.stop()
	_engine_silenced = false
	_engine_game_paused = false
	_tyre_roll_level = 0.0
	_skid_level = 0.0


## Sets whether the engine loop itself should be heard. Tyre and skid beds keep
## running so a coasting stalled car still sounds like it is moving.
func set_engine_running(running: bool) -> void:
	_engine_silenced = not running
	_apply_engine_pause()


func engine_running() -> bool:
	return not _engine_silenced


func set_engine_paused(paused: bool) -> void:
	_engine_game_paused = paused
	_apply_engine_pause()
	for player in [_tyre_roll, _skid]:
		if player != null and player.playing:
			player.stream_paused = paused


func _apply_engine_pause() -> void:
	if _engine == null:
		return
	_engine.stream_paused = _engine_game_paused or _engine_silenced


## Engine pitch follows rpm; throttle load adds a little volume so a full
## throttle pull reads as work even before the tachometer climbs. `damage` is
## 0–1 body wear: a rough engine loses a little pitch and gains a little volume,
## so a limping car is audible before the smoke is visible.
func update_engine(speed_ratio: float, load := 0.0, damage := 0.0) -> void:
	if _engine == null or not _engine.playing:
		return
	var ratio := clampf(speed_ratio, 0.0, 1.0)
	var load_ratio := clampf(load, 0.0, 1.0)
	var damage_ratio := clampf(damage, 0.0, 1.0)
	_engine.pitch_scale = lerpf(0.78, 1.7, ratio) * lerpf(1.0, 0.90, damage_ratio)
	_engine.volume_db = (
		lerpf(-16.0, -6.0, ratio)
		+ load_ratio * 1.4
		+ damage_ratio * 2.0
	)


## Tyre bed level. Roll noise follows road speed and rises in rain; the skid
## loop follows lateral slip and the handbrake. Both are non-positional because
## the listener rides inside this car.
func update_tyres(speed_ratio: float, skid_intensity: float, wetness := 0.0) -> void:
	var speed := clampf(speed_ratio, 0.0, 1.0)
	var skid := clampf(skid_intensity, 0.0, 1.0)
	var wet := clampf(wetness, 0.0, 1.0)
	_tyre_roll_level = speed
	_skid_level = skid
	if _tyre_roll != null and _tyre_roll.playing:
		_tyre_roll.volume_db = lerpf(-40.0, -19.0, speed) + wet * 2.4
		_tyre_roll.pitch_scale = lerpf(0.85, 1.18, speed) + wet * 0.04
	if _skid != null and _skid.playing:
		_skid.volume_db = -60.0 if skid < 0.02 else lerpf(-34.0, -7.0, skid)
		_skid.pitch_scale = lerpf(0.90, 1.24, skid)


func engine_playing() -> bool:
	return _engine != null and _engine.playing


func tyre_roll_playing() -> bool:
	return _tyre_roll != null and _tyre_roll.playing


func skid_playing() -> bool:
	return _skid != null and _skid.playing


func tyre_roll_level() -> float:
	return _tyre_roll_level


func skid_level() -> float:
	return _skid_level


## One-shot crash layer. Speed drives volume and pitch; wet metal is duller and
## gets a short tyre screech under the impact.
func play_crash(strength: float, wetness := 0.0) -> void:
	var crash := clampf(strength / 25.0, 0.0, 1.0)
	var wet := clampf(wetness, 0.0, 1.0)
	play("car_crash", lerpf(-14.0, -2.0, crash), lerpf(1.12, 0.86, crash) - wet * 0.04)
	play("impact", lerpf(-18.0, -6.0, crash), lerpf(0.98, 0.78, crash))
	if crash > 0.28:
		play("tyre_screech", lerpf(-18.0, -8.0, crash), 0.92)


## Positional version for an ambient shunt the player may not be part of. The
## three layers share the impact point and fade with distance.
func play_crash_at(strength: float, wetness: float, position: Vector3) -> void:
	var crash := clampf(strength / 25.0, 0.0, 1.0)
	var wet := clampf(wetness, 0.0, 1.0)
	var pitch := lerpf(1.12, 0.86, crash) - wet * 0.04
	play_at("car_crash", position, lerpf(-14.0, -2.0, crash), pitch, 80.0, 10.0)
	play_at("impact", position, lerpf(-18.0, -6.0, crash), lerpf(0.98, 0.78, crash), 60.0, 8.0)
	if crash > 0.28:
		play_at("tyre_screech", position, lerpf(-18.0, -8.0, crash), 0.92, 70.0, 9.0)


func stop_all() -> void:
	for player in _ambient_loops:
		if is_instance_valid(player):
			if player is AudioStreamPlayer:
				(player as AudioStreamPlayer).stop()
			elif player is AudioStreamPlayer3D:
				(player as AudioStreamPlayer3D).stop()
			player.queue_free()
	_ambient_loops.clear()
	for voice in _voices:
		voice.stop()
		voice.stream = null
	for voice in _positional:
		voice.stop()
		voice.stream = null
	for id in _siren_players.keys():
		var player := _siren_players[id] as AudioStreamPlayer3D
		if is_instance_valid(player):
			player.stop()
			player.queue_free()
	_siren_players.clear()
	stop_engine()

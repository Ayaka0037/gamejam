class_name AudioClock
extends Node

signal track_finished

const _ASSET_PROVIDER = preload("res://scripts/core/asset_provider.gd")

const SAMPLE_RATE: int = 22050
const BEAT_SAMPLES: int = 11025

var _bgm_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer
var _metronome_player: AudioStreamPlayer
var _sfx_cache: Dictionary[String, AudioStream] = {}
var _sfx_pending: bool = false
var _metronome_pending: bool = false
var _duration_sec: float = 20.0
var _audio_offset_sec: float = 0.0
var _song_time_sec: float = 0.0
var _is_playing: bool = false
var _is_paused: bool = false
var _finished_emitted: bool = false


func _ready() -> void:
	_ensure_players()
	if _is_playing and _bgm_player.stream != null:
		_bgm_player.play(clampf(_song_time_sec + _audio_offset_sec, 0.0, _duration_sec))
		_bgm_player.stream_paused = _is_paused
	if _sfx_pending:
		_sfx_pending = false
		_sfx_player.play()
	if _metronome_pending:
		_metronome_pending = false
		_metronome_player.play()


func setup(bgm_path: String, fallback_duration_sec: float, audio_offset_sec: float = 0.0) -> void:
	stop_and_reset()
	_audio_offset_sec = audio_offset_sec if is_finite(audio_offset_sec) else 0.0
	_duration_sec = maxf(fallback_duration_sec, 20.0)
	var stream: AudioStream = _ASSET_PROVIDER.load_audio(bgm_path)
	if stream != null:
		var stream_length := stream.get_length()
		if stream_length > 0.0:
			_duration_sec = stream_length
	else:
		stream = _make_fallback_bgm(_duration_sec)
	_bgm_player.stream = stream


func start() -> void:
	_ensure_players()
	_song_time_sec = 0.0
	_is_playing = true
	_is_paused = false
	_finished_emitted = false
	_bgm_player.stream_paused = false
	if _bgm_player.stream != null and _bgm_player.is_inside_tree():
		_bgm_player.play(clampf(_audio_offset_sec, 0.0, _duration_sec))


func set_paused(paused: bool) -> void:
	_ensure_players()
	if paused:
		_song_time_sec = get_song_time_sec()
	_is_paused = paused
	_bgm_player.stream_paused = paused


func stop_and_reset() -> void:
	_ensure_players()
	_is_playing = false
	_is_paused = false
	_song_time_sec = 0.0
	_finished_emitted = false
	_bgm_player.stream_paused = false
	_bgm_player.stop()


func seek_to(time_sec: float, resume_playing: bool = false) -> void:
	_ensure_players()
	var target: float = clampf(time_sec if is_finite(time_sec) else 0.0, 0.0, _duration_sec)
	_song_time_sec = target
	if target < _duration_sec:
		_finished_emitted = false
	if resume_playing:
		if target >= _duration_sec:
			_finish_track()
			return
		_is_playing = true
		_is_paused = false
		_bgm_player.stream_paused = false
		if _bgm_player.stream != null and _bgm_player.is_inside_tree():
			_bgm_player.play(clampf(target + _audio_offset_sec, 0.0, _duration_sec))
	else:
		_is_playing = false
		_is_paused = true
		_bgm_player.stream_paused = false
		_bgm_player.stop()


func set_scrub_time(time_sec: float) -> void:
	seek_to(time_sec, false)


func set_audio_offset(offset_sec: float) -> void:
	if is_finite(offset_sec):
		_audio_offset_sec = offset_sec


func get_audio_offset() -> float:
	return _audio_offset_sec


func _process(delta: float) -> void:
	if not _is_playing or _is_paused:
		return

	var logical_next := _song_time_sec + maxf(delta, 0.0)
	var raw_pos := _get_audio_time()
	if raw_pos > maxf(0.001, _song_time_sec) and absf(raw_pos - logical_next) < 0.35:
		_song_time_sec = maxf(_song_time_sec, raw_pos)
	else:
		_song_time_sec = logical_next
	if _song_time_sec >= _duration_sec:
		_finish_track()


func get_song_time_sec() -> float:
	if _is_playing and not _is_paused:
		var raw_pos := _get_audio_time()
		if raw_pos > _song_time_sec and raw_pos - _song_time_sec < 0.25:
			return minf(raw_pos, _duration_sec)
	return _song_time_sec


func get_duration_sec() -> float:
	return _duration_sec


func is_playing() -> bool:
	return _is_playing


func is_paused() -> bool:
	return _is_paused


func play_sfx(sfx_id: String) -> void:
	_ensure_players()
	var stream: AudioStream = _get_or_create_sfx(sfx_id)
	if stream == null:
		return
	_sfx_player.stream = stream
	if _sfx_player.is_inside_tree():
		_sfx_player.play()
	else:
		_sfx_pending = true


func play_metronome_tick(is_accent: bool, volume_db: float = -4.0) -> void:
	_ensure_players()
	var sfx_id: String = "metronome_accent" if is_accent else "metronome_tick"
	var stream: AudioStream = _get_or_create_sfx(sfx_id)
	if stream == null:
		return
	_metronome_player.stream = stream
	_metronome_player.volume_db = volume_db if is_finite(volume_db) else -4.0
	if _metronome_player.is_inside_tree():
		_metronome_player.play()
	else:
		_metronome_pending = true


func _get_or_create_sfx(sfx_id: String) -> AudioStream:
	if _sfx_cache.has(sfx_id):
		return _sfx_cache[sfx_id]
	var frequency: float = 0.0
	var duration: float = 0.0
	var sweep: float = 0.0
	var is_metronome: bool = false
	var metronome_gain: float = 1.0
	match sfx_id:
		"start":
			frequency = 330.0
			duration = 0.22
			sweep = 210.0
		"lever":
			frequency = 185.0
			duration = 0.085
			sweep = -60.0
		"hit":
			frequency = 620.0
			duration = 0.15
			sweep = 180.0
		"miss":
			frequency = 210.0
			duration = 0.24
			sweep = -110.0
		"result":
			frequency = 440.0
			duration = 0.42
			sweep = 220.0
		"metronome_accent":
			frequency = 980.0
			duration = 0.055
			is_metronome = true
			metronome_gain = 1.0
		"metronome_tick":
			frequency = 680.0
			duration = 0.045
			is_metronome = true
			metronome_gain = 0.78
		_:
			return null
	var base_path := "res://assets/audio/sfx/%s" % sfx_id
	var stream: AudioStream = _ASSET_PROVIDER.load_audio(base_path + ".wav")
	if stream == null:
		stream = _ASSET_PROVIDER.load_audio(base_path + ".ogg")
	if stream == null:
		if is_metronome:
			stream = _make_metronome_sfx(frequency, duration, metronome_gain)
		else:
			stream = _make_sfx(frequency, duration, sweep)
	_sfx_cache[sfx_id] = stream
	return stream


func advance_for_test(delta_sec: float) -> void:
	if not _is_playing or _is_paused or not is_finite(delta_sec) or delta_sec <= 0.0:
		return
	_song_time_sec += delta_sec
	if _song_time_sec >= _duration_sec:
		_finish_track()


func _ensure_players() -> void:
	if _bgm_player != null:
		return
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BGM"
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "SFX"
	_metronome_player = AudioStreamPlayer.new()
	_metronome_player.name = "Metronome"
	add_child(_bgm_player)
	add_child(_sfx_player)
	add_child(_metronome_player)


func _get_audio_time() -> float:
	if _bgm_player == null or not _bgm_player.playing:
		return -1.0
	var playback_pos := _bgm_player.get_playback_position()
	if playback_pos <= 0.0:
		return -1.0
	return (
		playback_pos + AudioServer.get_time_since_last_mix()
		- AudioServer.get_output_latency() - _audio_offset_sec
	)


func _finish_track() -> void:
	_song_time_sec = _duration_sec
	_is_playing = false
	if _bgm_player != null:
		_bgm_player.stop()
	if not _finished_emitted:
		_finished_emitted = true
		track_finished.emit()


func _make_fallback_bgm(duration: float) -> AudioStreamWAV:
	var beat := PackedByteArray()
	beat.resize(BEAT_SAMPLES * 2)
	for i in range(BEAT_SAMPLES):
		var t := float(i) / SAMPLE_RATE
		var envelope := minf(t / 0.012, 1.0) * exp(-11.0 * t) * (1.0 - 2.0 * t)
		var wave := 0.8 * sin(TAU * 54.0 * t) + 0.2 * sin(TAU * 81.0 * t)
		beat.encode_s16(i * 2, roundi(wave * envelope * 5200.0))

	var sample_count := roundi(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in range(sample_count):
		var byte_offset := i * 2
		var beat_offset := (i % BEAT_SAMPLES) * 2
		data[byte_offset] = beat[beat_offset]
		data[byte_offset + 1] = beat[beat_offset + 1]
	return _make_wav(data)


func _make_sfx(frequency: float, duration: float, sweep: float) -> AudioStreamWAV:
	var sample_count := roundi(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in range(sample_count):
		var t := float(i) / SAMPLE_RATE
		var progress := t / duration
		var envelope := minf(t / 0.008, 1.0) * pow(1.0 - progress, 2.0)
		var phase := TAU * t * (frequency + 0.5 * sweep * progress)
		data.encode_s16(i * 2, roundi(sin(phase) * envelope * 7500.0))
	return _make_wav(data)


func _make_metronome_sfx(frequency: float, duration: float, gain: float) -> AudioStreamWAV:
	var sample_count := maxi(1, roundi(duration * SAMPLE_RATE))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in range(sample_count):
		var t := float(i) / SAMPLE_RATE
		var progress := t / duration
		# Crisp woodblock/tick impulse: ultra-fast attack + steep exponential decay + subtle overtone.
		var attack := minf(t / 0.0015, 1.0)
		var decay := exp(-62.0 * t) * (1.0 - progress)
		var body := 0.78 * sin(TAU * frequency * t) + 0.22 * sin(TAU * (frequency * 2.05) * t)
		var sample := clampi(roundi(body * attack * decay * gain * 11500.0), -32767, 32767)
		data.encode_s16(i * 2, sample)
	return _make_wav(data)


func _make_wav(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav

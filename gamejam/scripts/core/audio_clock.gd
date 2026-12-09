class_name AudioClock
extends Node

signal track_finished

const SAMPLE_RATE: int = 22050
const BEAT_SAMPLES: int = 11025

var _bgm_player: AudioStreamPlayer
var _metronome_player: AudioStreamPlayer
var _sfx_cache: Dictionary[String, AudioStream] = {}
var _metronome_pending: bool = false
var _using_fallback_bgm: bool = false
var _duration_sec: float = 20.0
var _audio_offset_sec: float = 0.0
var _song_time_sec: float = 0.0
var _is_playing: bool = false
var _is_paused: bool = false
var _finished_emitted: bool = false
var _clock_anchor_sec: float = 0.0
var _clock_anchor_usec: int = 0
var _bgm_started: bool = false
var _use_simulated_time: bool = false
var _use_frame_time: bool = false


func _ready() -> void:
	_ensure_players()
	_use_frame_time = AudioServer.get_driver_name() == "Dummy"
	if _is_playing and not _is_paused:
		_sync_playback(_song_time_sec)
	if _metronome_pending:
		_metronome_pending = false
		_metronome_player.play()


func setup(bgm_path: String, fallback_duration_sec: float, audio_offset_sec: float = 0.0, end_sec: float = 0.0) -> void:
	var stream: AudioStream = load_audio_from_any_path(bgm_path)
	if stream != null:
		setup_stream(stream, audio_offset_sec, end_sec)
		return
	var duration: float = fallback_duration_sec if is_finite(fallback_duration_sec) and fallback_duration_sec > 0.0 else 20.0
	setup_stream(_make_fallback_bgm(maxf(duration, 20.0)), audio_offset_sec)
	_using_fallback_bgm = true
	_duration_sec = duration


func setup_stream(stream: AudioStream, audio_offset_sec: float = 0.0, end_sec: float = 0.0) -> void:
	_using_fallback_bgm = false
	stop_metronome_tick()
	stop_and_reset()
	_audio_offset_sec = audio_offset_sec if is_finite(audio_offset_sec) else 0.0
	# Negative offsets insert silence before the stream, so its tail is later in chart time.
	_duration_sec = minf(end_sec, stream.get_length()) if end_sec > 0.0 else stream.get_length()
	if end_sec <= 0.0:
		_duration_sec += maxf(0.0, -_audio_offset_sec)
	_bgm_player.stream = stream


static func load_audio_from_any_path(path: String) -> AudioStream:
	if path.strip_edges().is_empty():
		return null
	var resolved: String = ProjectSettings.globalize_path(path)
	var stream: AudioStream = null
	# Read the current source when available, including files the editor has yet to import.
	if FileAccess.file_exists(resolved):
		stream = _load_external_audio(resolved)
	elif path.begins_with("res://") and ResourceLoader.exists(path, "AudioStream"):
		stream = ResourceLoader.load(path, "AudioStream", ResourceLoader.CACHE_MODE_IGNORE) as AudioStream
	if stream != null and is_finite(stream.get_length()) and stream.get_length() > 0.0:
		return stream
	return null


static func probe_audio_duration(path: String) -> float:
	var stream: AudioStream = load_audio_from_any_path(path)
	if stream == null:
		return -1.0
	var length_sec: float = stream.get_length()
	return length_sec if is_finite(length_sec) and length_sec > 0.0 else -1.0


static func _load_external_audio(abs_path: String) -> AudioStream:
	var ext: String = abs_path.get_extension().to_lower()
	match ext:
		"ogg":
			return AudioStreamOggVorbis.load_from_file(abs_path)
		"mp3":
			return AudioStreamMP3.load_from_file(abs_path)
		"wav":
			return AudioStreamWAV.load_from_file(abs_path)
	return null


func start(time_sec: float = 0.0) -> void:
	seek_to(time_sec, true)


func set_paused(paused: bool) -> void:
	_ensure_players()
	if _is_paused == paused:
		return
	_song_time_sec = get_song_time_sec()
	_is_paused = paused
	if paused:
		_bgm_player.stream_paused = true
		stop_metronome_tick()
	elif _is_playing:
		if _bgm_started:
			_anchor_clock(_song_time_sec, _audio_start_delay_sec() if _bgm_player.playing else 0.0)
			_bgm_player.stream_paused = false
		else:
			_sync_playback(_song_time_sec)


func stop_and_reset() -> void:
	_ensure_players()
	_is_playing = false
	_is_paused = false
	_song_time_sec = 0.0
	_finished_emitted = false
	_use_simulated_time = false
	_bgm_started = false
	_bgm_player.stream_paused = false
	_bgm_player.volume_db = 0.0
	_bgm_player.stop()
	stop_metronome_tick()


func seek_to(time_sec: float, resume_playing: bool = false) -> void:
	_ensure_players()
	var target: float = clampf(time_sec if is_finite(time_sec) else 0.0, 0.0, _duration_sec)
	_song_time_sec = target
	_use_simulated_time = false
	stop_metronome_tick()
	if target < _duration_sec:
		_finished_emitted = false
	if resume_playing:
		if target >= _duration_sec:
			_finish_track()
			return
		_is_playing = true
		_is_paused = false
		_sync_playback(target)
	else:
		_is_playing = false
		_is_paused = true
		_bgm_started = false
		_bgm_player.stop()


func set_scrub_time(time_sec: float) -> void:
	seek_to(time_sec, false)


func set_audio_offset(offset_sec: float) -> void:
	if not is_finite(offset_sec) or offset_sec == _audio_offset_sec:
		return
	var now: float = get_song_time_sec()
	_audio_offset_sec = offset_sec
	if _is_playing:
		if _is_paused:
			_bgm_started = false
		else:
			_sync_playback(now)


func set_bgm_gain(gain: float) -> void:
	_bgm_player.volume_db = linear_to_db(maxf(gain, 0.0001))


func get_audio_offset() -> float:
	return _audio_offset_sec


func _process(delta: float) -> void:
	if not _is_playing or _is_paused:
		return
	if _use_simulated_time:
		return
	_song_time_sec = _song_time_sec + maxf(delta, 0.0) if _use_frame_time else get_song_time_sec()
	_start_delayed_bgm()
	if _song_time_sec >= _duration_sec:
		_finish_track()


func get_song_time_sec() -> float:
	# Chart time is shared by rendering and judgment. _sync_playback positions
	# the audio stream at chart time + offset, so callers must use this time directly.
	if _is_playing and not _is_paused and not _use_frame_time and not _use_simulated_time:
		var elapsed_sec: float = float(Time.get_ticks_usec() - _clock_anchor_usec) / 1000000.0
		return minf(_duration_sec, maxf(_song_time_sec, _clock_anchor_sec + elapsed_sec))
	return _song_time_sec


func get_duration_sec() -> float:
	return _duration_sec


func is_playing() -> bool:
	return _is_playing


func is_paused() -> bool:
	return _is_paused


func play_metronome_tick(is_accent: bool, volume_db: float = -4.0, calibration := false) -> void:
	if not calibration:
		return
	_ensure_players()
	var sfx_id: String = "metronome_accent" if is_accent else "metronome_tick"
	var stream: AudioStream = _get_or_create_sfx(sfx_id)
	if stream == null:
		return
	if AudioServer.get_bus_index("SFX") >= 0: _metronome_player.bus = "SFX"
	_metronome_player.stream = stream
	_metronome_player.volume_db = volume_db if is_finite(volume_db) else -4.0
	if _metronome_player.is_inside_tree():
		_metronome_player.play()
	else:
		_metronome_pending = true


func stop_metronome_tick() -> void:
	_metronome_pending = false
	if _metronome_player != null:
		_metronome_player.stop()


func _get_or_create_sfx(sfx_id: String) -> AudioStream:
	if not _sfx_cache.has(sfx_id):
		var accented := sfx_id == "metronome_accent"
		_sfx_cache[sfx_id] = _make_metronome_sfx(
			980.0 if accented else 680.0, 0.055 if accented else 0.045, 1.0 if accented else 0.78
		)
	return _sfx_cache[sfx_id]


func advance_for_test(delta_sec: float) -> void:
	if not _is_playing or _is_paused or not is_finite(delta_sec) or delta_sec <= 0.0:
		return
	_song_time_sec = get_song_time_sec() + delta_sec
	_use_simulated_time = true
	_start_delayed_bgm()
	if _song_time_sec >= _duration_sec:
		_finish_track()


func _ensure_players() -> void:
	if _bgm_player != null:
		return
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BGM"
	_metronome_player = AudioStreamPlayer.new()
	_metronome_player.name = "Metronome"
	add_child(_bgm_player)
	add_child(_metronome_player)


func _sync_playback(chart_time_sec: float) -> void:
	_song_time_sec = chart_time_sec
	_bgm_player.stop()
	_bgm_player.stream_paused = false
	_bgm_started = false
	_anchor_clock(chart_time_sec)
	if _bgm_player.stream == null or not _bgm_player.is_inside_tree():
		return
	# 正偏移让音频领先谱面，负偏移在音频起点前保留静音。
	var stream_time: float = chart_time_sec + _audio_offset_sec
	if stream_time >= 0.0:
		_anchor_clock(chart_time_sec, _audio_start_delay_sec())
		_play_bgm(stream_time)
	else:
		_start_delayed_bgm()


func _anchor_clock(chart_time_sec: float, delay_sec: float = 0.0) -> void:
	_clock_anchor_sec = chart_time_sec
	_clock_anchor_usec = Time.get_ticks_usec() + roundi(delay_sec * 1000000.0)


func _audio_start_delay_sec() -> float:
	if _use_frame_time or _use_simulated_time:
		return 0.0
	# 混音等待和设备输出延迟仅计入起播锚点，输入和画面共用此时钟。
	return AudioServer.get_time_to_next_mix() + AudioServer.get_output_latency()


func _start_delayed_bgm() -> void:
	if _bgm_started or _bgm_player.stream == null or not _bgm_player.is_inside_tree():
		return
	var audible_chart_time: float = get_song_time_sec() + _audio_start_delay_sec()
	if audible_chart_time >= -_audio_offset_sec:
		_play_bgm(audible_chart_time + _audio_offset_sec)


func _play_bgm(stream_time_sec: float) -> void:
	_bgm_started = true
	if stream_time_sec < minf(_duration_sec, _bgm_player.stream.get_length()):
		_bgm_player.play(stream_time_sec)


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


func _make_metronome_sfx(frequency: float, duration: float, gain: float) -> AudioStreamWAV:
	var sample_count := maxi(1, roundi(duration * SAMPLE_RATE))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in range(sample_count):
		var t := float(i) / SAMPLE_RATE
		var progress := t / duration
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


func _exit_tree() -> void:
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stream_paused = false
			child.stop()
			child.stream = null
	_sfx_cache.clear()

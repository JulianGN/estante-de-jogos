class_name SoundSynth
extends RefCounted

const MIX_RATE: int = 22050


static func create_ui_click() -> AudioStreamWAV:
	return _synth_tone(0.045, 520.0, 320.0, 0.22, 22.0)


static func create_piece_move() -> AudioStreamWAV:
	return _synth_tone(0.07, 320.0, 175.0, 0.28, 18.0)


static func create_piece_hit() -> AudioStreamWAV:
	var count: int = int(0.11 * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	var resize_err: int = samples.resize(count)
	if resize_err != OK:
		return AudioStreamWAV.new()

	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(MIX_RATE)
		var freq: float = 420.0 - 210.0 * (t / 0.11)
		phase += TAU * freq / float(MIX_RATE)
		var env1: float = exp(-t * 28.0)
		var env2: float = exp(-maxf(0.0, t - 0.04) * 34.0) if t >= 0.04 else 0.0
		var wave: float = (sin(phase) + 0.35 * sin(phase * 2.1)) * (0.28 * env1 + 0.18 * env2)
		samples[i] = clampf(wave, -0.95, 0.95)
	return _build_wav(samples)


static func create_dice_roll() -> AudioStreamWAV:
	var count: int = int(0.24 * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	var resize_err: int = samples.resize(count)
	if resize_err != OK:
		return AudioStreamWAV.new()

	var tap_starts: Array[float] = [0.0, 0.065, 0.145]
	var tap_freqs: Array[float] = [380.0, 450.0, 340.0]
	for i in range(count):
		var t: float = float(i) / float(MIX_RATE)
		var val: float = 0.0
		for k in range(tap_starts.size()):
			var local_t: float = t - tap_starts[k]
			if local_t >= 0.0 and local_t < 0.055:
				var env: float = exp(-local_t * 55.0)
				val += sin(TAU * tap_freqs[k] * local_t) * env * 0.24
		samples[i] = clampf(val, -0.95, 0.95)
	return _build_wav(samples)


static func create_victory_fanfare() -> AudioStreamWAV:
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.5]
	return _synth_arpeggio(notes, 0.09, 0.24)


static func create_defeat_tone() -> AudioStreamWAV:
	var notes: Array[float] = [392.0, 311.13]
	return _synth_arpeggio(notes, 0.15, 0.22)


static func _synth_tone(
	duration: float,
	start_freq: float,
	end_freq: float,
	amplitude: float,
	decay: float,
) -> AudioStreamWAV:
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	var resize_err: int = samples.resize(count)
	if resize_err != OK:
		return AudioStreamWAV.new()

	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(MIX_RATE)
		var progress: float = clampf(t / maxf(0.001, duration), 0.0, 1.0)
		var freq: float = lerpf(start_freq, end_freq, progress)
		phase += TAU * freq / float(MIX_RATE)
		var env: float = exp(-t * decay) * (1.0 - progress * 0.15)
		samples[i] = clampf(sin(phase) * amplitude * env, -0.95, 0.95)
	return _build_wav(samples)


static func _synth_arpeggio(
	notes: Array[float],
	note_duration: float,
	amplitude: float,
) -> AudioStreamWAV:
	var total_dur: float = float(notes.size()) * note_duration + 0.08
	var count: int = int(total_dur * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	var resize_err: int = samples.resize(count)
	if resize_err != OK:
		return AudioStreamWAV.new()

	for i in range(count):
		var t: float = float(i) / float(MIX_RATE)
		var val: float = 0.0
		for idx in range(notes.size()):
			var local_t: float = t - float(idx) * note_duration
			if local_t >= 0.0:
				var env: float = exp(-local_t * 9.5) * minf(1.0, local_t * 140.0)
				val += sin(TAU * notes[idx] * local_t) * env * amplitude * 0.65
		samples[i] = clampf(val, -0.95, 0.95)
	return _build_wav(samples)


static func _build_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes: PackedByteArray = PackedByteArray()
	var resize_err: int = bytes.resize(samples.size() * 2)
	if resize_err == OK:
		for i in range(samples.size()):
			var pcm_val: int = clampi(int(round(samples[i] * 32767.0)), -32768, 32767)
			bytes.encode_s16(i * 2, pcm_val)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = bytes
	return wav

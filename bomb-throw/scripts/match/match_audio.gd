extends Node

const CUES: Dictionary[StringName, AudioStream] = {
	&"select_reverse_direction": preload("res://assets/audio/sfx/select_reverse_direction.wav"),
	&"select_water_bottle": preload("res://assets/audio/sfx/select_water_bottle.wav"),
	&"select_increase_steps": preload("res://assets/audio/sfx/select_increase_steps.wav"),
	&"select_hold_position": preload("res://assets/audio/sfx/select_hold_position.wav"),
	&"select_inspect_bomb": preload("res://assets/audio/sfx/select_inspect_bomb.wav"),
	&"select_double_damage": preload("res://assets/audio/sfx/select_double_damage.wav"),
	&"select_deflect_blast": preload("res://assets/audio/sfx/select_deflect_blast.wav"),
	&"select_sleeping_pill": preload("res://assets/audio/sfx/select_sleeping_pill.wav"),
	&"select_magic_glove": preload("res://assets/audio/sfx/select_magic_glove.wav"),
	&"select_heal_blast": preload("res://assets/audio/sfx/select_heal_blast.wav"),
	&"select_block_recovery": preload("res://assets/audio/sfx/select_block_recovery.wav"),
	&"use_reverse_direction": preload("res://assets/audio/sfx/use_reverse_direction.wav"),
	&"use_water_bottle": preload("res://assets/audio/sfx/use_water_bottle.wav"),
	&"use_increase_steps": preload("res://assets/audio/sfx/use_increase_steps.wav"),
	&"use_hold_position": preload("res://assets/audio/sfx/use_hold_position.wav"),
	&"use_inspect_bomb": preload("res://assets/audio/sfx/use_inspect_bomb.wav"),
	&"use_double_damage": preload("res://assets/audio/sfx/use_double_damage.wav"),
	&"use_deflect_blast": preload("res://assets/audio/sfx/use_deflect_blast.wav"),
	&"use_sleeping_pill": preload("res://assets/audio/sfx/use_sleeping_pill.wav"),
	&"use_magic_glove": preload("res://assets/audio/sfx/use_magic_glove.wav"),
	&"use_heal_blast": preload("res://assets/audio/sfx/use_heal_blast.wav"),
	&"use_block_recovery": preload("res://assets/audio/sfx/use_block_recovery.wav"),
	&"bomb_pass": preload("res://assets/audio/sfx/bomb_pass.wav"),
	&"bomb_hold": preload("res://assets/audio/sfx/bomb_hold.wav"),
	&"round_timed": preload("res://assets/audio/sfx/round_timed.wav"),
	&"round_chance": preload("res://assets/audio/sfx/round_chance.wav"),
	&"round_recovery": preload("res://assets/audio/sfx/round_recovery.wav"),
	&"round_blocked": preload("res://assets/audio/sfx/round_blocked.wav"),
	&"hurt_player": preload("res://assets/audio/sfx/hurt_player.wav"),
	&"hurt_npc": preload("res://assets/audio/sfx/hurt_npc.wav"),
	&"death_player": preload("res://assets/audio/sfx/death_player.wav"),
	&"death_npc": preload("res://assets/audio/sfx/death_npc.wav"),
	&"blast_normal": preload("res://assets/audio/sfx/blast_normal.wav"),
	&"blast_double": preload("res://assets/audio/sfx/blast_double.wav"),
	&"blast_heal": preload("res://assets/audio/sfx/blast_heal.wav"),
	&"blast_heal_double": preload("res://assets/audio/sfx/blast_heal_double.wav"),
}
const TRACKS: Array[AudioStreamOggVorbis] = [
	preload("res://assets/audio/music/workshop_team.ogg"),
	preload("res://assets/audio/music/workshop_landlord.ogg"),
	preload("res://assets/audio/music/workshop_duel.ogg"),
]

@onready var _music: AudioStreamPlayer = $Music
@onready var _effects: AudioStreamPlayer = $Effects

var _voices: AudioStreamPlaybackPolyphonic
var _music_mode := -1
var _music_fade: Tween

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stream := AudioStreamPolyphonic.new()
	stream.polyphony = 12
	_effects.stream = stream
	_effects.play()
	_voices = _effects.get_stream_playback() as AudioStreamPlaybackPolyphonic

func play_mode(mode: int) -> void:
	if mode == _music_mode or DisplayServer.get_name() == "headless":
		return
	_music_mode = mode
	if _music_fade != null:
		_music_fade.kill()
	_music_fade = create_tween()
	if _music.playing:
		_music_fade.tween_property(_music, "volume_db", -40.0, 0.26)
	_music_fade.tween_callback(_start_track.bind(mode))
	_music_fade.tween_property(_music, "volume_db", -8.0, 0.55)

func _start_track(mode: int) -> void:
	var track: AudioStreamOggVorbis = TRACKS[mode].duplicate()
	track.loop = true
	_music.stream = track
	_music.volume_db = -40.0
	_music.play()

func select_item(item: StringName) -> void:
	play_cue(StringName("select_" + String(item)), -9.0)

func use_item(item: StringName, player: bool) -> void:
	play_cue(StringName("use_" + String(item)), -4.0 if player else -7.0)

func play_cue(cue: StringName, volume_db: float = 0.0) -> void:
	if _voices != null:
		var stream: AudioStream = CUES.get(cue, CUES[&"select_hold_position"])
		_voices.play_stream(stream, 0.0, volume_db, 1.0, AudioServer.PLAYBACK_TYPE_DEFAULT, &"SFX")

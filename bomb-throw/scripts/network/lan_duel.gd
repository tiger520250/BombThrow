extends Node

signal room_changed
signal match_opened
signal lobby_opened
signal batch_available
signal turn_opened
signal connection_ended(message: String)
signal chat_changed(new_message: bool)

const Rules = preload("res://scripts/rules/match_rules.gd")
const Config = preload("res://scripts/data/match_config.gd")
const Challenge = preload("res://scripts/data/challenge_session.gd")
const Items = preload("res://scripts/rules/item_rules.gd")
const Npc = preload("res://scripts/npc/npc_policy.gd")
const Selection = preload("res://scripts/rules/landlord_selection.gd")
const DEFAULT_CONFIG = preload("res://resources/match/prototype_match.tres")
const PROFILE := "user://lan_profile.cfg"
const PORT := 24570
const VERSION := 15
const MODE_CONFIRM_MS := 15000
const CHAT_PANEL = preload("res://scenes/ui/room_chat.tscn")
const CHAT_LIMIT := 160
const CHAT_HISTORY_LIMIT := 50
const CHAT_INTERVAL_MS := 500
const AVATAR_NAMES := ["工人", "工头", "机械师", "账房"]
const HOST := 1
const NAME_LIMIT := 12
const TURN_SECONDS := 15.0
const ITEM_SECONDS := 5.0
const UNLIMITED_TURN := -1
const CONNECT_TIMEOUT := 8000
const PRESENT_TIMEOUT := 45000
const CHOICE_TIMEOUT := 15000

var nickname := ""
var local_seat := 0
var status := ""
var joined := false
var hosting := false
var active := false
var mode := Config.Mode.DUEL
var room_config: Config = DEFAULT_CONFIG.duplicate()
var bomb_selection: Config.BombSelection:
	get: return room_config.bomb_selection
var _avatars: Array[int] = []
var _forfeits: Array[int] = []
var _discards: Dictionary = {}
var mode_notice_revision := -1
var mode_notice_deadline := 0
var notice_confirmed := false
var notice_count := 0
var notice_total := 0
var _notice_votes: Dictionary = {}
var _published_mode := -1
var deadline := 0
var revision := 0
var room_peer: ENetMultiplayerPeer
var total := 0
var roster: Array[Dictionary] = []
var opening_phase := &""
var opening_text := ""
var can_choose := false

var _peers: Dictionary[int, int] = {}
var _balances: Dictionary[int, Challenge] = {}
var _rules: Rules
var _match_number := 0
var _batch: Dictionary
var _waiting: Dictionary[int, bool] = {}
var _action_seconds := TURN_SECONDS
var _watchdog := 0
var _deadline_revision := -1
var _opening_id := 0
var _opening_deadline := 0
var _candidates: Array[int] = []
var _choices: Dictionary[int, int] = {}
var _landlord := -1
var _player_names: Array[String] = []
var _npc_traits: Array[Vector4i] = []
var _npc_rng: RandomNumberGenerator
var _npc_reading := -1
var _npc_choice: Dictionary = {}
var _npc_due := 0
var _pending_pass := false
var _reaction_checked := false
var _room_revision := 0
var _standby: ENetMultiplayerPeer
var _resume_key := ""
var _routes: Dictionary = {}
var _successor := -1
var _successor_ip := ""
var _successor_port := 0
var _checkpoint: Dictionary = {}
var _recovering := false
var _recover_until := 0
var _retry_at := 0
var _resync_after_migration := false
var _old_host := 0
var _last_presented := 0
var _recovered_balances: Dictionary = {}
var _room_port := PORT
var chat_history: PackedStringArray = []
var _chat_panel: CanvasLayer
var _last_chat_by_peer: Dictionary[int, int] = {}
var _next_chat_at := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var profile := ConfigFile.new()
	if profile.load(PROFILE) == OK:
		nickname = clean_name(str(profile.get_value("player", "nickname", "")))
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_connect_failed)
	multiplayer.server_disconnected.connect(_server_left)
	multiplayer.peer_disconnected.connect(_peer_left)

static func clean_name(value: String) -> String:
	var result := ""
	for i in value.length():
		var code := value.unicode_at(i)
		if code >= 32 and code not in range(127, 160) and code not in range(0x202a, 0x202f) and code not in range(0x2066, 0x206a):
			result += value[i]
	return result.strip_edges().left(NAME_LIMIT).strip_edges()

func set_nickname(value: String) -> void:
	nickname = clean_name(value)
	var profile := ConfigFile.new()
	profile.set_value("player", "nickname", nickname)
	profile.save(PROFILE)

func create_room(port: int = PORT) -> Error:
	close()
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_server(port, 3)
	if result != OK:
		return result
	hosting = true
	_room_port = port
	room_peer = peer
	multiplayer.multiplayer_peer = peer
	_peers[HOST] = 0
	_balances[HOST] = Challenge.new()
	roster = [{"name": nickname if not nickname.is_empty() else "房主", "ready": true, "avatar": 0}]
	_open_chat()
	_update_room()
	return OK

func join_room(address: String, port: int = PORT) -> Error:
	close()
	var separator := address.rfind(":")
	if separator >= 0 and address.count(":") == 1:
		var port_text := address.substr(separator + 1)
		if not port_text.is_valid_int() or int(port_text) not in range(1, 65536):
			return ERR_INVALID_PARAMETER
		port = int(port_text)
		address = address.left(separator)
	if not address.is_valid_ip_address():
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_client(address, port)
	if result != OK:
		return result
	_prepare_standby()
	room_peer = peer
	multiplayer.multiplayer_peer = peer
	_watchdog = Time.get_ticks_msec() + CONNECT_TIMEOUT
	status = "正在连接…"
	room_changed.emit()
	return OK

func close() -> void:
	_clear_mode_notice()
	_published_mode = -1
	if is_instance_valid(_chat_panel):
		remove_child(_chat_panel)
		_chat_panel.queue_free()
		_chat_panel = null
	chat_history.clear()
	_last_chat_by_peer.clear()
	_next_chat_at = 0
	_recovering = false
	_last_presented = 0
	_resync_after_migration = false
	_recovered_balances.clear()
	_recover_until = 0
	_retry_at = 0
	_resume_key = ""
	_routes.clear()
	_successor = -1
	_checkpoint.clear()
	if _standby != null:
		_standby.close()
		_standby = null
	active = false
	joined = false
	hosting = false
	deadline = 0
	revision = 0
	_deadline_revision = -1
	mode = Config.Mode.DUEL
	room_config = DEFAULT_CONFIG.duplicate()
	_avatars.clear()
	_forfeits.clear()
	_discards.clear()
	local_seat = 0
	status = ""
	_watchdog = 0
	_waiting.clear()
	_batch.clear()
	_roster_reset()
	_rules = null
	total = 0
	_match_number = 0
	_npc_due = 0
	_pending_pass = false
	_reaction_checked = false
	_room_revision = 0
	if room_peer != null:
		room_peer.close()
		room_peer = null
		multiplayer.multiplayer_peer = null

func _roster_reset() -> void:
	_peers.clear()
	_balances.clear()
	roster.clear()
	_player_names.clear()
	_reset_opening()

func _reset_opening() -> void:
	opening_phase = &""
	opening_text = ""
	can_choose = false
	_opening_deadline = 0
	_choices.clear()
	_candidates.clear()

func _connected() -> void:
	var port := _standby.host.get_local_port() if _standby != null else 0
	if _recovering:
		_resume_seat.rpc_id(HOST, local_seat, _resume_key, port)
	else:
		_hello.rpc_id(HOST, VERSION, nickname, port)

func _connect_failed() -> void:
	if _recovering:
		_retry_at = Time.get_ticks_msec() + 400
	elif room_peer != null:
		_end_connection("连接失败，请检查地址和房主网络。")

func _server_left() -> void:
	if active and _successor >= 0 and not hosting:
		if not _recovering:
			_recovering = true
			_recover_until = Time.get_ticks_msec() + 12000
			_watchdog = 0
			deadline = 0
			_start_recovery.call_deferred()
	elif room_peer != null:
		_end_connection("房主已离开房间。")

func _peer_left(id: int) -> void:
	if not hosting or not _peers.has(id):
		return
	var seat := _peers[id]
	_last_chat_by_peer.erase(id)
	_peers.erase(id)
	if mode_notice_revision >= 0:
		_notice_votes.erase(seat)
		_update_notice_votes()
	_balances.erase(id)
	_routes.erase(seat)
	if active:
		_queue_departure(seat)
		if not _recovering:
			_sync_successor(revision)
		return
	if opening_phase != &"":
		_reset_opening()
		_player_names.clear()
	roster.remove_at(seat)
	for peer: int in _peers:
		if _peers[peer] > seat:
			_peers[peer] -= 1
	_reindex_routes(seat)
	_reset_ready()

func _queue_departure(seat: int) -> void:
	roster[seat].left = true
	_waiting.erase(seat)
	_discards.erase(seat)
	if not _forfeits.has(seat):
		_forfeits.append(seat)
	if _waiting.is_empty():
		_continue_turn.call_deferred(revision)

func _end_connection(message: String) -> void:
	close()
	status = message
	connection_ended.emit(message)
	room_changed.emit()

func address_label(address: String) -> String:
	return address if _room_port == PORT else "%s:%d" % [address, _room_port]

func seat_count() -> int:
	return [4, 3, 2][mode]

func can_start() -> bool:
	if not hosting or active or opening_phase != &"" or roster.size() < 2:
		return false
	for player in roster:
		if not player.ready:
			return false
	return true

@rpc("any_peer", "call_remote", "reliable")
func _hello(version: int, requested_name: String, standby_port: int) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if not hosting or peer <= HOST or _peers.has(peer):
		return
	if version != VERSION:
		_rejected.rpc_id(peer, "联机版本不同，请使用同一版本。")
		return
	if active or opening_phase != &"" or roster.size() >= seat_count():
		_rejected.rpc_id(peer, "房间已满或正在对局。")
		return
	var player_name := clean_name(requested_name)
	if player_name.is_empty():
		player_name = "玩家 %d" % (roster.size() + 1)
	for player: Dictionary in roster:
		if player.name.nocasecmp_to(player_name) == 0:
			_rejected.rpc_id(peer, "这个昵称已经有人用了，请修改后再加入。")
			return
	var key := Crypto.new().generate_random_bytes(24).hex_encode()
	_routes[roster.size()] = {"ip": room_peer.get_peer(peer).get_remote_address(), "port": standby_port, "key": key}
	_accept_key.rpc_id(peer, key)
	_peers[peer] = roster.size()
	_balances[peer] = Challenge.new()
	for index in _match_number:
		_balances[peer].begin_match()
	roster.append({"name": player_name, "ready": false, "avatar": _first_avatar()})
	_reset_ready()
	_receive_chat_history.rpc_id(peer, chat_history)

func _open_chat() -> void:
	if _chat_panel == null:
		_chat_panel = CHAT_PANEL.instantiate()
		add_child(_chat_panel)

static func _clean_chat(value: String) -> String:
	var body := ""
	for ch in value:
		var code := ch.unicode_at(0)
		if code in [9, 10, 13, 0x2028, 0x2029]:
			body += " "
		elif code >= 32 and not (code >= 127 and code <= 159) and not (code >= 0x202a and code <= 0x202e) and not (code >= 0x2066 and code <= 0x2069):
			body += ch
	return body.strip_edges()

func send_chat(value: String) -> String:
	if room_peer == null or _recovering or not (hosting or joined):
		return "房间尚未连接，请稍后发送"
	if value.length() > CHAT_LIMIT:
		return "每条最多 %d 字" % CHAT_LIMIT
	var body := _clean_chat(value)
	if body.is_empty():
		return "请输入消息"
	var now := Time.get_ticks_msec()
	if now < _next_chat_at:
		return "发送太快，请稍后重试"
	if hosting:
		_relay_chat(HOST, body)
	elif rpc_id(HOST, &"_request_chat", body) != OK:
		return "消息未发出，请重试"
	_next_chat_at = now + CHAT_INTERVAL_MS
	return ""

@rpc("any_peer", "call_remote", "reliable")
func _request_chat(body: String) -> void:
	if hosting and not _recovering:
		_relay_chat(multiplayer.get_remote_sender_id(), body)

func _relay_chat(peer: int, value: String) -> void:
	if not _peers.has(peer) or value.length() > CHAT_LIMIT:
		return
	var body := _clean_chat(value)
	var now := Time.get_ticks_msec()
	if body.is_empty() or now < _last_chat_by_peer.get(peer, 0):
		return
	_last_chat_by_peer[peer] = now + CHAT_INTERVAL_MS
	var line := "%s：%s" % [roster[_peers[peer]].name, body]
	for recipient: int in _peers:
		if recipient != HOST:
			_receive_chat.rpc_id(recipient, line)
	_receive_chat(line)

@rpc("authority", "call_remote", "reliable")
func _receive_chat(line: String) -> void:
	chat_history.append(line)
	if chat_history.size() > CHAT_HISTORY_LIMIT:
		chat_history.remove_at(0)
	chat_changed.emit(true)

@rpc("authority", "call_remote", "reliable")
func _receive_chat_history(lines: PackedStringArray) -> void:
	chat_history = lines.duplicate()
	chat_changed.emit(false)

@rpc("authority", "call_remote", "reliable")
func _rejected(message: String) -> void:
	_end_connection(message)

func set_mode(selection: int) -> void:
	if not hosting or active or opening_phase != &"" or selection not in range(3):
		return
	var previous := mode
	mode = selection as Config.Mode
	if roster.size() > seat_count():
		mode = previous
		room_changed.emit()
	elif mode != previous:
		_reset_ready()

func set_bomb_selection(selection: int) -> void:
	if hosting and not active and opening_phase == &"" and selection in range(3) and selection != bomb_selection:
		room_config.bomb_selection = selection as Config.BombSelection
		_reset_ready()

func set_table_settings(settings: Config) -> void:
	if hosting and not active and opening_phase == &"" and room_config.table_settings() != settings.table_settings():
		room_config.apply_table_settings(settings.table_settings())
		_reset_ready()

func avatar_available(avatar: int, seat: int) -> bool:
	if avatar not in range(AVATAR_NAMES.size()):
		return false
	for i in roster.size():
		if i != seat and roster[i].avatar == avatar:
			return false
	return true

func _first_avatar() -> int:
	for avatar in AVATAR_NAMES.size():
		if avatar_available(avatar, -1):
			return avatar
	return -1

func change_profile(value: String, avatar: int) -> void:
	if active or opening_phase != &"" or roster.is_empty():
		return
	if hosting:
		_apply_profile(HOST, value, avatar)
	elif joined:
		_request_profile.rpc_id(HOST, value, avatar)

@rpc("any_peer", "call_remote", "reliable")
func _request_profile(value: String, avatar: int) -> void:
	if hosting and not active and opening_phase == &"":
		_apply_profile(multiplayer.get_remote_sender_id(), value, avatar)

func _apply_profile(peer: int, value: String, avatar: int) -> void:
	if not _peers.has(peer):
		return
	var seat := _peers[peer]
	var name_value := clean_name(value)
	var error := ""
	if name_value.is_empty():
		error = "请输入昵称"
	elif not avatar_available(avatar, seat):
		error = "这个形象已被选走"
	for i in roster.size():
		if i != seat and name_value.nocasecmp_to(roster[i].name) == 0:
			error = "这个昵称已经有人用了"
	if not error.is_empty():
		if peer == HOST:
			_profile_error(error)
		else:
			_profile_error.rpc_id(peer, error)
		return
	if roster[seat].name == name_value and roster[seat].avatar == avatar:
		return
	roster[seat].name = name_value
	roster[seat].avatar = avatar
	roster[seat].ready = peer == HOST
	if peer == HOST:
		set_nickname(name_value)
	_room_revision += 1
	_update_room()

@rpc("authority", "call_remote", "reliable")
func _profile_error(message: String) -> void:
	status = message
	room_changed.emit()

func _reset_ready() -> void:
	for seat in range(1, roster.size()):
		roster[seat].ready = false
	_room_revision += 1
	_update_room()

func toggle_ready() -> void:
	if joined and not active and not hosting and opening_phase == &"":
		_set_ready.rpc_id(HOST, _room_revision, not roster[local_seat].ready)

@rpc("any_peer", "call_remote", "reliable")
func _set_ready(settings_revision: int, value: bool) -> void:
	var seat: int = _peers.get(multiplayer.get_remote_sender_id(), -1)
	if hosting and not active and opening_phase == &"" and seat > 0 and settings_revision == _room_revision:
		roster[seat].ready = value
		_update_room()

func _update_room() -> void:
	joined = roster.size() >= 2
	status = "等待玩家加入" if not joined else ("所有玩家已准备" if can_start() else "等待玩家准备")
	for peer: int in _peers:
		if peer == HOST:
			continue
		var seat := _peers[peer]
		_receive_room.rpc_id(peer, _room_revision, mode, room_config.table_settings(), roster, seat,
			opening_phase, opening_text, _opening_id, _can_choose(seat))
	can_choose = _can_choose(0)
	room_changed.emit()

@rpc("authority", "call_remote", "reliable")
func _receive_room(settings_revision: int, selected_mode: int, settings: Dictionary,
		players: Array[Dictionary], seat: int, phase: StringName, detail: String, choice_id: int, choice_enabled: bool) -> void:
	_room_revision = settings_revision
	mode = selected_mode as Config.Mode
	room_config.apply_table_settings(settings)
	roster = players
	local_seat = seat
	if nickname != players[seat].name:
		set_nickname(players[seat].name)
	opening_phase = phase
	opening_text = detail
	_opening_id = choice_id
	can_choose = choice_enabled
	joined = true
	_open_chat()
	_watchdog = 0
	status = "已准备，等待房主开局" if roster[seat].ready else "已加入房间"
	room_changed.emit()

func start_match() -> void:
	if not can_start():
		return
	_player_names.clear()
	_avatars.clear()
	for player in roster:
		_avatars.append(player.avatar)
	for avatar in AVATAR_NAMES.size():
		if _avatars.size() < seat_count() and not _avatars.has(avatar):
			_avatars.append(avatar)
	for seat in seat_count():
		_player_names.append(roster[seat].name if seat < roster.size() else "NPC %d" % (seat + 1))
	if mode == Config.Mode.LANDLORD:
		_candidates.assign(range(seat_count()))
		_start_opening(&"claim", "抢地主")
	else:
		_begin_match(-1)

func _start_opening(phase: StringName, detail: String) -> void:
	_opening_id += 1
	opening_phase = phase
	opening_text = detail
	_choices.clear()
	_opening_deadline = Time.get_ticks_msec() + CHOICE_TIMEOUT
	for seat in _candidates:
		if seat >= roster.size():
			_choices[seat] = randi_range(0, 1 if phase == &"claim" else 2)
	_update_room()
	_resolve_opening_if_ready()

func _can_choose(seat: int) -> bool:
	return opening_phase in [&"claim", &"gesture"] and _candidates.has(seat) and not _choices.has(seat)

func choose_opening(choice: int) -> void:
	if not can_choose:
		return
	if hosting:
		_apply_opening(0, _opening_id, choice)
	else:
		_receive_opening.rpc_id(HOST, _opening_id, choice)

@rpc("any_peer", "call_remote", "reliable")
func _receive_opening(choice_id: int, choice: int) -> void:
	var seat: int = _peers.get(multiplayer.get_remote_sender_id(), -1)
	if hosting and seat > 0:
		_apply_opening(seat, choice_id, choice)

func _apply_opening(seat: int, choice_id: int, choice: int) -> void:
	if choice_id != _opening_id or not _can_choose(seat) or Time.get_ticks_msec() >= _opening_deadline:
		return
	if choice < 0 or choice > (1 if opening_phase == &"claim" else 2):
		return
	_choices[seat] = choice
	if _choices.size() == _candidates.size():
		_resolve_opening_if_ready()
	else:
		_update_room()

func _resolve_opening_if_ready() -> void:
	if _choices.size() != _candidates.size():
		return
	var detail := PackedStringArray()
	if opening_phase == &"claim":
		var claims: Array[bool] = []
		for seat in seat_count():
			claims.append(_choices[seat] == 1)
			if claims.back():
				detail.append(_player_names[seat])
		_candidates = Selection.candidates(claims)
		if _candidates.size() > 1:
			_start_opening(&"gesture", ("无人抢地主" if detail.is_empty() else "抢地主  " + "、".join(detail)) + "\n猜拳定地主")
			return
	else:
		for seat in _candidates:
			detail.append("%s · %s" % [_player_names[seat], Selection.GESTURE_NAMES[_choices[seat]]])
		_candidates = Selection.advance(_choices)
		if _candidates.size() > 1:
			opening_phase = &"tie"
			opening_text = "   /   ".join(detail) + "\n仍有并列，继续猜拳"
			_opening_deadline = Time.get_ticks_msec() + 1600
			_update_room()
			return
	_landlord = _candidates[0]
	opening_phase = &"result"
	opening_text = ("%s\n" % "   /   ".join(detail) if opening_text.ends_with("猜拳定地主") and not detail.is_empty() else "") + "%s成为地主，第一轮持弹" % _player_names[_landlord]
	_opening_deadline = Time.get_ticks_msec() + 1800
	_update_room()

func _tick_opening() -> void:
	match opening_phase:
		&"result":
			_begin_match(_landlord)
		&"tie":
			_start_opening(&"gesture", "猜拳定地主")
		&"claim", &"gesture":
			for seat in _candidates:
				if not _choices.has(seat):
					_choices[seat] = 0 if opening_phase == &"claim" else randi_range(0, 2)
			_resolve_opening_if_ready()

func _begin_match(landlord: int) -> void:
	_reset_opening()
	_rules = Rules.new()
	_match_number += 1
	for balance: Challenge in _balances.values():
		balance.begin_match()
	var config: Config = room_config.duplicate()
	config.solo_duel_player_starts_rounds = false
	config.mode = mode
	var match_seed := randi()
	_npc_traits = config.traits_for_match(match_seed)
	_npc_rng = Npc.decision_rng(match_seed)
	_npc_reading = -1
	_reaction_checked = false
	_pending_pass = false
	var opening := _rules.start(config, _match_number, match_seed, landlord)
	_publish([opening], -1, -1, TURN_SECONDS, true)

func rematch() -> void:
	if not active:
		return
	if hosting:
		_return_to_lobby()
	else:
		_request_lobby.rpc_id(HOST, revision)

@rpc("any_peer", "call_remote", "reliable")
func _request_lobby(expected_revision: int) -> void:
	if hosting and _peers.has(multiplayer.get_remote_sender_id()) and expected_revision == revision:
		_return_to_lobby()

func _return_to_lobby() -> void:
	if not active or not _waiting.is_empty() or _rules.snapshot().outcome == &"":
		return
	_compact_room()
	_receive_lobby.rpc()
	_receive_lobby()
	_reset_ready()

@rpc("authority", "call_remote", "reliable")
func _receive_lobby() -> void:
	active = false
	lobby_opened.emit()

func _compact_room() -> void:
	var remaining: Array[Dictionary] = []
	var routes := {}
	var order := [HOST]
	for peer in _peers:
		if peer != HOST:
			order.append(peer)
	for peer: int in order:
		var player := roster[_peers[peer]]
		if _routes.has(_peers[peer]):
			routes[remaining.size()] = _routes[_peers[peer]]
		_peers[peer] = remaining.size()
		remaining.append(player)
	roster = remaining
	_routes = routes
	local_seat = 0
	_forfeits.clear()
	_discards.clear()

func initial_avatars() -> Array:
	var avatars: Array[int] = []
	for player in roster:
		avatars.append(player.avatar)
	for avatar in AVATAR_NAMES.size():
		if avatars.size() < seat_count() and not avatars.has(avatar):
			avatars.append(avatar)
	var ordered := []
	for seat in seat_count():
		ordered.append(avatars[server_seat(seat)])
	return ordered

func display_seat(seat: int) -> int:
	return posmod(seat - local_seat, seat_count())

func server_seat(seat: int) -> int:
	return posmod(seat + local_seat, seat_count())

func _turn_accepts_actions() -> bool:
	return active and not _recovering and (deadline == UNLIMITED_TURN or deadline > Time.get_ticks_msec())

func send_action(kind: StringName, match_id: int, turn_id: int, source: int = -1,
		target: int = -1, target_seat: int = -1) -> void:
	if not _turn_accepts_actions():
		return
	if target_seat >= 0:
		target_seat = server_seat(target_seat)
	if hosting:
		_apply_action(local_seat, revision, match_id, turn_id, kind, source, target, target_seat)
	else:
		_receive_action.rpc_id(HOST, revision, match_id, turn_id, kind, source, target, target_seat)

@rpc("any_peer", "call_remote", "reliable")
func _receive_action(expected: int, match_id: int, turn_id: int, kind: StringName,
		source: int, target: int, target_seat: int) -> void:
	var seat: int = _peers.get(multiplayer.get_remote_sender_id(), -1)
	if hosting and seat >= 0:
		_apply_action(seat, expected, match_id, turn_id, kind, source, target, target_seat)

func _apply_action(seat: int, expected: int, match_id: int, turn_id: int, kind: StringName,
		source: int, target: int, target_seat: int) -> void:
	if expected != revision or not _turn_accepts_actions():
		return
	var view := _rules.snapshot()
	if view.match_id != match_id or view.turn_id != turn_id:
		return
	match kind:
		&"use":
			if source < 0 or source >= view.inventories[seat].size() or seat != view.holder:
				return
			var item: StringName = view.inventories[seat][source]
			if item == Items.GLOVE:
				if target_seat not in range(seat_count()) or target not in range(Rules.SLOT_COUNT):
					return
				var stolen: StringName = view.inventories[target_seat][target]
				if stolen != Rules.EMPTY_SLOT:
					_use(view, seat, item, source, target_seat, target, stolen)
			else:
				_use(view, seat, item, source)
		&"ward":
			_play_ward(view, seat)
		&"pot":
			_gift(view, seat, Items.POT, source, -1, target)
		&"clip":
			if target_seat >= 0:
				_gift(view, seat, Items.CLIP, source, target_seat, target)
		&"pass":
			if seat == view.holder and view.asleep[seat] == 0:
				_pass(view)

func discard(match_id: int, slot: int, item: StringName, version: int) -> void:
	if _recovering or not active or room_peer == null:
		return
	if hosting:
		_queue_discard(local_seat, match_id, slot, item, version)
	else:
		_receive_discard.rpc_id(HOST, match_id, slot, item, version)

@rpc("any_peer", "call_remote", "reliable")
func _receive_discard(match_id: int, slot: int, item: StringName, version: int) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if hosting and active and _peers.has(peer):
		_queue_discard(_peers[peer], match_id, slot, item, version)

func _queue_discard(seat: int, match_id: int, slot: int, item: StringName, version: int) -> void:
	if _recovering or _rules.discard_status(match_id, Vector2i(seat, slot), item, version, seat) != &"ok":
		return
	_discards[seat] = {"slot": slot, "item": item, "version": version, "match_id": match_id}
	if _waiting.is_empty():
		_continue_turn(revision)

func _use(view: Dictionary, seat: int, item: StringName, source: int = -1, target_seat: int = -1,
		target: int = -1, stolen: StringName = &"") -> void:
	var result := _rules.use_item(view.match_id, view.turn_id, seat, item, target_seat, stolen, source, target)
	if result.is_empty():
		return
	var reading: int = result.get("private_reading", -1)
	if seat >= roster.size() and reading >= 0:
		_npc_reading = reading
	var events: Array = [result.event]
	if result.event.get("gift_ready", false) and seat >= roster.size():
		var clip_gift := Npc.choose_clip_gift(_rules, seat, _npc_traits[seat - 1], _npc_reading)
		if not clip_gift.is_empty():
			var gift := _rules.gift_item(view.match_id, view.turn_id, seat, Items.CLIP,
				clip_gift.slot, clip_gift.target)
			if not gift.is_empty():
				gift.kind = &"gift"
				events.append(gift)
	_reaction_checked = false
	_publish(events, seat, reading, ITEM_SECONDS)

func _play_ward(view: Dictionary, seat: int) -> bool:
	var ward := _rules.place_ward(view.match_id, view.turn_id, seat)
	if ward.is_empty():
		return false
	ward.kind = &"ward"
	_publish([ward], -1, -1, _remaining_time())
	return true

func _gift(view: Dictionary, seat: int, tool: StringName, slot: int,
		target_seat: int = -1, tool_slot: int = -1) -> bool:
	var gift := _rules.gift_item(view.match_id, view.turn_id, seat, tool, slot, target_seat, tool_slot)
	if gift.is_empty():
		return false
	gift.kind = &"gift"
	_reaction_checked = false
	_publish([gift], -1, -1, ITEM_SECONDS if tool == Items.POT else _remaining_time())
	return true

func _remaining_time() -> float:
	return maxf(0.1, (deadline - Time.get_ticks_msec()) / 1000.0) if deadline > 0 else _action_seconds

func _pass(view: Dictionary) -> void:
	if not _pending_pass:
		var reaction := _npc_plan(view, true).reaction as Dictionary
		if not reaction.is_empty() and _play_ward(view, reaction.seat):
			_pending_pass = true
			return
	_pending_pass = false
	_reaction_checked = false
	_npc_reading = -1
	var events := _rules.end_turn(view.match_id, view.turn_id, view.holder)
	if not events.is_empty():
		_publish(events, -1, -1, TURN_SECONDS)

func _npc_plan(view: Dictionary, closing: bool) -> Dictionary:
	var human_seats: Array[int] = []
	human_seats.assign(range(roster.size()))
	return Npc.plan_event(_rules, view, _npc_traits, _npc_rng, _npc_reading, closing, human_seats)

func _play_npc(view: Dictionary) -> void:
	var choice := _npc_choice
	if choice.is_empty():
		_pass(view)
	elif choice.has("discard_slot"):
		var event := _rules.discard_npc_item(view.match_id, view.turn_id, view.holder, choice.discard_slot)
		if event.is_empty():
			_pass(view)
		else:
			_reaction_checked = false
			_publish([event], -1, -1, _remaining_time())
	elif choice.item in [Items.POT, Items.CLIP]:
		if not _gift(view, view.holder, choice.item, choice.gift_slot, choice.get("recipient", -1)):
			_pass(view)
	else:
		_use(view, view.holder, choice.item, -1, choice.get("target", -1), -1, choice.get("stolen", &""))

func _publish(events: Array, reading_seat: int, reading: int, seconds: float, opening: bool = false) -> void:
	var view := _rules.snapshot()
	view.names = _player_names
	view.avatars = _avatars
	_action_seconds = seconds
	_npc_due = 0
	_waiting.clear()
	for seat: int in _peers.values():
		_waiting[seat] = true
	_watchdog = Time.get_ticks_msec() + PRESENT_TIMEOUT
	var sequence := revision + 1
	for peer: int in _peers:
		if peer == HOST:
			continue
		var seat := _peers[peer]
		_receive_batch.rpc_id(peer, sequence, _seat_view(view, seat, peer), events,
			reading if reading_seat == seat else -1, opening, _balances[peer].total)
	_receive_batch(sequence, _seat_view(view, local_seat, HOST), events, reading if reading_seat == local_seat else -1,
		opening, _balances[HOST].total)
	if mode_notice_revision == sequence:
		_update_notice_votes()
	_sync_successor(sequence)

func _seat_view(view: Dictionary, seat: int, peer: int) -> Dictionary:
	var personal := view.duplicate()
	if view.outcome != &"":
		personal.outcome = _rules.outcome_for(seat)
		_balances[peer].settle(_match_number, personal.outcome)
	var versions: Array[int] = []
	for slot in Rules.SLOT_COUNT:
		versions.append(_rules.slot_version(Vector2i(seat, slot)))
	personal.slot_versions = versions
	personal.pot_options = _rules.gift_options(seat, Items.POT)
	personal.clip_choices = _rules.clip_options(seat)
	personal.pot_target = _rules.gift_recipient(seat, Items.POT)
	return personal

@rpc("authority", "call_remote", "reliable")
func _receive_batch(sequence: int, view: Dictionary, events: Array, reading: int, opening: bool, balance: int) -> void:
	if sequence <= revision:
		return
	revision = sequence
	if not opening and _published_mode != -1 and _published_mode != view.mode and view.outcome == &"":
		mode_notice_revision = sequence
		mode_notice_deadline = 0
		notice_total = _peers.size() if hosting else roster.size()
		notice_count = 0
		notice_confirmed = false
		_notice_votes.clear()
	else:
		_clear_mode_notice()
	_published_mode = view.mode
	deadline = 0
	total = balance
	_batch = {"revision": sequence, "view": view, "events": events, "reading": reading}
	if opening:
		_reset_opening()
		active = true
		match_opened.emit()
	else:
		batch_available.emit()

func take_batch() -> Dictionary:
	var batch := _batch
	_batch = {}
	return batch

func confirm_mode_notice(sequence: int) -> void:
	if mode_notice_revision != sequence or notice_confirmed or _recovering:
		return
	notice_confirmed = true
	if hosting:
		_record_notice_vote(local_seat, sequence)
	else:
		_vote_mode.rpc_id(HOST, sequence)

@rpc("any_peer", "call_remote", "reliable")
func _vote_mode(sequence: int) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if hosting and _peers.has(peer):
		_record_notice_vote(_peers[peer], sequence)

func _record_notice_vote(seat: int, sequence: int) -> void:
	if sequence != mode_notice_revision or sequence < 0:
		return
	_notice_votes[seat] = true
	_update_notice_votes()

func _update_notice_votes() -> void:
	var remaining := maxi(0, mode_notice_deadline - Time.get_ticks_msec()) if mode_notice_deadline > 0 else -1
	var done := _notice_votes.size() >= _peers.size() or remaining == 0
	for peer in _peers:
		if peer != HOST:
			_notice_progress.rpc_id(peer, mode_notice_revision, _notice_votes.size(), _peers.size(), remaining, done)
	_notice_progress(mode_notice_revision, _notice_votes.size(), _peers.size(), remaining, done)

func start_mode_notice_clock(sequence: int) -> void:
	if hosting and not _recovering and mode_notice_revision == sequence and mode_notice_deadline == 0:
		mode_notice_deadline = Time.get_ticks_msec() + MODE_CONFIRM_MS
		_update_notice_votes()

@rpc("authority", "call_remote", "reliable")
func _notice_progress(sequence: int, count: int, total_seats: int, remaining: int, done: bool) -> void:
	if mode_notice_revision != sequence:
		return
	if not hosting and remaining >= 0:
		mode_notice_deadline = Time.get_ticks_msec() + remaining
	notice_count = count
	notice_total = total_seats
	if done:
		_clear_mode_notice()
		if hosting and _waiting.is_empty():
			_continue_turn.call_deferred(sequence)

func _clear_mode_notice() -> void:
	mode_notice_revision = -1
	mode_notice_deadline = 0
	notice_confirmed = false
	_notice_votes.clear()

func acknowledge(sequence: int) -> void:
	_last_presented = maxi(_last_presented, sequence)
	if _recovering:
		return
	if hosting:
		_acknowledge_seat(local_seat, sequence)
	elif active:
		_receive_ack.rpc_id(HOST, sequence)

@rpc("any_peer", "call_remote", "reliable")
func _receive_ack(sequence: int) -> void:
	var seat: int = _peers.get(multiplayer.get_remote_sender_id(), -1)
	if hosting and seat >= 0:
		_acknowledge_seat(seat, sequence)

func _acknowledge_seat(seat: int, sequence: int) -> void:
	if not active or sequence != revision or not _waiting.erase(seat) or not _waiting.is_empty():
		return
	_watchdog = 0
	_continue_turn.call_deferred(sequence)

func _continue_turn(sequence: int) -> void:
	if _recovering or not hosting or not active or sequence != revision:
		return
	if mode_notice_revision == sequence or not _waiting.is_empty():
		return
	while not _forfeits.is_empty():
		var seat: int = _forfeits.pop_front()
		var events := _rules.forfeit(seat)
		if not events.is_empty():
			_resync_after_migration = false
			_pending_pass = false
			_reaction_checked = false
			_npc_reading = -1
			_publish(events, -1, -1, TURN_SECONDS)
			return
	if _resync_after_migration:
		_resync_after_migration = false
		_publish([], -1, -1, _action_seconds)
		return
	for seat: int in _discards.keys():
		var request: Dictionary = _discards[seat]
		_discards.erase(seat)
		if _rules.discard_item(request.match_id, Vector2i(seat, request.slot), request.item, request.version, seat):
			_reaction_checked = false
			_publish([{"kind": &"discard", "seat": seat, "slot": request.slot, "item": request.item}],
				-1, -1, _remaining_time())
			return
	var view := _rules.snapshot()
	if view.outcome != &"":
		_open_turn(sequence, 0)
		return
	if view.asleep[view.holder] > 0 or _pending_pass:
		_pass(view)
		return
	var plan := _npc_plan(view, false)
	var reaction: Dictionary = plan.reaction
	if not _reaction_checked and not reaction.is_empty():
		_reaction_checked = true
		if reaction.item == Items.WARD and _play_ward(view, reaction.seat):
			return
		if reaction.item == Items.CLIP and _gift(view, reaction.seat, Items.CLIP, reaction.gift_slot):
			return
	if view.holder >= roster.size():
		_npc_choice = plan.holder
		_npc_due = Time.get_ticks_msec() + 1050
	_open_turn(sequence, UNLIMITED_TURN if room_config.unlimited_turn_time else maxi(1, roundi(_action_seconds * 1000.0)))

func _open_turn(sequence: int, milliseconds: int) -> void:
	for peer: int in _peers:
		if peer != HOST:
			_receive_turn.rpc_id(peer, sequence, milliseconds)
	_receive_turn(sequence, milliseconds)

@rpc("authority", "call_remote", "reliable")
func _receive_turn(sequence: int, milliseconds: int) -> void:
	if sequence != revision or _deadline_revision == sequence:
		return
	_deadline_revision = sequence
	deadline = Time.get_ticks_msec() + milliseconds if milliseconds > 0 else milliseconds
	turn_opened.emit()

func _prepare_standby() -> void:
	_standby = ENetMultiplayerPeer.new()
	if _standby.create_server(0, 3) != OK:
		_standby = null

@rpc("authority", "call_remote", "reliable")
func _accept_key(key: String) -> void:
	_resume_key = key

func _reindex_routes(removed: int) -> void:
	var next := {}
	for seat: int in _routes:
		next[seat - int(seat > removed)] = _routes[seat]
	_routes = next

func _sync_successor(sequence: int) -> void:
	var candidate := -1
	for seat: int in _routes:
		if _routes[seat].port > 0 and (candidate < 0 or seat < candidate):
			candidate = seat
	var address: String = _routes[candidate].ip if candidate >= 0 else ""
	var port: int = _routes[candidate].port if candidate >= 0 else 0
	var balances := {}
	for peer in _peers:
		var account := _balances[peer]
		balances[_peers[peer]] = [account.total, account.wins, account._current_match, account._settled]
	for peer in _peers:
		if peer == HOST:
			continue
		var data := {}
		if _peers[peer] == candidate:
			data = {"revision": sequence, "rules": _rules.checkpoint(), "routes": _routes, "roster": roster,
				"avatars": _avatars, "names": _player_names, "balances": balances, "traits": _npc_traits,
				"npc_rng": _npc_rng.state, "reading": _npc_reading, "match": _match_number,
				"forfeits": _forfeits, "seconds": _action_seconds}
		_recovery_info.rpc_id(peer, local_seat, candidate, address, port, data)

@rpc("authority", "call_remote", "reliable")
func _recovery_info(host_seat: int, candidate: int, address: String, port: int, data: Dictionary) -> void:
	_old_host = host_seat
	_successor = candidate
	_successor_ip = address
	_successor_port = port
	_checkpoint = data

func _start_recovery() -> void:
	if not active or not _recovering:
		return
	if local_seat != _successor:
		_dial_successor()
		return
	if _standby == null or _checkpoint.is_empty():
		_end_connection("无法接替房主，缺少对局数据。")
		return
	var data := _checkpoint
	multiplayer.multiplayer_peer = null
	room_peer.close()
	room_peer = _standby
	_standby = null
	multiplayer.multiplayer_peer = room_peer
	hosting = true
	_room_port = room_peer.host.get_local_port()
	_peers.clear()
	_peers[HOST] = local_seat
	_routes = data.routes.duplicate(true)
	_routes.erase(local_seat)
	roster.assign(data.roster)
	_player_names.assign(data.names)
	_avatars.assign(data.avatars)
	_npc_traits.assign(data.traits)
	_npc_rng = RandomNumberGenerator.new()
	_npc_rng.state = data.npc_rng
	_npc_reading = data.reading
	_match_number = data.match
	_action_seconds = data.seconds
	_recovered_balances = data.balances
	_balances.clear()
	_restore_balance(HOST, local_seat)
	var config: Config = room_config.duplicate()
	config.mode = mode
	_rules = Rules.new()
	_rules.restore_checkpoint(config, data.rules)
	_forfeits.assign(data.forfeits)
	_queue_departure(_old_host)
	_waiting.clear()
	_watchdog = 0
	revision = maxi(revision, data.revision)
	if _routes.is_empty():
		_finish_recovery()

func _dial_successor() -> void:
	_retry_at = 0
	multiplayer.multiplayer_peer = null
	room_peer.close()
	room_peer = ENetMultiplayerPeer.new()
	if room_peer.create_client(_successor_ip, _successor_port) != OK:
		_retry_at = Time.get_ticks_msec() + 400
	else:
		multiplayer.multiplayer_peer = room_peer

func _restore_balance(peer: int, seat: int) -> void:
	var account := Challenge.new()
	var saved: Array = _recovered_balances[seat]
	account.total = saved[0]
	account.wins = saved[1]
	account._current_match = saved[2]
	account._settled = saved[3]
	_balances[peer] = account

@rpc("any_peer", "call_remote", "reliable")
func _resume_seat(seat: int, key: String, port: int) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if not hosting or not _recovering or not _routes.has(seat) or _peers.has(peer) or seat in _peers.values():
		return
	if key != _routes[seat].key:
		return
	_peers[peer] = seat
	_routes[seat].port = port
	_routes[seat].ip = room_peer.get_peer(peer).get_remote_address()
	_restore_balance(peer, seat)
	if _peers.size() == _routes.size() + 1:
		_finish_recovery()

func _finish_recovery() -> void:
	for seat: int in _routes.keys():
		if seat not in _peers.values():
			_routes.erase(seat)
			_queue_departure(seat)
	_recovering = false
	_recover_until = 0
	_resync_after_migration = true
	if mode_notice_revision >= 0:
		if notice_confirmed:
			_notice_votes[local_seat] = true
		_update_notice_votes()
	# Finish the animation already playing on each client before any new event.
	for peer in _peers:
		_waiting[_peers[peer]] = true
		if peer != HOST:
			_recovery_ready.rpc_id(peer, revision)
			_receive_chat_history.rpc_id(peer, chat_history)
	_watchdog = Time.get_ticks_msec() + PRESENT_TIMEOUT
	if _last_presented >= revision:
		_acknowledge_seat(local_seat, revision)

@rpc("authority", "call_remote", "reliable")
func _recovery_ready(sequence: int) -> void:
	_recovering = false
	if notice_confirmed and mode_notice_revision == sequence:
		_vote_mode.rpc_id(HOST, sequence)
	_recover_until = 0
	_watchdog = 0
	if _last_presented >= sequence:
		acknowledge(sequence)
	elif revision < sequence:
		# The previous host disconnected before this client received its last batch.
		revision = sequence
		acknowledge(sequence)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _recovering:
		if now >= _recover_until:
			if hosting:
				_finish_recovery()
			else:
				_end_connection("无法连接接替的房主，请检查局域网。")
		elif not hosting and _retry_at > 0 and now >= _retry_at:
			_dial_successor()
		return
	if hosting and mode_notice_deadline > 0 and now >= mode_notice_deadline:
		_update_notice_votes()
	if _watchdog > 0 and now >= _watchdog:
		_watchdog = 0
		if hosting and active:
			for peer in _peers.keys():
				if peer != HOST and _waiting.has(_peers[peer]):
					room_peer.disconnect_peer(peer)
					_peer_left(peer)
		else:
			_end_connection("连接已超时。")
	elif hosting and _opening_deadline > 0 and now >= _opening_deadline:
		_tick_opening()
	elif hosting and active and deadline != 0:
		if deadline > 0 and now >= deadline:
			_pass(_rules.snapshot())
		elif _npc_due > 0 and now >= _npc_due:
			_npc_due = 0
			_play_npc(_rules.snapshot())


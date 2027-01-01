extends Node

# NetworkManager.gd (v142.10 GLOBAL SYNC - RECOVERY MODE)
# Manager de red robusto con todas las señales requeridas para evitar crasheos.

signal connection_established
signal connection_lost
signal player_auth_success(data)
signal login_success(data)
signal auth_success(data)
signal auth_error(msg)
signal spawn_entity(data)
signal remove_entity(id)
signal update_wallet(data)
signal combat_log(msg)
signal party_invitation(data)
signal party_update(data)
signal chat_message(data)
signal chat_received(data)
signal inventory_data(data)
signal player_updated(data)
signal player_stat_sync(data)
signal player_disconnected(id)
signal player_fired(data)
signal enemy_updated(data)
signal enemy_fired(data)
signal enemy_dead(data)
signal aoi_entities_exited(data)
signal reward_received(data)
signal level_up(data)
signal admin_config_updated(data)
signal remote_skill_used(data)
signal basic_attack_performed(data)
signal basic_attack_hit(data)
signal basic_attack_updated(data)
signal ultimate_updated(data)
signal ultimate_triggered(data)
signal ultimate_cd_refund(data)
signal combo_triggered(data)
signal combo_ready(data)
signal combo_charges_sync(data)
signal combo_cooldown_refund(data)
signal enemy_kill_session(data)
signal enemy_action(data)
signal enemy_aura(data)
signal enemy_aura_tick(data)

signal loot_spawned(data)
signal loot_despawned(data)
signal loot_content(data)

signal resource_nodes_received(data)
signal resource_node_spawned(data)
signal resource_node_updated(data)
signal resource_node_depleted(data)
signal resource_collect_started(data)
signal resource_collect_cancelled(data)
signal resource_collected(data)

signal enemy_damaged(data)
signal enemy_healed(data)
signal boss_effect(data)
signal boss_colors_start(data)
signal boss_colors_end(data)
signal blind_state(data)
signal slow_state(data)
signal stun_state(data)
signal root_state(data)
signal silence_state(data)
signal hook_pulled(data)
signal fireball_pull(data)
signal wind_push(data)
signal config_updated(data)
signal game_notification(data)
signal unlocks_updated(unlocks) # v600.0: Desbloqueos obtenidos por misiones
signal clear_zone_entities(zoneId)
signal clear_enemy_projectiles(data)
signal online_count_updated(count)
signal clan_data(data)
signal clan_member_status(data)
signal spawn_area(data)
signal remove_area(data)
signal beacon_pulse(data)
signal taunt_event(data)
signal blindness_event(data)
signal interference_event(data) # v268.30
signal freeze_event(data) # v268.40
signal ship_equip_data(data)
signal environment_damaged(data) # v266.350: Daño Ambiental
signal trade_invitation_received(data) # v300.100
signal player_inspect_data(data)
signal trade_started(data)
signal trade_partner_update(data)
signal trade_partner_ready(data)
signal trade_success(data)
signal trade_cancelled(data)
signal extraction_queue_joined(data) # v2.2
signal extraction_match_found(data)
signal extraction_match_countdown(data) # v2.5
signal extraction_match_cancelled(data)
signal extraction_start(data)
signal extraction_countdown(data)
signal extraction_cancelled(data)
signal extraction_final_success(data)
signal extraction_failed(data)
signal raid_time_update(data)

signal altar_defense_invitation(data)
signal altar_defense_cancelled(data)
signal altar_defense_success(data)
signal altar_state_update(data)
signal update_exit_portals(data)

signal arena_queue_joined(data)
signal arena_queue_left
signal arena_queue_update(data)
signal arena_match_started(data)
signal arena_state_update(data)
signal arena_finished(data)

signal vault_data(data)
signal vault_updated(data)
signal housing_state(data)
signal market_data(data) # v500.0: Casa de Subastas
signal market_update(data)
signal market_purchase_result(data)
signal market_mailbox_updated(data)
signal support_mailbox_updated(data)
signal fog_data(data) # v800.0: Niebla de guerra persistente
signal tutorial_state_updated(data)
signal socket_event_received(event_name, data)

signal status_effects_sync(data)
signal cast_started(data)
signal cast_cancelled(data)
signal cast_rejected(data)
signal enemy_cast_started(data)
signal enemy_cast_ended(data)
signal enemy_cast_cancelled(data)
signal battle_pass_state(data)
signal combat_meter_update(data)
signal death_recap_received(data)
signal combat_state_sync(data)


var socket: WebSocketPeer = WebSocketPeer.new()
var network_connected: bool = false
var online_count: int = 1 # v220.20: Conteo global persistente
var was_manual_logout: bool = false # v221.21: Evitar bucle de login en debug
var my_socket_id: String = "" # v168.04: ID Local para evitar self-cloning
var auth_token: String = ""
var login_name: String = ""
var is_logged_in: bool = false # v244.60: Control global de estado de sesión
var server_config: Dictionary = {} # v301.7: Cache local de la configuración del servidor
var completed_quests_cache: Array = [] # v400.0: Misiones completadas (para requisitos de equipamiento)
var active_quests_cache: Array = [] # v600.1: Misiones activas (portales sellados por misión)
var unlocks_cache: Array = [] # v600.0: Desbloqueos obtenidos (portales, armas, habilidades, talentos)
var quests_state_loaded: bool = false
var ping_start_time: int = 0
var current_ms: int = 0
var is_registering: bool = false # v244.10: Soporte para creación de cuenta
var current_user_data: Dictionary = {} 
var support_mailbox: Array = []
var current_arena_data: Dictionary = {}
var last_death_recap: Dictionary = {}

# Sincronización segura del tiempo del servidor (Evita hacks de hora local)
var time_synced: bool = false
var ticks_at_sync: int = 0
var server_time_at_sync: int = 0

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS

func connect_to_server(ip: String, port: int, p_name: String, p_token: String = "", registering: bool = false):
	is_registering = registering

	var state = socket.get_ready_state()
	if state != WebSocketPeer.STATE_CLOSED and state != WebSocketPeer.STATE_CLOSING:
		print("[NET] Socket activo detectado. Cerrando para nueva conexión...")
		socket.close()
		socket = WebSocketPeer.new()
		socket.inbound_buffer_size = 4 * 1024 * 1024
		socket.outbound_buffer_size = 8 * 1024 * 1024
		socket.max_queued_packets = 2048
		network_connected = false
		
	# Asegurar que el socket inicial también tenga el buffer configurado (12 MB total vs 32 MB en WASM/móvil)
	socket.inbound_buffer_size = 4 * 1024 * 1024
	socket.outbound_buffer_size = 8 * 1024 * 1024
	socket.max_queued_packets = 2048

	login_name = p_name
	auth_token = p_token
	var url = ""
	if ip.contains(".") and not ip.is_valid_ip_address():
		# Es un dominio (ej. Cloudflare Tunnel), usamos WSS y omitimos el puerto manual si es estándar
		url = "wss://" + ip + "/socket.io/?EIO=4&transport=websocket"
	else:
		# Es una IP clásica (ej. 127.0.0.1 o tu IP pública), usamos WS y el puerto
		url = "ws://" + str(ip) + ":" + str(port) + "/socket.io/?EIO=4&transport=websocket"
		
	print("[NET] Conectando a ", url)
	var err = socket.connect_to_url(url)
	if err != OK:
		print("[NET-ERR] Error al iniciar socket: ", err)
		network_connected = false

func logout():
	print("[NET] Cerrando sesión y limpiando estado...")
	_ping_loop_seq += 1
	was_manual_logout = true
	is_logged_in = false
	auth_token = ""
	login_name = ""
	my_socket_id = ""
	time_synced = false
	server_config = {}
	current_user_data = {}
	quests_state_loaded = false
	completed_quests_cache = []
	active_quests_cache = []
	unlocks_cache = []
	support_mailbox = []
	current_arena_data = {}
	last_death_recap = {}
	socket.close()
	socket = WebSocketPeer.new()
	network_connected = false
	connection_lost.emit()

func _process(_delta):
	socket.poll()
	var state = socket.get_ready_state()
	
	if state == WebSocketPeer.STATE_OPEN:
		if not network_connected:
			network_connected = true
			connection_established.emit()
			
		while socket.get_available_packet_count():
			var p = socket.get_packet().get_string_from_utf8()
			_handle_packet(p)
			
	elif state == WebSocketPeer.STATE_CLOSED:
		if network_connected:
			network_connected = false
			is_logged_in = false
			server_config = {}
			current_user_data = {}
			quests_state_loaded = false
			last_death_recap = {}
			connection_lost.emit()
			print("[NET] Desconectado.")

func _handle_packet(p_string: String):
	if p_string.begins_with("2") or p_string.begins_with("3"): 
		if p_string == "2": socket.send_text("3")
		return
		
	if p_string.begins_with("0"):
		socket.send_text("40")
		return
		
	if p_string.begins_with("40"):
		network_connected = true
		connection_established.emit()
		_start_ping_loop()
		if is_registering:
			send_event("register", {"user": login_name, "password": auth_token})
		else:
			send_event("login", {"user": login_name, "password": auth_token})
		return
		
	if p_string.begins_with("42"):
		var json_str = p_string.substr(2)
		var json = JSON.new()
		var res = json.parse(json_str)
		if res == OK:
			var arr = json.data
			if typeof(arr) == TYPE_ARRAY and arr.size() >= 1:
				var event_data = null
				if arr.size() >= 2:
					event_data = arr[1]
				_dispatch_event(arr[0], event_data)

func _dispatch_event(e_name: String, e_data: Variant):
	match e_name:
		"loginSuccess", "authSuccess":
			my_socket_id = str(e_data.get("socketId", ""))
			current_user_data = e_data
			if e_data.has("gameData") and e_data.gameData.has("supportMailbox"):
				support_mailbox = e_data.gameData.supportMailbox
			# Cargar primero la configuración real del servidor en los autoloads antes de disparar login/spawn
			if e_data.has("adminConfig") and typeof(e_data.adminConfig) == TYPE_DICTIONARY:
				server_config = e_data.adminConfig
				if GameConstants and GameConstants.has_method("update_from_server"):
					GameConstants.update_from_server(e_data.adminConfig)
				config_updated.emit(e_data.adminConfig)
				admin_config_updated.emit(e_data.adminConfig)
			
			# v400.0: Solicitar misiones completadas para validar requisitos de equipamiento
			quests_state_loaded = false
			last_death_recap = {}
			send_event("getQuestsState", {})
			
			is_logged_in = true
			auth_success.emit(e_data)
			login_success.emit(e_data)
			player_auth_success.emit(e_data)
		"authError":
			auth_error.emit(e_data)
		"spawnEntity", "enemySpawn":
			spawn_entity.emit(e_data)
			enemy_updated.emit(e_data)
		"removeEntity":
			remove_entity.emit(str(e_data.get("id", "")))
		"playerMoved", "newPlayer", "currentPlayers":
			if typeof(e_data) == TYPE_DICTIONARY:
				if e_name == "newPlayer" or e_name == "playerMoved" or e_data.has("id"):
					if not e_data.has("id") and e_data.has("socketId"): e_data["id"] = str(e_data["socketId"])
					if e_data.has("id") and str(e_data.id) != str(my_socket_id):
						if e_name == "newPlayer": print("[NET] Nuevo Piloto Detectado: ", e_data.id)
						_dispatch_single_player(e_data)
				else:
					# currentPlayers list logic
					print("[NET] Sincronía Inicial de Pilotos: ", e_data.size(), " encontrados.")
					for p_id in e_data: 
						if str(p_id) == str(my_socket_id): continue
						var p_val = e_data[p_id]
						if typeof(p_val) == TYPE_DICTIONARY:
							p_val["id"] = str(p_id)
							_dispatch_single_player(p_val)
		"updateEntity":
			if typeof(e_data) == TYPE_DICTIONARY:
				if str(e_data.get("id", "")) != my_socket_id:
					_dispatch_single_player(e_data)
		"playerUpdated":
			# v221.50: NO filtrar self - el jugador necesita recibir sus propios cambios de PvP
			if typeof(e_data) == TYPE_DICTIONARY and e_data.has("id"):
				player_updated.emit(e_data)
		"onlineCount":
			online_count = int(e_data)
			online_count_updated.emit(online_count)
		"changeZoneDone":
			# Limpia enemigos/players viejos antes de cargar los de la nueva zona
			clear_zone_entities.emit(e_data)
		"enemiesMoved", "currentEnemies":
			if typeof(e_data) == TYPE_DICTIONARY:
				if e_data.has("id"):
					enemy_updated.emit(e_data)
				else:
					for en_id in e_data: 
						var e_val = e_data[en_id]
						if typeof(e_val) == TYPE_DICTIONARY:
							e_val["id"] = str(en_id)
							enemy_updated.emit(e_val)
		"walletData": update_wallet.emit(e_data)
		"combatLog":
			var msg = ""
			if typeof(e_data) == TYPE_DICTIONARY:
				msg = e_data.get("msg", "")
			else:
				msg = str(e_data)
			combat_log.emit(msg)
		"partyInvitation": party_invitation.emit(e_data)
		"partyUpdate": party_update.emit(e_data)
		"chatMessage":
			chat_message.emit(e_data)
			chat_received.emit(e_data)
		"playerFire":
			if str(e_data.get("id", "")) != my_socket_id:
				_dispatch_single_player(e_data, "player_fired")
		"enemyFire", "serverEnemyFire": enemy_fired.emit(e_data)
		"serverEnemyAction": enemy_action.emit(e_data)
		"serverEnemyAura": enemy_aura.emit(e_data)
		"serverEnemyAuraTick": enemy_aura_tick.emit(e_data)
		"enemyDamaged": enemy_damaged.emit(e_data)
		"enemyHealed": enemy_healed.emit(e_data)
		"enemyDead", "serverEnemyDead": enemy_dead.emit(e_data)
		"aoiEntitiesExited": aoi_entities_exited.emit(e_data)
		"enemyKillSession": enemy_kill_session.emit(e_data)
		"bossEffect": boss_effect.emit(e_data)
		"bossColorsStart": boss_colors_start.emit(e_data)
		"bossColorsEnd": boss_colors_end.emit(e_data)
		"lootSpawned": loot_spawned.emit(e_data)
		"lootDespawned": loot_despawned.emit(e_data)
		"lootContent": loot_content.emit(e_data)
		"resourceNodes": resource_nodes_received.emit(e_data)
		"resourceNodeSpawned": resource_node_spawned.emit(e_data)
		"resourceNodeUpdated": resource_node_updated.emit(e_data)
		"resourceNodeDepleted": resource_node_depleted.emit(e_data)
		"resourceCollectStarted": resource_collect_started.emit(e_data)
		"resourceCollectCancelled": resource_collect_cancelled.emit(e_data)
		"resourceCollected": resource_collected.emit(e_data)
		"environmentDamage": environment_damaged.emit(e_data)
		"clanMemberStatus": clan_member_status.emit(e_data)
		"spawnArea": spawn_area.emit(e_data)
		"removeArea": remove_area.emit(e_data)
		"beaconPulse": beacon_pulse.emit(e_data)
		"tauntEvent": taunt_event.emit(e_data)
		"blindState": blind_state.emit(e_data)
		"blindnessEvent": blindness_event.emit(e_data)
		"interferenceEvent": interference_event.emit(e_data) # v268.30
		"freezeEvent": freeze_event.emit(e_data) # v268.40
		"slowState": slow_state.emit(e_data)
		"stunState": stun_state.emit(e_data)
		"rootState": root_state.emit(e_data)
		"silenceState": silence_state.emit(e_data)
		"playerCastStart": cast_started.emit(e_data)
		"playerCastCancel": cast_cancelled.emit(e_data)
		"enemyCastStart": enemy_cast_started.emit(e_data)
		"enemyCastEnd": enemy_cast_ended.emit(e_data)
		"enemyCastCancel": enemy_cast_cancelled.emit(e_data)
		"castRejected": cast_rejected.emit(e_data)
		"castCancelled": cast_cancelled.emit(e_data)
		"hookPulled": hook_pulled.emit(e_data)
		"fireball_pull", "fireballPull": fireball_pull.emit(e_data)
		"windPush": wind_push.emit(e_data)
		"statusEffectsSync": status_effects_sync.emit(e_data)
		"gameNotification": game_notification.emit(e_data)
		"deathRecap":
			if typeof(e_data) == TYPE_DICTIONARY:
				last_death_recap = e_data
			death_recap_received.emit(e_data)
		"combatStateSync": combat_state_sync.emit(e_data)
		"playerInspectData": player_inspect_data.emit(e_data)
		"shipEquipData": ship_equip_data.emit(e_data)
		"clearEnemyProjectiles": clear_enemy_projectiles.emit(e_data)
		"adminConfigUpdated", "adminConfigLoaded": 
			server_config = e_data
			config_updated.emit(e_data)
			admin_config_updated.emit(e_data)
		"rewardReceived", "serverReward": reward_received.emit(e_data)
		"levelUp", "serverLevelUp": level_up.emit(e_data)
		"inventoryData", "inventorySync": 
			# v241.10: Unificación de Sincronía (Soporta Player, Items o Raw)
			var final_data = e_data
			if typeof(e_data) == TYPE_DICTIONARY and e_data.has("player"):
				final_data = e_data["player"]
			elif typeof(e_data) == TYPE_DICTIONARY and e_data.has("items"):
				final_data = e_data["items"]
			
			# v600.0: Cachear desbloqueos del perfil
			if typeof(final_data) == TYPE_DICTIONARY and final_data.has("unlocks") and typeof(final_data["unlocks"]) == TYPE_ARRAY:
				unlocks_cache = final_data["unlocks"]
				unlocks_updated.emit(unlocks_cache)
			
			inventory_data.emit(final_data)
		"playerStatSync":
			if typeof(e_data) == TYPE_DICTIONARY:
				if str(e_data.get("id", "")) != my_socket_id:
					# v214.170: Sincronizar visualmente al aliado con sus esferas nuevas
					_dispatch_single_player(e_data, "player_stat_sync")
				else:
					player_stat_sync.emit(e_data)
		"remotePlayerUsedSkill":
			if typeof(e_data) == TYPE_DICTIONARY:
				remote_skill_used.emit(e_data)
		"basicAttackPerformed":
			if typeof(e_data) == TYPE_DICTIONARY:
				basic_attack_performed.emit(e_data)
		"basicAttackHit":
			if typeof(e_data) == TYPE_DICTIONARY:
				basic_attack_hit.emit(e_data)
		"basicAttackUpdated":
			if typeof(e_data) == TYPE_DICTIONARY:
				basic_attack_updated.emit(e_data)
		"ultimateUpdated":
			if typeof(e_data) == TYPE_DICTIONARY:
				ultimate_updated.emit(e_data)
		"ultimateTriggered":
			if typeof(e_data) == TYPE_DICTIONARY:
				ultimate_triggered.emit(e_data)
		"ultimateCdRefund":
			if typeof(e_data) == TYPE_DICTIONARY:
				ultimate_cd_refund.emit(e_data)
		"comboTriggered":
			if typeof(e_data) == TYPE_DICTIONARY:
				combo_triggered.emit(e_data)
		"comboReady":
			if typeof(e_data) == TYPE_DICTIONARY:
				combo_ready.emit(e_data)
		"comboChargesSync":
			if typeof(e_data) == TYPE_DICTIONARY:
				combo_charges_sync.emit(e_data)
		"comboCooldownRefund":
			if typeof(e_data) == TYPE_DICTIONARY:
				combo_cooldown_refund.emit(e_data)
		"remoteStatSync":
			if typeof(e_data) == TYPE_DICTIONARY:
				if str(e_data.get("id", "")) != my_socket_id:
					_dispatch_single_player(e_data, "player_stat_sync")
				else:
					player_stat_sync.emit(e_data)
		"playerDisconnected":
			player_disconnected.emit(str(e_data))
		"clanData": clan_data.emit(e_data)
		"vaultData": vault_data.emit(e_data)
		"vaultUpdated": vault_updated.emit(e_data)
		"marketData": market_data.emit(e_data) # v500.0: Casa de Subastas
		"marketUpdate": market_update.emit(e_data)
		"marketPurchaseResult": market_purchase_result.emit(e_data)
		"marketMailboxUpdated": market_mailbox_updated.emit(e_data)
		"supportMailboxUpdated":
			support_mailbox = e_data
			support_mailbox_updated.emit(e_data)
		"clanMemberStatus": clan_member_status.emit(e_data)
		"pong_custom":
			current_ms = int(Time.get_ticks_msec() - ping_start_time)
			send_event("latencyUpdate", current_ms)
			if typeof(e_data) == TYPE_DICTIONARY and e_data.has("serverTime"):
				_sync_server_time(int(e_data["serverTime"]), current_ms)
		"tradeInvitationReceived": trade_invitation_received.emit(e_data)
		"tradeStarted": trade_started.emit(e_data)
		"tradePartnerUpdate": trade_partner_update.emit(e_data)
		"tradePartnerReady": trade_partner_ready.emit(e_data)
		"tradeSuccess": 
			trade_success.emit(e_data)
			# v300.650: AUTO-SYNC TRAS TRADE EXITOSO
			if typeof(e_data) == TYPE_DICTIONARY and e_data.has("inventoryData"):
				var inv_p = e_data["inventoryData"]
				if inv_p.has("player"): inv_p = inv_p["player"]
				inventory_data.emit(inv_p)
		"tradeCancelled": trade_cancelled.emit(e_data)
		"extraction_queue_joined": extraction_queue_joined.emit(e_data)
		"extraction_match_found": extraction_match_found.emit(e_data)
		"extraction_match_countdown": extraction_match_countdown.emit(e_data)
		"extraction_match_cancelled": extraction_match_cancelled.emit(e_data)
		"extraction_start": extraction_start.emit(e_data)
		"extraction_countdown": extraction_countdown.emit(e_data)
		"extraction_cancelled": extraction_cancelled.emit(e_data)
		"extraction_final_success": extraction_final_success.emit(e_data)
		"extraction_failed": extraction_failed.emit(e_data)
		"raid_time_update": raid_time_update.emit(e_data)
		"altarDefenseInvitation": altar_defense_invitation.emit(e_data)
		"altarDefenseCancelled": altar_defense_cancelled.emit(e_data)
		"altarDefenseSuccess": altar_defense_success.emit(e_data)
		"altarStateUpdate": altar_state_update.emit(e_data)
		"updateExitPortals": update_exit_portals.emit(e_data)
		"arenaQueueJoined": arena_queue_joined.emit(e_data)
		"arenaQueueLeft": arena_queue_left.emit()
		"arenaQueueUpdate": arena_queue_update.emit(e_data)
		"arenaMatchStarted":
			current_arena_data = e_data
			arena_match_started.emit(e_data)
		"arenaStateUpdate": arena_state_update.emit(e_data)
		"arenaFinished": arena_finished.emit(e_data)
		"housingState":
			housing_state.emit(e_data)
			socket_event_received.emit(e_name, e_data)
		"battlePassState":
			battle_pass_state.emit(e_data)
			socket_event_received.emit(e_name, e_data)
		"combatMeterUpdate":
			combat_meter_update.emit(e_data)
		"questsStateData":
			quests_state_loaded = true
			# v400.0: Cachear misiones completadas para validar requisitos de equipamiento
			if typeof(e_data) == TYPE_DICTIONARY and e_data.has("completed"):
				completed_quests_cache = e_data["completed"]
			# v600.1: Cachear misiones activas (para portales sellados por misión)
			if typeof(e_data) == TYPE_DICTIONARY and e_data.has("active") and typeof(e_data["active"]) == TYPE_ARRAY:
				active_quests_cache = e_data["active"]
			# v600.0: Cachear desbloqueos obtenidos
			if typeof(e_data) == TYPE_DICTIONARY and e_data.has("unlocks") and typeof(e_data["unlocks"]) == TYPE_ARRAY:
				unlocks_cache = e_data["unlocks"]
				unlocks_updated.emit(unlocks_cache)
			socket_event_received.emit(e_name, e_data)
		"unlocksUpdated":
			# v600.0: El servidor notificó desbloqueos nuevos
			if typeof(e_data) == TYPE_ARRAY:
				unlocks_cache = e_data
				unlocks_updated.emit(unlocks_cache)
		"fogData":
			fog_data.emit(e_data)
			socket_event_received.emit(e_name, e_data)
		"tutorialStateUpdated":
			if typeof(e_data) == TYPE_DICTIONARY and current_user_data.has("gameData") and typeof(current_user_data["gameData"]) == TYPE_DICTIONARY:
				current_user_data["gameData"]["tutorial"] = e_data
			tutorial_state_updated.emit(e_data)
			socket_event_received.emit(e_name, e_data)
		_:
			socket_event_received.emit(e_name, e_data)


func _dispatch_single_player(p_data: Dictionary, p_signal: String = "player_updated"):
	# v167.96: No normalizar agresivamente. Confiar en el 'id' del objeto si existe.
	if p_signal == "player_updated": player_updated.emit(p_data)
	elif p_signal == "player_fired": player_fired.emit(p_data)
	elif p_signal == "player_stat_sync": player_stat_sync.emit(p_data)
	
	# v214.99: SINCRONÍA VISUAL DE ESFERAS (Recuperación de Activos Aliados)
	if p_data.has("id"):
		var pid = str(p_data.id)
		var world = get_tree().get_first_node_in_group("world_node")
		if world:
			# Buscar la nave remota en el diccionario del mundo (mucho más rápido y seguro)
			var rp = null
			if "remote_players" in world and world.remote_players.has(pid):
				rp = world.remote_players[pid]
			if is_instance_valid(rp):
				var sm = rp.get_node_or_null("SpheresManager")
				if not is_instance_valid(sm):
					# Inyectar Manager si no existe
					var sm_script = load("res://scripts/systems/SpheresManager.gd")
					if sm_script:
						sm = Node2D.new(); sm.set_script(sm_script)
						sm.name = "SpheresManager"; rp.add_child(sm)
						print("[NET] SpheresManager inyectado en aliado: ", pid)
				
				if is_instance_valid(sm):
					var sps = p_data.get("spheres")
					if typeof(sps) == TYPE_ARRAY:
						# Actualizar los datos (La esfera hará el resto en su _process)
						for i in range(min(sps.size(), 4)):
							var sph_in_data = sps[i]
							if typeof(sph_in_data) == TYPE_DICTIONARY:
								sm.equip_item(i, sph_in_data)
						sm.emit_signal("spheres_updated")

func send_event(p_ename: String, p_val: Variant):
	if p_ename == "changeZone":
		var z_str = ""
		if typeof(p_val) == TYPE_DICTIONARY:
			z_str = str(p_val.get("zoneId", "1"))
		else:
			z_str = str(p_val)
			
		if GameConstants.get("MAPS_CONFIG") and GameConstants.MAPS_CONFIG.has(z_str):
			var map_cfg = GameConstants.MAPS_CONFIG[z_str]
			var pvp_mode = map_cfg.get("pvpMode", "tranquila")
			if pvp_mode == "mandatory" or pvp_mode == "full_drop" or pvp_mode == "partial_drop" or pvp_mode == "inferno":
				show_pvp_warning(p_val, pvp_mode)
				return
	_send_event_direct(p_ename, p_val)

func _send_event_direct(p_ename: String, p_val: Variant):
	if network_connected:
		var pack = "42" + JSON.stringify([p_ename, p_val])
		socket.send_text(pack)

func show_pvp_warning(target_zone_id: Variant, pvp_mode: String):
	# Si ya existe un modal previo abierto, liberarlo
	var existing = get_tree().root.get_node_or_null("PvpWarningCanvas")
	if is_instance_valid(existing):
		existing.queue_free()

	# Construir modal independiente premium con la misma estética Sci-Fi del juego
	var canvas_layer = CanvasLayer.new()
	canvas_layer.name = "PvpWarningCanvas"
	canvas_layer.layer = 205
	get_tree().root.add_child(canvas_layer)
	if get_tree().root.has_node("UIWindowManager"):
		get_tree().root.get_node("UIWindowManager").register_modal(canvas_layer, func():
			if is_instance_valid(canvas_layer):
				canvas_layer.queue_free()
		)
	
	# 1. Overlay a pantalla completa con atenuación y bloqueo de clics externos
	var overlay = PanelContainer.new()
	overlay.name = "PvpWarningOverlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb_dim = StyleBoxFlat.new()
	sb_dim.bg_color = Color(0.0, 0.0, 0.0, 0.65)
	overlay.add_theme_stylebox_override("panel", sb_dim)
	canvas_layer.add_child(overlay)
	
	# 2. CenterContainer para centrado geométrico perfecto en cualquier resolución
	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	# 3. Determinar colores y textos de advertencia según el modo PvP
	var warn_color = Color(0.9, 0.5, 0.1)
	var title_text = "🚨 ADVERTENCIA DE SEGURIDAD 🚨"
	var desc = ""

	var z_key = str(target_zone_id.get("zoneId", "1")) if typeof(target_zone_id) == TYPE_DICTIONARY else str(target_zone_id)
	var map_cfg: Dictionary = GameConstants.MAPS_CONFIG.get(z_key, {}) if (GameConstants.get("MAPS_CONFIG") is Dictionary) else {}
	var drop_extra = bool(map_cfg.get("dropExtraSlots", pvp_mode == "inferno"))
	var drop_extra_loot = bool(map_cfg.get("dropExtraSlotsToLoot", false))
	var extra_warn = ""
	if (pvp_mode == "full_drop" or pvp_mode == "inferno") and drop_extra:
		extra_warn = "\n• Pierdes TODAS tus ranuras extra instaladas (vuelve a 1W+1S+1E)"
		if drop_extra_loot:
			extra_warn += " y caen al cofre del suelo"

	if pvp_mode == "inferno":
		warn_color = Color(1.0, 0.1, 0.1)
		title_text = "🔥 INFIERNO - ¡NO HAY RETORNO! 🔥"
		desc = "[center][color=#ff0000][b]🔥 ¡ZONA INFIERNO! 🔥[/b][/color]\n\n[color=#ff4444][b]⚠️ PVP OBLIGATORIO ⚠️[/b][/color]\n\nSi eres derrotado en este mapa:\n[color=red][b]• Pierdes TODO tu inventario\n• Pierdes TODOS tus items equipados\n• ¡TU NAVE SERÁ DESTRUIDA PERMANENTEMENTE!" + extra_warn + "\n• Serás enviado al Lobby con la nave por defecto[/b][/color]\n\n[color=#ff6666][b]¿ESTÁS ABSOLUTAMENTE SEGURO DE INGRESAR?[/b][/color][/center]"
	elif pvp_mode == "full_drop":
		warn_color = Color(1.0, 0.2, 0.2)
		title_text = "🚨 ADVERTENCIA CRÍTICA 🚨"
		desc = "[center]¡ATENCIÓN PILOTO! El sector tiene:\n[color=#ff3333][b]⚡ PVP OBLIGATORIO Y PÉRDIDA TOTAL DE ITEMS ⚡[/b][/color]\n\nSi eres derrotado en este mapa, [color=yellow][b]perderás y dropearás absolutamente todo[/b][/color] lo que tengas equipado y en el inventario." + ("[color=red][b]" + extra_warn + "[/b][/color]" if extra_warn != "" else "") + "\n\n¿Deseas ingresar bajo tu propio riesgo?[/center]"
	elif pvp_mode == "partial_drop":
		warn_color = Color(1.0, 0.5, 0.1)
		title_text = "🚨 ADVERTENCIA CRÍTICA 🚨"
		desc = "[center]¡ATENCIÓN PILOTO! El sector tiene:\n[color=#ffaa33][b]⚡ PVP OBLIGATORIO Y PÉRDIDA DE INVENTARIO ⚡[/b][/color]\n\nSi eres derrotado en este mapa, [color=yellow][b]perderás todo tu inventario[/b][/color], pero conservarás los items equipados.\n\n¿Deseas ingresar bajo tu propio riesgo?[/center]"
	elif pvp_mode == "mandatory":
		warn_color = Color(0.9, 0.5, 0.1)
		title_text = "🚨 ADVERTENCIA DE SEGURIDAD 🚨"
		desc = "[center]El sector al que intentas entrar es una:\n\n[color=#ff5555][b]🔥 ZONA DE COMBATE PVP OBLIGATORIO 🔥[/b][/color]\n\n¿Estás seguro de que deseas ingresar?[/center]"
	else:
		desc = "[center]El sector al que intentas entrar es una zona de combate.\n\n¿Estás seguro de que deseas ingresar?[/center]"

	# 4. Contenedor Premium Sci-Fi
	var p = PanelContainer.new()
	p.custom_minimum_size = Vector2(480, 260)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(p)

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.008, 0.01, 0.98) if pvp_mode == "inferno" else Color(0.012, 0.022, 0.038, 0.98)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_width_top = 4
	sb.border_color = warn_color
	sb.set_corner_radius_all(8)
	sb.corner_detail = 12
	sb.anti_aliasing = true
	sb.shadow_color = Color(0, 0, 0, 0.8)
	sb.shadow_size = 25
	p.add_theme_stylebox_override("panel", sb)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	p.add_child(margin)

	var v = VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(v)

	# Título centrado
	var tl = Label.new()
	tl.text = title_text
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.add_theme_color_override("font_color", warn_color)
	tl.add_theme_font_size_override("font_size", 13)
	v.add_child(tl)

	# Descripción centrada
	var rt = RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt.text = desc
	v.add_child(rt)

	# Contenedor de Botones centrado
	var hb = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 22)
	v.add_child(hb)

	# Botón ENTRAR con estética Sci-Fi acorde al color de advertencia
	var bc = Button.new()
	bc.text = "ENTRAR"
	bc.custom_minimum_size = Vector2(130, 38)
	bc.add_theme_font_size_override("font_size", 10)
	var sb_bc = StyleBoxFlat.new()
	sb_bc.bg_color = Color(warn_color.r * 0.35, warn_color.g * 0.35, warn_color.b * 0.35, 0.5)
	sb_bc.border_width_left = 1; sb_bc.border_width_top = 1; sb_bc.border_width_right = 1; sb_bc.border_width_bottom = 1
	sb_bc.border_color = warn_color
	sb_bc.set_corner_radius_all(5)
	bc.add_theme_stylebox_override("normal", sb_bc)
	var sb_bch = StyleBoxFlat.new()
	sb_bch.bg_color = Color(warn_color.r * 0.55, warn_color.g * 0.55, warn_color.b * 0.55, 0.75)
	sb_bch.border_width_left = 1; sb_bch.border_width_top = 1; sb_bch.border_width_right = 1; sb_bch.border_width_bottom = 1
	sb_bch.border_color = warn_color.lightened(0.2)
	sb_bch.set_corner_radius_all(5)
	bc.add_theme_stylebox_override("hover", sb_bch)
	bc.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	bc.pressed.connect(func():
		_send_event_direct("changeZone", target_zone_id)
		canvas_layer.queue_free()
	)
	hb.add_child(bc)

	# Botón CANCELAR Sci-Fi neutro/oscuro
	var bx = Button.new()
	bx.text = "CANCELAR"
	bx.custom_minimum_size = Vector2(130, 38)
	bx.add_theme_font_size_override("font_size", 10)
	var sb_bx = StyleBoxFlat.new()
	sb_bx.bg_color = Color(0.08, 0.12, 0.16, 0.7)
	sb_bx.border_width_left = 1; sb_bx.border_width_top = 1; sb_bx.border_width_right = 1; sb_bx.border_width_bottom = 1
	sb_bx.border_color = Color(0.3, 0.45, 0.6, 0.5)
	sb_bx.set_corner_radius_all(5)
	bx.add_theme_stylebox_override("normal", sb_bx)
	var sb_bxh = StyleBoxFlat.new()
	sb_bxh.bg_color = Color(0.14, 0.18, 0.24, 0.85)
	sb_bxh.border_width_left = 1; sb_bxh.border_width_top = 1; sb_bxh.border_width_right = 1; sb_bxh.border_width_bottom = 1
	sb_bxh.border_color = Color(0.5, 0.7, 0.9, 0.7)
	sb_bxh.set_corner_radius_all(5)
	bx.add_theme_stylebox_override("hover", sb_bxh)
	bx.add_theme_color_override("font_color", Color(0.8, 0.85, 0.9))
	bx.pressed.connect(func():
		canvas_layer.queue_free()
	)
	hb.add_child(bx)

var _ping_loop_seq: int = 0

func _start_ping_loop():
	_ping_loop_seq += 1
	var my_seq = _ping_loop_seq
	await get_tree().create_timer(1.0).timeout
	while network_connected and my_seq == _ping_loop_seq:
		ping_start_time = Time.get_ticks_msec()
		send_event("ping_custom", {})
		await get_tree().create_timer(3.0).timeout

func _sync_server_time(server_time_ms: int, latency_ms: int):
	ticks_at_sync = Time.get_ticks_msec()
	server_time_at_sync = server_time_ms + int(latency_ms / 2.0)
	time_synced = true
	# print("[NET-TIME] Sincronizado: server_time=", server_time_at_sync, " ticks=", ticks_at_sync)

func get_secure_server_time_ms() -> int:
	if not time_synced:
		# Fallback seguro: hora del sistema en UTC
		return int(Time.get_unix_time_from_system() * 1000)
	var elapsed = Time.get_ticks_msec() - ticks_at_sync
	return server_time_at_sync + elapsed

# ============================================================
# v400.0: REQUISITOS DE EQUIPAMIENTO (Delegado a RequirementsValidator.gd)
# El servidor es la fuente autoritativa; esto solo evita UI y da feedback.
# ============================================================
const _ReqValidator = preload("res://scripts/systems/RequirementsValidator.gd")

func check_equip_requirements(item_id: String = "", skill_name: String = "", ammo_type: String = "", ammo_tier: int = -1) -> Dictionary:
	return _ReqValidator.check_equip_requirements(server_config, completed_quests_cache, unlocks_cache, get_tree(), item_id, skill_name, ammo_type, ammo_tier)

func check_requirements_local(reqs: Array) -> Dictionary:
	return _ReqValidator.run_requirements_check(reqs, server_config, completed_quests_cache, unlocks_cache, get_tree())

func check_sphere_slot_requirements(sphere_slot: int) -> Dictionary:
	return _ReqValidator.check_sphere_slot_requirements(server_config, completed_quests_cache, unlocks_cache, get_tree(), sphere_slot)

func get_portal_seal_quest(source_zone: Variant, portal_label: String) -> String:
	return _ReqValidator.get_portal_seal_quest(server_config, completed_quests_cache, source_zone, portal_label)

func get_sector_seal_quest(dest_zone: Variant) -> String:
	return _ReqValidator.get_sector_seal_quest(server_config, completed_quests_cache, dest_zone)

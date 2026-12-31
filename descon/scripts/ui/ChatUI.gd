extends HUDWindow

# ChatUI.gd (Controlador de Comunicación Táctica v69.46)
# Ahora hereda de HUDWindow para tener Drag and Drop nativo.

@onready var chat_input = $Window/VBox/HBox/Input
@onready var chat_messages = $Window/VBox/Scroll/Messages
@onready var chat_scroll = $Window/VBox/Scroll
@onready var chat_window = $Window
@onready var chat_title = $Window/Title
@onready var channel_selector = null # Se inyecta dinámicamente v164.22

var active_channel = "region" # v164.21: Regional (Local) por defecto
var is_minimized = false
var original_height = 0.0
var _whisper_chime_stream: AudioStreamWAV = null
var _last_whisper_alert_ms: int = 0
var _has_unread_whisper: bool = false
var _whisper_pulse_tween: Tween = null
var _last_whisper_target: String = ""
var _recent_whisper_targets: Array[String] = []

func _ready():
	super._ready() # Iniciar lógica de ventana (cargar posición)
	add_to_group("chat_ui")
	# v164.46: Señal para que el resto de la HUD sepa que cambiamos visibilidad
	visibility_changed.connect(_on_visibility_changed)
	# Conexión Segura
	if NetworkManager:
		if not NetworkManager.chat_received.is_connected(_on_chat_received):
			NetworkManager.chat_received.connect(_on_chat_received)
		if NetworkManager.has_signal("config_updated") and not NetworkManager.config_updated.is_connected(_on_config_updated):
			NetworkManager.config_updated.connect(_on_config_updated)
	
	if chat_window:
		var forged = preload("res://scripts/ui/ForgedUIStyle.gd")
		chat_window.theme = forged.get_theme()
		var empty_sb = StyleBoxEmpty.new()
		chat_window.add_theme_stylebox_override("panel", empty_sb)
	if chat_input:
		chat_input.flat = false
		if not chat_input.text_submitted.is_connected(_send_msg):
			chat_input.text_submitted.connect(_send_msg)
		chat_input.max_length = _get_max_chat_length()
	
	if chat_title:
		chat_title.text = "" # Titulo Eliminado v164.51
		# v164.49: Botón de Minimizar ELIMINADO para paridad minimalista.
		# Se gestiona todo desde los iconos del Footer.
		
	# v164.22: Inyección Táctica del Selector (si no existe en el .tscn)
	if not channel_selector and $Window/VBox/HBox:
		channel_selector = OptionButton.new()
		channel_selector.name = "ChannelSelect"
		channel_selector.flat = false
		channel_selector.add_theme_font_size_override("font_size", 13)
		$Window/VBox/HBox.add_child(channel_selector)
		$Window/VBox/HBox.move_child(channel_selector, 0) # Poner antes del input
		
	if channel_selector:
		channel_selector.clear()
		channel_selector.add_item("LOCAL", 0); channel_selector.set_item_metadata(0, "region")
		channel_selector.add_item("GLOBAL", 1); channel_selector.set_item_metadata(1, "global")
		channel_selector.add_item("EQUIPO", 2); channel_selector.set_item_metadata(2, "team")
		channel_selector.add_item("CLAN", 3); channel_selector.set_item_metadata(3, "clan")
		channel_selector.selected = 0 # Local por defecto
		if not channel_selector.item_selected.is_connected(_on_channel_selected):
			channel_selector.item_selected.connect(_on_channel_selected)

func toggle_minimize():
	# v164.48: PARIDAD TOTAL HUD (Ocultar y avisar al MainHUD)
	visible = false
	is_minimized = true
	minimized.emit("Chat") # "Chat" es el ID que usa MainHUD.gd

func _on_visibility_changed():
	if visible:
		_clear_unread_whisper_indicator()

func _input(ev):
	super._input(ev) # v165.41: Mantener Drag and Drop funcionando
	
	# v269.150: No abrir el chat si estamos editando el layout
	var hud = get_tree().get_first_node_in_group("hud")
	if hud and hud.get("is_editing_layout"): return
	
	if ev.is_action_pressed("chat_toggle"):
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner != null and focus_owner != chat_input and (focus_owner is LineEdit or focus_owner is TextEdit):
			return

		if chat_input:
			if not visible or is_minimized:
				visible = true
				is_minimized = false
				if hud:
					if hud.has_method("_update_icon_state"):
						hud._update_icon_state("ChatUI", true)
					if hud.has_method("_persist_hud_visibility"):
						hud._persist_hud_visibility()
					var cb = hud.get("control_bar")
					if is_instance_valid(cb) and "ui_list_checks" in cb and cb.ui_list_checks.has("ChatUI"):
						var chat_cb = cb.ui_list_checks["ChatUI"]
						if is_instance_valid(chat_cb):
							chat_cb.set_pressed_no_signal(true)
				chat_input.grab_focus()
				chat_input.call_deferred("grab_focus")
				get_viewport().set_input_as_handled()
			elif not chat_input.has_focus():
				chat_input.grab_focus()
				get_viewport().set_input_as_handled()
			else:
				if chat_input.text.strip_edges() == "":
					chat_input.release_focus()
					get_viewport().set_input_as_handled()

func _send_msg(msg_text: String):
	if msg_text.strip_edges() != "":
		var filtered_text: String = msg_text
		var send_channel: String = active_channel
		var lower_text: String = filtered_text.to_lower()
		
		# Prefijos puntuales: envían SOLO este mensaje al canal indicado sin cambiar el canal seleccionado
		if lower_text.begins_with("/g "):
			send_channel = "global"
			filtered_text = filtered_text.substr(3)
		elif lower_text.begins_with("/l "):
			send_channel = "region"
			filtered_text = filtered_text.substr(3)
		elif lower_text.begins_with("/p ") or lower_text.begins_with("/t "):
			send_channel = "team"
			filtered_text = filtered_text.substr(3)
		elif lower_text.begins_with("/c "):
			send_channel = "clan"
			filtered_text = filtered_text.substr(3)
		elif lower_text.begins_with("/w "):
			send_channel = "whisper"
			filtered_text = filtered_text.substr(3)
		elif lower_text.begins_with("/r "):
			var reply_body: String = filtered_text.substr(3)
			if _last_whisper_target == "":
				add_system_message("No hay ningún susurro reciente al cual responder. Usa /w <Jugador> <mensaje>.")
				chat_input.text = ""
				chat_input.release_focus()
				return
			send_channel = "whisper"
			filtered_text = _last_whisper_target + " " + reply_body
		elif send_channel.begins_with("whisper:"):
			var fixed_target: String = send_channel.substr(8)
			send_channel = "whisper"
			filtered_text = fixed_target + " " + filtered_text
			
		if filtered_text.strip_edges() != "" and NetworkManager:
			var max_len: int = _get_max_chat_length()
			var out_msg: String = filtered_text if send_channel == "whisper" else filtered_text.substr(0, max_len)
			NetworkManager.send_event("chatMessage", {
				"msg": out_msg,
				"channel": send_channel
			})
			chat_input.text = ""
	
	if chat_input:
		chat_input.release_focus()

func _get_max_chat_length() -> int:
	var max_len: int = 70
	if GameConstants and GameConstants.FULL_CONFIG is Dictionary and GameConstants.FULL_CONFIG.has("chatConfig"):
		var cc = GameConstants.FULL_CONFIG["chatConfig"]
		if cc is Dictionary and cc.has("maxMessageLength"):
			max_len = int(cc.get("maxMessageLength", 70))
	return clampi(max_len, 10, 500)

func _on_config_updated(_cfg):
	if chat_input:
		chat_input.max_length = _get_max_chat_length()

func _on_chat_received(msg_data: Dictionary):
	var sender = str(msg_data.get("sender", msg_data.get("user", "System")))
	var content = str(msg_data.get("msg", msg_data.get("text", "")))
	var channel_type = str(msg_data.get("channel", "global"))
	
	var label_msg = RichTextLabel.new()
	label_msg.bbcode_enabled = true
	label_msg.meta_underlined = false
	label_msg.mouse_filter = Control.MOUSE_FILTER_PASS
	label_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label_msg.fit_content = true
	label_msg.add_theme_font_size_override("normal_font_size", 11)
	label_msg.meta_clicked.connect(_on_chat_meta_clicked)
	
	var tag_color = "#ffffff"
	var tag_text = "[GLOBAL]"
	
	match channel_type:
		"global": 
			tag_color = "#ff9f43"; tag_text = "[GLOBAL]"
		"region": 
			tag_color = "#b0bac5"; tag_text = "[LOCAL]"
		"team": 
			tag_color = "#00ffff"; tag_text = "[EQUIPO]"
		"clan":
			tag_color = "#00ff00"; tag_text = "[CLAN]"
		"whisper":
			tag_color = "#c084fc"; tag_text = "[SUSURRO]"
		"admin": 
			tag_color = "#bc13fe"; tag_text = "[ADMIN]"
	
	var final_content = content.replace("(Sin compañeros activos)", "[color=#888888](Sin compañeros activos)[/color]")
	if sender == "SYSTEM":
		label_msg.text = "[outline_size=1][outline_color=black][color=#ff4444][SISTEMA][/color] " + final_content + "[/outline_color][/outline_size]"
	elif channel_type == "whisper":
		var w_dir = str(msg_data.get("whisperDirection", "in"))
		var w_prefix = "Para " + sender if w_dir == "out" else "De " + sender
		_register_whisper_contact(sender, false)
		label_msg.text = "[outline_size=1][outline_color=black][url=whisper:" + sender + "][color=#c084fc][" + w_prefix + "]:[/color][/url] [color=#e9d5ff]" + final_content + "[/color][/outline_color][/outline_size]"
		if w_dir == "in":
			_notify_incoming_whisper(sender, content)
	else:
		label_msg.text = "[outline_size=1][outline_color=black][url=whisper:" + sender + "][color=" + tag_color + "]" + tag_text + " " + sender + ":[/color][/url] " + final_content + "[/outline_color][/outline_size]"
	
	var sid = str(msg_data.get("senderId", "")); 
	_render_message(label_msg, sid, content, sender)

func _register_whisper_contact(target_name: String, select_it: bool = false):
	var clean: String = target_name.strip_edges()
	if clean == "" or clean == "SYSTEM":
		return
	_last_whisper_target = clean
	var updated: Array[String] = [clean]
	for existing in _recent_whisper_targets:
		if existing.to_lower() != clean.to_lower():
			updated.append(existing)
		if updated.size() >= 3:
			break
	_recent_whisper_targets = updated
	_rebuild_whisper_selector_items("whisper:" + clean if select_it else active_channel)

func _rebuild_whisper_selector_items(target_metadata: String):
	if not is_instance_valid(channel_selector):
		return
	while channel_selector.item_count > 4:
		channel_selector.remove_item(channel_selector.item_count - 1)
	var idx: int = 4
	for contact in _recent_whisper_targets:
		channel_selector.add_item("MP: " + contact, idx)
		channel_selector.set_item_metadata(idx, "whisper:" + contact)
		idx += 1
	var selected_idx: int = 0
	for i in range(channel_selector.item_count):
		if str(channel_selector.get_item_metadata(i)) == target_metadata:
			selected_idx = i
			break
	channel_selector.selected = selected_idx
	active_channel = str(channel_selector.get_item_metadata(selected_idx))

func _on_chat_meta_clicked(meta):
	var meta_str: String = str(meta)
	if meta_str.begins_with("whisper:"):
		var target_name: String = meta_str.substr(8)
		_register_whisper_contact(target_name, true)
		if not visible or is_minimized:
			visible = true
			is_minimized = false
			_clear_unread_whisper_indicator()
		if is_instance_valid(chat_input):
			chat_input.grab_focus()

func _notify_incoming_whisper(sender_name: String, whisper_text: String):
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_whisper_alert_ms >= 1500:
		_last_whisper_alert_ms = now_ms
		_play_whisper_chime()

	var is_chat_focused: bool = visible and not is_minimized and is_instance_valid(chat_input) and chat_input.has_focus()
	if is_instance_valid(chat_window) and visible and not is_minimized:
		var flash_tw: Tween = create_tween()
		chat_window.modulate = Color(1.22, 0.92, 1.38, 1.0)
		flash_tw.tween_property(chat_window, "modulate", Color.WHITE, 0.45)

	var hud = get_tree().get_first_node_in_group("hud")
	if not is_chat_focused and is_instance_valid(hud) and hud.has_method("notify"):
		var preview: String = whisper_text.strip_edges()
		if preview.length() > 32:
			preview = preview.substr(0, 29) + "..."
		hud.notify("💬 Susurro de " + sender_name + ": " + preview, "whisper")

	if not visible or is_minimized:
		_has_unread_whisper = true
		_start_unread_whisper_indicator()

func _start_unread_whisper_indicator():
	var hud = get_tree().get_first_node_in_group("hud")
	if not is_instance_valid(hud): return
	var cb = hud.get("control_bar")
	if not is_instance_valid(cb) or not ("ui_list_btn" in cb): return
	var btn = cb.ui_list_btn
	if not is_instance_valid(btn): return
	if is_instance_valid(_whisper_pulse_tween):
		_whisper_pulse_tween.kill()
	_whisper_pulse_tween = create_tween().set_loops()
	_whisper_pulse_tween.tween_property(btn, "modulate", Color(0.85, 0.55, 1.0, 1.0), 0.65)
	_whisper_pulse_tween.tween_property(btn, "modulate", Color.WHITE, 0.65)

func _clear_unread_whisper_indicator():
	_has_unread_whisper = false
	if is_instance_valid(_whisper_pulse_tween):
		_whisper_pulse_tween.kill()
		_whisper_pulse_tween = null
	var hud = get_tree().get_first_node_in_group("hud")
	if is_instance_valid(hud):
		var cb = hud.get("control_bar")
		if is_instance_valid(cb) and "ui_list_btn" in cb and is_instance_valid(cb.ui_list_btn):
			cb.ui_list_btn.modulate = Color.WHITE

func _play_whisper_chime():
	if not AudioManager or not AudioManager.has_method("play_sfx"):
		return
	if SettingsManager and SettingsManager.has_method("is_audio_category_muted") and SettingsManager.is_audio_category_muted("events"):
		return
	if _whisper_chime_stream == null:
		_whisper_chime_stream = _build_whisper_chime_stream()
	if _whisper_chime_stream != null:
		AudioManager.play_sfx(_whisper_chime_stream, -8.0, "Events")

func _build_whisper_chime_stream() -> AudioStreamWAV:
	var mix_rate: int = 22050
	var dur: float = 0.22
	var total_samples: int = int(mix_rate * dur)
	var half_samples: int = total_samples >> 1
	var pcm := PackedByteArray()
	pcm.resize(total_samples * 2)

	for i in range(total_samples):
		var is_second: bool = i >= half_samples
		var local_i: int = (i - half_samples) if is_second else i
		var local_len: int = (total_samples - half_samples) if is_second else half_samples
		var t_local: float = float(local_i) / float(mix_rate)
		var env_in: float = clampf(t_local / 0.012, 0.0, 1.0)
		var env_out: float = pow(clampf(1.0 - float(local_i) / float(local_len), 0.0, 1.0), 1.6)
		var freq: float = 1046.5 if is_second else 784.0
		var sample_f: float = sin(TAU * freq * t_local) * env_in * env_out * 0.32
		var sample_i: int = clampi(int(round(sample_f * 32767.0)), -32768, 32767)
		pcm.encode_s16(i * 2, sample_i)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = pcm
	return wav

func _render_message(msg_node, sid: String = "", content: String = "", sender: String = ""):
	if chat_messages:
		chat_messages.add_child(msg_node)
		if chat_messages.get_child_count() > 30:
			chat_messages.get_child(0).queue_free()
		
		msg_node.modulate.a = 0
		var tw = create_tween()
		tw.tween_property(msg_node, "modulate:a", 1.0, 0.2)
		
		if sid != "" and content != "":
			var clean_txt = content.replace("(Sin compañeros activos)", "").strip_edges()
			if clean_txt != "":
				_route_bubble(sid, clean_txt, sender)
		
		await get_tree().process_frame
		if chat_scroll:
			var max_v = chat_scroll.get_v_scroll_bar().max_value
			chat_scroll.set_deferred("scroll_vertical", int(max_v))

func _route_bubble(sid: String, txt: String, sender: String):
	var world = get_tree().get_first_node_in_group("world_node")
	if world and world.has_method("route_chat_bubble"):
		world.route_chat_bubble({
			"senderId": sid,
			"msg": txt,
			"sender": sender
		})

func _on_channel_selected(index: int):
	if channel_selector:
		active_channel = channel_selector.get_item_metadata(index)

func is_typing() -> bool:
	return chat_input and chat_input.has_focus()

func release_chat_focus():
	if chat_input: chat_input.release_focus()

func add_system_message(msg: String):
	var label_msg = RichTextLabel.new()
	label_msg.bbcode_enabled = true
	label_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label_msg.fit_content = true
	label_msg.add_theme_font_size_override("normal_font_size", 10)
	label_msg.text = "[outline_size=1][outline_color=black][color=#ff4444][SISTEMA][/color] " + msg + "[/outline_color][/outline_size]"
	_render_message(label_msg)

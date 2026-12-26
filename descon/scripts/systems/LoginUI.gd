extends Control

# LoginUI.gd (v141.70 - RECONSTRUCTED)
# Pantalla de inicio con persistencia de usuario y corrección de señales.

@onready var user_input = get_node_or_null("Panel/VBoxContainer/UserLine")
@onready var pass_input = get_node_or_null("Panel/VBoxContainer/PassLine")
@onready var remember_check = get_node_or_null("Panel/VBoxContainer/RememberContainer/RememberCheck") if get_node_or_null("Panel/VBoxContainer/RememberContainer/RememberCheck") else find_child("RememberCheck", true, false)
@onready var status_lbl = get_node_or_null("Panel/VBoxContainer/ErrorLabel")
@onready var login_btn = get_node_or_null("Panel/VBoxContainer/HBoxContainer/LoginBtn")
@onready var register_btn = get_node_or_null("Panel/VBoxContainer/HBoxContainer/RegisterBtn")
@onready var config_btn = get_node_or_null("Panel/VBoxContainer/ConfigBtn")

const CONFIG_PATH = "user://descon_config.cfg"
const SettingsUIScript = preload("res://scripts/systems/SettingsUI.gd")

var _settings_layer: CanvasLayer = null
var _settings_ui: Control = null

func _ready():
	visible = true
	_load_saved_user()
	
	# v187.01: Lógica de Auto-Login y Posicionamiento para Debugging
	_handle_debug_args()
	
	# Conexión manual de señales de botones
	if login_btn and not login_btn.pressed.is_connected(_on_login_btn_pressed):
		login_btn.pressed.connect(_on_login_btn_pressed)
	if register_btn and not register_btn.pressed.is_connected(_on_register_btn_pressed):
		register_btn.pressed.connect(_on_register_btn_pressed)
	if config_btn and not config_btn.pressed.is_connected(_on_config_btn_pressed):
		config_btn.pressed.connect(_on_config_btn_pressed)
	
	_setup_ui_polish()
	
	if NetworkManager:
		# Conectar solo a login_success (evita doble ejecución en el mismo frame junto con auth_success)
		if not NetworkManager.login_success.is_connected(_on_auth_success):
			NetworkManager.login_success.connect(_on_auth_success)
		if not NetworkManager.auth_error.is_connected(_on_login_auth_error):
			NetworkManager.auth_error.connect(_on_login_auth_error)
		if not NetworkManager.connection_lost.is_connected(_on_connection_lost):
			NetworkManager.connection_lost.connect(_on_connection_lost)
		
		# v146.0: Capturar error de socket inicial (Si el server no responde)
		if NetworkManager.has_signal("connection_failed"):
			NetworkManager.connection_failed.connect(_on_login_connection_failed)

	# v214.200: FIX TÁCTIL PARA TABLETS + ENTER
	if user_input: 
		user_input.gui_input.connect(_on_input_gui_input.bind(user_input))
		if not user_input.text_submitted.is_connected(_on_submit_login):
			user_input.text_submitted.connect(_on_submit_login)
		
	if pass_input: 
		pass_input.gui_input.connect(_on_input_gui_input.bind(pass_input))
		if not pass_input.text_submitted.is_connected(_on_submit_login):
			pass_input.text_submitted.connect(_on_submit_login)

func _input(event):
	if is_instance_valid(_settings_ui) and _settings_ui.visible:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_settings_ui.close()
			get_viewport().set_input_as_handled()
		return
	# Soporte universal para Enter (Failsafe)
	if event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER):
		if (user_input and user_input.has_focus()) or (pass_input and pass_input.has_focus()):
			_on_login_btn_pressed()
			get_viewport().set_input_as_handled()

func _on_config_btn_pressed():
	if not is_instance_valid(_settings_layer):
		_settings_layer = CanvasLayer.new()
		_settings_layer.name = "LoginSettingsLayer"
		_settings_layer.layer = 100
		get_tree().root.add_child(_settings_layer)
	if not is_instance_valid(_settings_ui):
		_settings_ui = SettingsUIScript.new()
		_settings_ui.name = "LoginSettingsUI"
		_settings_layer.add_child(_settings_ui)
	_settings_layer.visible = true
	_settings_ui.open(2) # Abre directo en la pestaña GRÁFICOS (al lado de SONIDO)

func _on_submit_login(_text):
	_on_login_btn_pressed()

func _on_input_gui_input(event: InputEvent, node: LineEdit):
	if event is InputEventMouseButton and event.pressed:
		node.grab_focus()
		if OS.has_feature("mobile"): 
			DisplayServer.virtual_keyboard_show(node.text)

func _on_connection_lost():
	_on_auth_fail("CONEXIÓN TERMINADA.")

func _handle_debug_args():
	var args = OS.get_cmdline_args()
	var d_user = ""
	var d_pass = ""
	var d_pos = ""
	var d_size = ""
	for i in range(args.size()):
		var arg = args[i]
		if arg == "--user" and i + 1 < args.size(): d_user = args[i+1]
		elif arg == "--pass" and i + 1 < args.size(): d_pass = args[i+1]
		elif arg == "--win_pos" and i + 1 < args.size(): d_pos = args[i+1]
		elif arg == "--win_size" and i + 1 < args.size(): d_size = args[i+1]

	if d_pos != "" or d_size != "":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)

	if d_pos != "":
		var p = d_pos.split(",")
		if p.size() == 2:
			DisplayServer.window_set_position(Vector2i(int(p[0]), int(p[1])))
	
	if d_size != "":
		var s = d_size.split(",")
		if s.size() == 2:
			DisplayServer.window_set_size(Vector2i(int(s[0]), int(s[1])))

	if d_user != "" and d_pass != "":
		if not NetworkManager.was_manual_logout:
			if user_input: user_input.text = d_user
			if pass_input: pass_input.text = d_pass
			get_tree().process_frame.connect(_on_login_btn_pressed, CONNECT_ONE_SHOT)
		else:
			NetworkManager.was_manual_logout = false

func _on_login_btn_pressed():
	if not user_input or not pass_input: return
	var u = user_input.text.strip_edges()
	var p = pass_input.text.strip_edges()
	if u == "" or p == "":
		_show_status("Ingresa usuario y contraseña", Color.YELLOW)
		return
	_show_status("Conectando...", Color.CYAN)
	_save_user_state()

	# Configuración de Conexión Inteligente (v145.0)
	var is_local = OS.has_feature("editor") or "--local" in OS.get_cmdline_args()
	var target_ip = "127.0.0.1" if is_local else "138.2.241.76"
	var target_port = 3333

	NetworkManager.connect_to_server(target_ip, target_port, u, p)

func _on_register_btn_pressed():
	if not user_input or not pass_input: return
	var u = user_input.text.strip_edges()
	var p = pass_input.text.strip_edges()
	if u == "" or p == "":
		_show_status("Ingresa usuario y contraseña para registrar", Color.YELLOW)
		return
	_show_status("Registrando identidad...", Color.CYAN)
	
	# v244.11: Configuración de Conexión para Registro
	var is_local = OS.has_feature("editor") or "--local" in OS.get_cmdline_args()
	var target_ip = "127.0.0.1" if is_local else "138.2.241.76"
	var target_port = 3333

	NetworkManager.connect_to_server(target_ip, target_port, u, p, true)

func _on_auth_success(_data):
	if is_instance_valid(_settings_ui) and _settings_ui.visible:
		_settings_ui.close()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_show_status("Bienvenido!", Color.GREEN)
	var bg = get_node_or_null("FondoNegro")
	if bg: bg.visible = false
	create_tween().tween_property(self, "modulate:a", 0.0, 0.5)
	await get_tree().create_timer(0.6).timeout
	visible = false

func _on_auth_fail(msg):
	visible = true
	modulate.a = 1.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	show()
	var bg = get_node_or_null("FondoNegro")
	if bg:
		bg.visible = false
	
	var vfx = get_node_or_null("/root/VFXSystem")
	if vfx and vfx.has_method("start_login_cinematic"):
		vfx.start_login_cinematic()
		
	_show_status("SESIÓN CERRADA: " + str(msg), Color.RED)

func _show_status(txt, col):
	if status_lbl:
		status_lbl.text = txt; status_lbl.modulate = col

func _save_user_state():
	var config = ConfigFile.new()
	if remember_check and remember_check.button_pressed:
		config.set_value("auth", "user", user_input.text)
		config.set_value("auth", "pass", pass_input.text)
		config.set_value("auth", "remember", true)
	else:
		config.set_value("auth", "remember", false)
	config.save(CONFIG_PATH)

func _load_saved_user():
	var config = ConfigFile.new()
	if config.load(CONFIG_PATH) == OK:
		if config.get_value("auth", "remember", false):
			if user_input: user_input.text = config.get_value("auth", "user", "")
			if pass_input: pass_input.text = config.get_value("auth", "pass", "")
			if remember_check: remember_check.button_pressed = true

func _setup_ui_polish():
	var panel = get_node_or_null("Panel")
	if panel:
		panel.pivot_offset = panel.size * 0.5
		# Entrada suave con ligero slide desde la izquierda
		panel.position.x -= 30.0
		var tw_in = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_in.tween_property(panel, "position:x", panel.position.x + 30.0, 0.45)
	
	# Micro-interacción reactiva en botones (escala suave al hover)
	for btn in [login_btn, register_btn, config_btn]:
		if btn:
			btn.pivot_offset = btn.custom_minimum_size * 0.5
			btn.mouse_entered.connect(func():
				var tw = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				tw.tween_property(btn, "scale", Vector2(1.04, 1.04), 0.12)
			)
			btn.mouse_exited.connect(func():
				var tw = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				tw.tween_property(btn, "scale", Vector2.ONE, 0.12)
			)
			
	# Click en el texto "MANTENER SESION" también conmuta el check
	var rem_lbl = get_node_or_null("Panel/VBoxContainer/RememberContainer/RememberLabel")
	if rem_lbl and remember_check:
		rem_lbl.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				remember_check.button_pressed = !remember_check.button_pressed
		)
			
	# Respiración sutil holográfica del título "Descon"
	var title_lbl = get_node_or_null("Panel/VBoxContainer/Title")
	if not title_lbl:
		title_lbl = find_child("Title", true, false)
	if title_lbl:
		var tw_glow = create_tween().set_loops()
		tw_glow.tween_property(title_lbl, "modulate", Color(1.15, 1.15, 1.25, 1.0), 1.8).set_trans(Tween.TRANS_SINE)
		tw_glow.tween_property(title_lbl, "modulate", Color(0.9, 0.95, 1.0, 0.92), 1.8).set_trans(Tween.TRANS_SINE)

func _on_login_auth_error(msg) -> void:
	_show_status("ERROR: " + str(msg), Color.RED)

func _on_login_connection_failed() -> void:
	_show_status("SERVIDOR NO RESPONDE", Color.ORANGE)

func _exit_tree() -> void:
	if NetworkManager:
		if NetworkManager.auth_success.is_connected(_on_auth_success):
			NetworkManager.auth_success.disconnect(_on_auth_success)
		if NetworkManager.auth_error.is_connected(_on_login_auth_error):
			NetworkManager.auth_error.disconnect(_on_login_auth_error)
		if NetworkManager.login_success.is_connected(_on_auth_success):
			NetworkManager.login_success.disconnect(_on_auth_success)
		if NetworkManager.connection_lost.is_connected(_on_connection_lost):
			NetworkManager.connection_lost.disconnect(_on_connection_lost)
		if NetworkManager.has_signal("connection_failed") and NetworkManager.connection_failed.is_connected(_on_login_connection_failed):
			NetworkManager.connection_failed.disconnect(_on_login_connection_failed)

extends Node

# ==============================================================================
# UIWindowManager.gd - Gestor Central de Apilamiento (Z-Order) y Cierre LIFO
# ==============================================================================
# - Mantiene una pila única de ventanas abiertas en estricto orden de apertura.
# - Asigna a cada ventana su propio CanvasLayer con capa incremental (100..179),
#   garantizando que el orden visual, los clics (botón X, drag, contenido) y el
#   orden de cierre con ESC coincidan al 100%.
# - Al hacer clic en una ventana abierta que está detrás, la sube al frente
#   antes del despacho GUI sin consumir el evento.
# - Gestiona una pila superior de modales (190+) que siempre se dibujan por
#   encima de las ventanas y se cierran primero con ESC.
# ==============================================================================

const BASE_WINDOW_LAYER: int = 100
const MAX_WINDOW_LAYER: int = 179
const MODAL_BASE_LAYER: int = 190

# Cada entrada: { "node": Node, "layer": CanvasLayer, "close_cb": Callable, "esc_cb": Callable, "hit_node": Node }
var _stack: Array[Dictionary] = []

# Modales de confirmación/alerta/detalle que van siempre encima de las ventanas
# Cada entrada: { "node": Node, "close_cb": Callable }
var _modals: Array[Dictionary] = []

# Bandera activa solo durante el reparent inicial hacia su CanvasLayer dedicado
# para evitar que _exit_tree() desconecte señales de red al mover la ventana.
var is_reparenting: bool = false


func _ready() -> void:
	set_process_input(true)
	set_process_unhandled_input(true)


# ==============================================================================
# REGISTRO DE VENTANAS EN LA PILA
# ==============================================================================
func register_open(win: Node, close_cb: Callable = Callable(), esc_cb: Callable = Callable(), hit_node: Node = null) -> void:
	if not is_instance_valid(win):
		return

	var win_layer := _ensure_window_layer(win)
	if not is_instance_valid(win_layer):
		return

	if not close_cb.is_valid():
		close_cb = _build_default_close_cb(win)

	# Eliminar si ya estaba en la pila para reinsertarla en el tope
	_remove_from_stack(win)

	_stack.append({
		"node": win,
		"layer": win_layer,
		"close_cb": close_cb,
		"esc_cb": esc_cb,
		"hit_node": hit_node
	})

	if not win.tree_exited.is_connected(_on_tracked_window_exited.bind(win)):
		win.tree_exited.connect(_on_tracked_window_exited.bind(win), CONNECT_ONE_SHOT)

	if win_layer != win and not win_layer.visible:
		win_layer.visible = true

	_restack()


func register_close(win: Node) -> void:
	if not is_instance_valid(win):
		_prune()
		_restack()
		return
	if _remove_from_stack(win):
		_restack()


func bring_to_front(win: Node) -> void:
	if not is_instance_valid(win):
		return
	_prune()
	var idx := _find_stack_index(win)
	if idx == -1:
		return
	if idx == _stack.size() - 1:
		return
	var entry: Dictionary = _stack[idx]
	_stack.remove_at(idx)
	_stack.append(entry)
	_restack()


func is_top(win: Node) -> bool:
	_prune_modals()
	if not _modals.is_empty():
		return false
	_prune()
	if _stack.is_empty():
		return false
	return _stack.back()["node"] == win


func is_window_at_point(win: Node, point: Vector2) -> bool:
	_prune_modals()
	if not _modals.is_empty():
		return false
	_prune()
	for i in range(_stack.size() - 1, -1, -1):
		var entry: Dictionary = _stack[i]
		var rect := _get_entry_hit_rect(entry)
		if rect.size.x > 0.0 and rect.size.y > 0.0 and rect.has_point(point):
			return entry["node"] == win
	return false


func is_point_over_any_window(point: Vector2) -> bool:
	_prune_modals()
	if not _modals.is_empty():
		return true
	_prune()
	for i in range(_stack.size() - 1, -1, -1):
		var rect := _get_entry_hit_rect(_stack[i])
		if rect.size.x > 0.0 and rect.size.y > 0.0 and rect.has_point(point):
			return true
	return false


func has_open_windows() -> bool:
	_prune()
	return not _stack.is_empty()


func has_open_modals() -> bool:
	_prune_modals()
	return not _modals.is_empty()


func get_top_layer() -> int:
	_prune()
	if _stack.is_empty():
		return BASE_WINDOW_LAYER
	var top_layer: CanvasLayer = _stack.back()["layer"]
	return top_layer.layer if is_instance_valid(top_layer) else BASE_WINDOW_LAYER


func get_modal_layer() -> int:
	_prune_modals()
	_prune()
	return maxi(MODAL_BASE_LAYER, get_top_layer() + 10) + _modals.size()


# ==============================================================================
# REGISTRO DE MODALES SUPERIORES (CONFIRMACIÓN / ALERTA / DETALLE)
# ==============================================================================
func register_modal(modal_node: Node, close_cb: Callable = Callable()) -> void:
	if not is_instance_valid(modal_node):
		return
	unregister_modal(modal_node)
	var target_layer := get_modal_layer()
	if modal_node is CanvasLayer:
		modal_node.layer = target_layer
	elif modal_node.get_parent() is CanvasLayer:
		modal_node.get_parent().layer = target_layer
	_modals.append({
		"node": modal_node,
		"close_cb": close_cb
	})
	if not modal_node.tree_exited.is_connected(_on_tracked_modal_exited.bind(modal_node)):
		modal_node.tree_exited.connect(_on_tracked_modal_exited.bind(modal_node), CONNECT_ONE_SHOT)


func unregister_modal(modal_node: Node) -> void:
	for i in range(_modals.size() - 1, -1, -1):
		if _modals[i]["node"] == modal_node or not is_instance_valid(_modals[i]["node"]):
			_modals.remove_at(i)


# ==============================================================================
# CIERRE ORDENADO POR ESCAPE (LIFO) Y LIMPIEZA GLOBAL
# ==============================================================================
func try_handle_escape() -> bool:
	# 1. Cerrar primero cualquier modal superior (confirmación, alerta, detalle)
	_prune_modals()
	while not _modals.is_empty():
		var m_entry: Dictionary = _modals.pop_back()
		var m_node: Node = m_entry["node"]
		var m_cb: Callable = m_entry["close_cb"]
		if not is_instance_valid(m_node):
			continue
		if m_cb.is_valid():
			m_cb.call()
		elif is_instance_valid(m_node):
			m_node.queue_free()
		return true

	# 2. Si no hay ventanas en la pila, dejar que el HUD procese ESC (target / EscMenu)
	_prune()
	if _stack.is_empty():
		return false

	var top_entry: Dictionary = _stack.back()
	var top_win: Node = top_entry["node"]
	if not is_instance_valid(top_win):
		_stack.pop_back()
		_restack()
		return try_handle_escape()

	# 3. Permitir que la ventana del tope cierre primero sub-estados (tooltips, modales internos, etc.)
	var esc_cb: Callable = top_entry["esc_cb"]
	if esc_cb.is_valid():
		if bool(esc_cb.call()):
			return true

	# 4. Cerrar la ventana del tope
	var close_cb: Callable = top_entry["close_cb"]
	if close_cb.is_valid():
		close_cb.call()
	else:
		_default_close(top_win)

	# Asegurar remoción aunque el close_cb no haya llamado register_close
	if not is_instance_valid(top_win) or not _is_window_open(top_win):
		register_close(top_win)
	return true


func close_all() -> void:
	# Cerrar modales
	var modals_copy := _modals.duplicate()
	_modals.clear()
	for i in range(modals_copy.size() - 1, -1, -1):
		var m_entry: Dictionary = modals_copy[i]
		var m_node: Node = m_entry["node"]
		var m_cb: Callable = m_entry["close_cb"]
		if is_instance_valid(m_node):
			if m_cb.is_valid():
				m_cb.call()
			else:
				m_node.queue_free()

	# Cerrar ventanas de arriba hacia abajo
	var stack_copy := _stack.duplicate()
	_stack.clear()
	for i in range(stack_copy.size() - 1, -1, -1):
		var entry: Dictionary = stack_copy[i]
		var win: Node = entry["node"]
		if not is_instance_valid(win):
			continue
		var cb: Callable = entry["close_cb"]
		if cb.is_valid():
			cb.call()
		else:
			_default_close(win)


# ==============================================================================
# AUTO-FOCO AL HACER CLIC EN UNA VENTANA ABIERTA DETRÁS
# ==============================================================================
func _input(event: InputEvent) -> void:
	var is_press := false
	var press_pos := Vector2.ZERO
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		is_press = true
		press_pos = event.position
	elif event is InputEventScreenTouch and event.pressed:
		is_press = true
		press_pos = event.position

	if not is_press:
		return

	_prune_modals()
	if not _modals.is_empty():
		return

	_prune()
	if _stack.size() <= 1:
		return

	# Recorrer de arriba hacia abajo para detectar la ventana visible más alta bajo el cursor
	for i in range(_stack.size() - 1, -1, -1):
		var entry: Dictionary = _stack[i]
		var rect := _get_entry_hit_rect(entry)
		if rect.size.x > 0.0 and rect.size.y > 0.0 and rect.has_point(press_pos):
			if i != _stack.size() - 1:
				bring_to_front(entry["node"])
			break


func _unhandled_input(event: InputEvent) -> void:
	# Red de seguridad para escenas sin MainHUD (p. ej. LoginScene con SettingsUI)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if try_handle_escape():
			get_viewport().set_input_as_handled()


# ==============================================================================
# GESTIÓN INTERNA DE CANVASLAYERS Y UTILIDADES
# ==============================================================================
func _ensure_window_layer(win: Node) -> CanvasLayer:
	if win is CanvasLayer:
		return win

	var parent := win.get_parent()
	if parent is CanvasLayer and parent.name != "HUD":
		return parent

	if not is_instance_valid(parent):
		return null

	var host_layer := CanvasLayer.new()
	host_layer.name = win.name + "_WinLayer"
	host_layer.layer = BASE_WINDOW_LAYER
	host_layer.set_meta("managed_window_layer", true)

	# Si la ventana vivía dentro de MainHUD, colocar su CanvasLayer en HUD (padre de MainHUD)
	# para evitar conflictos con nodos top_level o visibilidad del Control MainHUD.
	var target_parent: Node = parent
	if parent is Control and parent.name == "MainHUD" and is_instance_valid(parent.get_parent()):
		target_parent = parent.get_parent()

	target_parent.add_child(host_layer)

	var was_full_rect := false
	if win is Control:
		was_full_rect = (
			is_equal_approx(win.anchor_left, 0.0)
			and is_equal_approx(win.anchor_top, 0.0)
			and is_equal_approx(win.anchor_right, 1.0)
			and is_equal_approx(win.anchor_bottom, 1.0)
		)
		win.top_level = false
		win.z_index = 0

	is_reparenting = true
	win.reparent(host_layer, false)
	is_reparenting = false

	if win is Control and was_full_rect:
		win.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	return host_layer


func _restack() -> void:
	_prune()
	for i in range(_stack.size()):
		var entry: Dictionary = _stack[i]
		var win_layer: CanvasLayer = entry["layer"]
		if is_instance_valid(win_layer):
			win_layer.layer = mini(BASE_WINDOW_LAYER + i, MAX_WINDOW_LAYER)
		var win: Node = entry["node"]
		if win is Control:
			win.z_index = 0


func _prune() -> void:
	for i in range(_stack.size() - 1, -1, -1):
		var entry: Dictionary = _stack[i]
		var win: Node = entry["node"]
		var win_layer: CanvasLayer = entry["layer"]
		if not is_instance_valid(win) or not is_instance_valid(win_layer) or not _is_window_open(win):
			_stack.remove_at(i)


func _prune_modals() -> void:
	for i in range(_modals.size() - 1, -1, -1):
		var m_node: Node = _modals[i]["node"]
		if not is_instance_valid(m_node) or not m_node.is_inside_tree():
			_modals.remove_at(i)
		elif m_node is CanvasLayer and not m_node.visible:
			_modals.remove_at(i)
		elif m_node is Control and not m_node.visible:
			_modals.remove_at(i)


func _is_window_open(win: Node) -> bool:
	if not is_instance_valid(win) or not win.is_inside_tree():
		return false
	if "is_open" in win:
		return bool(win.get("is_open"))
	if "is_dialog_open" in win:
		return bool(win.get("is_dialog_open"))
	if win is CanvasLayer:
		if not win.visible:
			return false
		# Algunos CanvasLayer ocultan su control interno en vez del CanvasLayer
		var ctrl_root = win.get("control_root")
		if ctrl_root is Control and is_instance_valid(ctrl_root):
			return ctrl_root.visible
		return true
	if win is Control:
		if not win.visible:
			return false
		var p := win.get_parent()
		if p is CanvasLayer and not p.visible:
			return false
		return true
	return false


func _find_stack_index(win: Node) -> int:
	for i in range(_stack.size()):
		if _stack[i]["node"] == win:
			return i
	return -1


func _remove_from_stack(win: Node) -> bool:
	var removed := false
	for i in range(_stack.size() - 1, -1, -1):
		if _stack[i]["node"] == win or not is_instance_valid(_stack[i]["node"]):
			_stack.remove_at(i)
			removed = true
	return removed


func _on_tracked_window_exited(win: Node) -> void:
	if _remove_from_stack(win):
		_restack()


func _on_tracked_modal_exited(modal_node: Node) -> void:
	unregister_modal(modal_node)


func _build_default_close_cb(win: Node) -> Callable:
	return func():
		_default_close(win)


func _default_close(win: Node) -> void:
	if not is_instance_valid(win):
		return
	if win.has_method("close_vault"):
		win.close_vault()
	elif win.has_method("close_market"):
		win.close_market()
	elif win.has_method("close_modal"):
		win.close_modal()
	elif win.has_method("close_panel"):
		win.close_panel()
	elif win.has_method("close"):
		win.close()
	elif win.has_method("toggle") and _is_window_open(win):
		win.toggle()
	elif win is CanvasLayer or win is Control:
		win.visible = false


func _get_entry_hit_rect(entry: Dictionary) -> Rect2:
	var win: Node = entry["node"]
	if not is_instance_valid(win):
		return Rect2()

	var hit_node: Node = entry.get("hit_node", null)
	if hit_node is Control and is_instance_valid(hit_node) and hit_node.visible:
		return hit_node.get_global_rect()

	# Propiedades estándar usadas por las ventanas flotantes del proyecto
	for prop in ["window_panel", "main_panel", "panel_container", "_panel", "hbox_container"]:
		if prop in win:
			var c = win.get(prop)
			if c is Control and is_instance_valid(c) and c.visible:
				return c.get_global_rect()

	# Nodos hijos estándar (Inventory, EventsPanel, HousingPanel, TradeHUD, PaseBatalla, SettingsUI)
	for child_name in ["HitArea", "Window", "MainPanel", "MainFrame"]:
		var child = win.get_node_or_null(child_name)
		if child is Control and is_instance_valid(child) and child.visible:
			return child.get_global_rect()

	if win is Control and win.visible and win.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return win.get_global_rect()

	if win is CanvasLayer and win.visible:
		for c in win.get_children():
			if c is Control and c.visible and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
				return c.get_global_rect()

	return Rect2()

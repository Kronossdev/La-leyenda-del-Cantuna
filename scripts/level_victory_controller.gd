extends Node

@export var total_enemies_to_defeat: int = 36
@export var win_return_delay: float = 4.0
@export_file("*.tscn") var main_menu_scene_path: String = "res://escenas/MenuPrincipal.tscn"

@onready var win_label: Label = _find_win_label()

var _spawned_total: int = 0
var _defeated_total: int = 0
var _victory_triggered: bool = false

# Localiza Winlabel dentro de CanvasLayer o en la escena actual sin usar break.
func _find_win_label() -> Label:
	var direct_lower := get_node_or_null("../CanvasLayer/Winlabel") as Label
	if direct_lower != null:
		return direct_lower

	var direct_upper := get_node_or_null("../CanvasLayer/WinLabel") as Label
	if direct_upper != null:
		return direct_upper

	var root_scene: Node = get_tree().current_scene
	if root_scene == null:
		return null

	var stack: Array[Node] = [root_scene]
	var idx: int = 0
	var found: Label = null

	while idx < stack.size() and found == null:
		var curr: Node = stack[idx]
		idx += 1
		if curr is Label:
			var label_name: String = curr.name.to_lower()
			if label_name == "winlabel" or label_name == "win_label":
				found = curr as Label
		if found == null:
			for child in curr.get_children():
				stack.append(child)

	return found

# Oculta el cartel de victoria al iniciar y conecta los spawners de las habitaciones.
func _ready() -> void:
	if win_label != null:
		win_label.visible = false
	_connect_room_spawners()

# Busca y conecta la señal de cada spawner de habitación sin usar.
func _connect_room_spawners() -> void:
	var root_scene: Node = get_tree().current_scene
	if root_scene == null:
		return

	var stack: Array[Node] = [root_scene]
	var idx: int = 0

	while idx < stack.size():
		var curr: Node = stack[idx]
		idx += 1
		if curr.has_signal("enemy_spawned") and not curr.enemy_spawned.is_connected(_on_enemy_spawned):
			curr.enemy_spawned.connect(_on_enemy_spawned)
		for child in curr.get_children():
			stack.append(child)

# Registra cada enemigo generado por las oleadas y cuando sale del árbol.
func _on_enemy_spawned(enemy: Node) -> void:
	if _victory_triggered or enemy == null:
		return
	_spawned_total += 1
	if not enemy.tree_exiting.is_connected(_on_tracked_enemy_exiting):
		enemy.tree_exiting.connect(_on_tracked_enemy_exiting)

# Suma una baja al eliminarse un enemigo y da la victoria al alcanzar el total.
func _on_tracked_enemy_exiting() -> void:
	if _victory_triggered:
		return
	_defeated_total += 1
	if _defeated_total >= total_enemies_to_defeat:
		_trigger_victory()

# Muestra "Ganaste" en pantalla y regresa al menú principal despues de unos segundos.
func _trigger_victory() -> void:
	_victory_triggered = true
	if win_label != null:
		win_label.text = "Ganaste"
		win_label.visible = true

	await get_tree().create_timer(win_return_delay).timeout
	if is_inside_tree() and main_menu_scene_path != "":
		get_tree().change_scene_to_file(main_menu_scene_path)

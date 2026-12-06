extends Area2D

signal enemy_spawned(enemy: Node)
signal wave_completed(wave_index: int)
signal room_cleared()

@export var enemy_scene: PackedScene = preload("res://escenas/enemigo-1.tscn")
@export var enemies_per_wave: int = 6
@export var total_waves: int = 2
@export var spawn_margin: float = 20.0
@export var auto_start_on_ready: bool = true

var _current_wave: int = 0
var _active_enemies: Array[Node] = []
var _wave_running: bool = false
var _room_finished: bool = false

@onready var room_shape: CollisionShape2D = _find_room_shape()

# Busca el CollisionShape2D de la habitación.
func _find_room_shape() -> CollisionShape2D:
	var direct := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if direct != null:
		return direct

	var stack: Array[Node] = [self]
	var idx: int = 0
	var found: CollisionShape2D = null

	while idx < stack.size() and found == null:
		var curr: Node = stack[idx]
		idx += 1
		if curr is CollisionShape2D:
			found = curr as CollisionShape2D
		else:
			for child in curr.get_children():
				stack.append(child)

	return found

# Espera un fotograma para que el árbol termine de configurarse antes de spawnear.
func _ready() -> void:
	if auto_start_on_ready:
		await get_tree().process_frame
		if is_inside_tree():
			start_room_waves()

# Reinicia y comienza las oleadas configuradas para esta habitación.
func start_room_waves() -> void:
	if enemy_scene == null or _wave_running or _room_finished:
		return
	_current_wave = 0
	_spawn_wave()

# Supervisa si los enemigos de la oleada activa ya fueron eliminados.
func _process(_delta: float) -> void:
	if not _wave_running or _room_finished:
		return

	_cleanup_defeated_enemies()
	if _active_enemies.is_empty():
		_wave_running = false
		wave_completed.emit(_current_wave)
		if _current_wave < total_waves:
			_spawn_wave()
		else:
			_room_finished = true
			room_cleared.emit()

# Filtra los enemigos que siguen vivos o no han sido eliminados.
func _cleanup_defeated_enemies() -> void:
	var remaining: Array[Node] = []
	var idx: int = 0

	while idx < _active_enemies.size():
		var enemy: Node = _active_enemies[idx]
		if enemy != null and is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			remaining.append(enemy)
		idx += 1

	_active_enemies = remaining

# Instancia enemies_per_wave enemigos de forma segura según el tutorial(verificar si da error).
func _spawn_wave() -> void:
	_current_wave += 1
	_wave_running = true
	_active_enemies.clear()

	var room_rect: Rect2 = _get_room_rect()
	var parent_target: Node = get_parent() if get_parent() != null else self
	var spawned_count: int = 0

	while spawned_count < enemies_per_wave:
		var enemy_inst: Node = enemy_scene.instantiate()
		var pos: Vector2 = _pick_random_spawn_position(room_rect)
		if enemy_inst is Node2D:
			(enemy_inst as Node2D).global_position = pos
		if enemy_inst.has_method("set_room_bounds"):
			enemy_inst.call("set_room_bounds", room_rect)

		parent_target.call_deferred("add_child", enemy_inst)
		_active_enemies.append(enemy_inst)
		enemy_spawned.emit(enemy_inst)
		spawned_count += 1

# Calcula el rectángulo global de la habitación a partir de su CollisionShape.
func _get_room_rect() -> Rect2:
	if room_shape != null and room_shape.shape is RectangleShape2D:
		var rect_shape := room_shape.shape as RectangleShape2D
		var size_vec: Vector2 = rect_shape.size * room_shape.global_scale.abs()
		var origin_vec: Vector2 = room_shape.global_position - size_vec * 0.5
		return Rect2(origin_vec, size_vec)

	return Rect2(global_position - Vector2(120, 90), Vector2(240, 180))

# Genera un punto aleatorio dentro del rectángulo de la habitación respetando spawn_margin.
func _pick_random_spawn_position(bounds: Rect2) -> Vector2:
	var min_x: float = bounds.position.x + spawn_margin
	var max_x: float = bounds.end.x - spawn_margin
	var min_y: float = bounds.position.y + spawn_margin
	var max_y: float = bounds.end.y - spawn_margin

	if min_x > max_x:
		min_x = bounds.get_center().x
		max_x = min_x
	if min_y > max_y:
		min_y = bounds.get_center().y
		max_y = min_y

	return Vector2(randf_range(min_x, max_x), randf_range(min_y, max_y))

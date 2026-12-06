extends CharacterBody2D

signal health_changed(current_life: int, max_life: int, current_shields: int, max_shields: int)

@onready var death_label: Label = get_node_or_null("../CanvasLayer/DeathLabel")
@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var weapon_pivot: Node2D = get_node_or_null("WeaponPivot")

const speed = 140
@export var aim_range: float = 90.0
@export var drop_height: float = 36.0
@export var drop_duration: float = 0.28
@export var shield_regen_delay: float = 10.0

@export_group("Daño, Retroceso e Inmunidad")
@export var invulnerability_duration: float = 2.0
@export var knockback_force: float = 240.0
@export var knockback_damping: float = 1400.0
@export var enemy_collision_layer: int = 3

@export var death_return_delay: float = 4.0
@export_file("*.tscn") var main_menu_scene_path: String = "res://escenas/MenuPrincipal.tscn"

var max_shields: int = 2
var shields: int = 2
var max_life: int = 3
var life: int = 3
var last_direction = "right"
var is_spawning: bool = true

var _base_sprite_pos: Vector2
var _time_since_last_hit: float = 0.0
var _is_invulnerable: bool = false
var _invuln_timer: float = 0.0
var _blink_timer: float = 0.0
var _knockback_velocity: Vector2 = Vector2.ZERO
var _facing_vector: Vector2 = Vector2.RIGHT
var _space_was_pressed: bool = false
var _weapon: Node = null

# Inicializa vida/escudos, ubica el arma, notifica al HUD y lanza la animación de caída inicial(por el momento).
func _ready():
	add_to_group("player")
	shields = max_shields
	life = max_life
	_base_sprite_pos = animated_sprite_2d.position
	_weapon = _find_weapon()
	_emit_health_changed()
	_start_player_drop()

# Localiza el nodo del arma dentro del jugador(No olvidarme modificarlo para cada arma para la versión final)
func _find_weapon() -> Node:
	var direct_weapon: Node = get_node_or_null("Weapon")
	if direct_weapon != null:
		return direct_weapon

	if weapon_pivot != null:
		var pivot_weapon: Node = weapon_pivot.get_node_or_null("Weapon")
		if pivot_weapon != null:
			return pivot_weapon

		var children: Array[Node] = weapon_pivot.get_children()
		var idx: int = 0
		var found: Node = null
		while idx < children.size() and found == null:
			var child: Node = children[idx]
			if child.has_method("trigger_attack"):
				found = child
			idx += 1
		if found != null:
			return found

	var all_children: Array[Node] = get_children()
	var i: int = 0
	var matched: Node = null
	while i < all_children.size() and matched == null:
		var c: Node = all_children[i]
		if c.has_method("trigger_attack"):
			matched = c
		i += 1
	return matched

# Bloquea al jugador y anima su caída desde arriba al aparecer.
func _start_player_drop() -> void:
	is_spawning = true
	velocity = Vector2.ZERO

	if _weapon != null and _weapon is CanvasItem:
		(_weapon as CanvasItem).visible = false
	elif weapon_pivot != null:
		weapon_pivot.visible = false

	animated_sprite_2d.play("idle-" + last_direction)
	animated_sprite_2d.position = _base_sprite_pos + Vector2(0, -drop_height)

	var tween := create_tween()
	tween.tween_property(animated_sprite_2d, "position", _base_sprite_pos, drop_duration)\
		.set_trans(Tween.TRANS_QUAD)\
		.set_ease(Tween.EASE_IN)
	tween.tween_callback(_on_drop_finished)

# Habilita el control y muestra el arma al terminar la caída inicial.
func _on_drop_finished() -> void:
	animated_sprite_2d.position = _base_sprite_pos
	is_spawning = false
	if _weapon != null and _weapon is CanvasItem:
		(_weapon as CanvasItem).visible = true
	elif weapon_pivot != null:
		weapon_pivot.visible = true

# Actualiza regeneración, inmunidad, retroceso, movimiento y ataque con el arma.
func _physics_process(delta):
	_process_shield_regeneration(delta)
	_process_invulnerability(delta)

	if is_spawning:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	if _knockback_velocity.length() > 1.0:
		_knockback_velocity = _knockback_velocity.move_toward(Vector2.ZERO, knockback_damping * delta)
	else:
		_knockback_velocity = Vector2.ZERO

	get_input()
	velocity += _knockback_velocity
	move_and_slide()
	_update_weapon_aim_and_space_attack()

# Regenera 1 escudo tras pasar el tiempo sin recibir golpes.
func _process_shield_regeneration(delta: float) -> void:
	if life <= 0 or shields >= max_shields:
		_time_since_last_hit = 0.0
		return

	_time_since_last_hit += delta
	if _time_since_last_hit >= shield_regen_delay:
		_time_since_last_hit = 0.0
		shields = min(max_shields, shields + 1)
		_emit_health_changed()

# Gestiona el temporizador de inmunidad y el parpadeo de transparencia.
func _process_invulnerability(delta: float) -> void:
	if not _is_invulnerable:
		return

	_invuln_timer -= delta
	_blink_timer += delta

	if _blink_timer >= 0.12:
		_blink_timer = 0.0
		var c := animated_sprite_2d.modulate
		c.a = 0.4 if c.a > 0.7 else 1.0
		animated_sprite_2d.modulate = c

	if _invuln_timer <= 0.0:
		_end_invulnerability()

# Activa la inmunidad temporal, reduce opacidad y desactiva colisión con enemigos.
func _start_invulnerability() -> void:
	_is_invulnerable = true
	_invuln_timer = invulnerability_duration
	_blink_timer = 0.0

	var c := animated_sprite_2d.modulate
	c.a = 0.45
	animated_sprite_2d.modulate = c
	set_collision_mask_value(enemy_collision_layer, false)

# Restaura la opacidad normal y vuelve a activar la colisión contra enemigos.
func _end_invulnerability() -> void:
	_is_invulnerable = false
	_invuln_timer = 0.0

	var c := animated_sprite_2d.modulate
	c.a = 1.0
	animated_sprite_2d.modulate = c
	set_collision_mask_value(enemy_collision_layer, true)

# Consulta si el jugador está actualmente en inmunidad.
func is_invulnerable() -> bool:
	return _is_invulnerable

# Lee el movimiento del jugador y orienta la mirada hacia el enemigo cercano si existe.
func get_input():
	var input_direction = Input.get_vector("left","right","up","down")
	var target_enemy := _get_nearest_enemy_in_range()

	if input_direction == Vector2.ZERO:
		velocity = Vector2.ZERO
		if target_enemy != null:
			_face_enemy(target_enemy)
		update_animation("idle")
		return

	_facing_vector = input_direction.normalized()

	if input_direction.y == 0 and input_direction.x == 1:
		last_direction = "right"
	elif input_direction.y == 0 and input_direction.x == -1:
		last_direction = "left"
	elif input_direction.y == 1 and input_direction.x == -1:
		last_direction = "left"
	elif input_direction.y == -1 and input_direction.x == -1:
		last_direction = "left"
	elif input_direction.y == 1 and input_direction.x == 1:
		last_direction = "right"
	elif input_direction.y == -1 and input_direction.x == 1:
		last_direction = "right"

	if target_enemy != null:
		_face_enemy(target_enemy)

	update_animation("move")
	velocity = input_direction * speed

# Ajusta last_direction según la posición horizontal del enemigo objetivo.
func _face_enemy(enemy: Node2D) -> void:
	if enemy.global_position.x >= global_position.x:
		last_direction = "right"
	else:
		last_direction = "left"

# Busca el enemigo vivo más cercano dentro del rango de apuntado (Por el momento lo puse en 90, no olvidarme probarlo en la versión final).
func _get_nearest_enemy_in_range() -> Node2D:
	var enemies := get_tree().get_nodes_in_group("enemies")
	var nearest: Node2D = null
	var best_dist_sq: float = aim_range * aim_range

	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		if enemy is Node2D:
			var dist_sq := global_position.distance_squared_to((enemy as Node2D).global_position)
			if dist_sq < best_dist_sq:
				best_dist_sq = dist_sq
				nearest = enemy as Node2D

	return nearest

# Calcula el vector hacia el enemigo dentro de 90.0 o hacia donde mira el jugador.
func _get_aim_vector(target_enemy: Node2D) -> Vector2:
	if target_enemy != null and is_instance_valid(target_enemy):
		var dir_to_enemy: Vector2 = target_enemy.global_position - global_position
		if dir_to_enemy.length_squared() > 0.001:
			return dir_to_enemy.normalized()

	if _facing_vector.length_squared() > 0.001:
		return _facing_vector.normalized()

	return Vector2.LEFT if last_direction == "left" else Vector2.RIGHT

# Detecta si la barra espaciadora acaba de ser presionada.
func _is_space_just_pressed() -> bool:
	var down_now: bool = Input.is_physical_key_pressed(KEY_SPACE)
	var just_pressed: bool = down_now and not _space_was_pressed
	_space_was_pressed = down_now
	return just_pressed

# Envía el vector de puntería al arma y dispara cuando se pulsa la barra espaciadora.
func _update_weapon_aim_and_space_attack() -> void:
	if _weapon == null or not is_instance_valid(_weapon):
		_weapon = _find_weapon()
	if _weapon == null:
		return

	var target_enemy := _get_nearest_enemy_in_range()
	var aim_dir: Vector2 = _get_aim_vector(target_enemy)

	if _weapon.has_method("aim_at"):
		_weapon.call("aim_at", aim_dir)

	if _is_space_just_pressed():
		var can_atk: bool = true
		if _weapon.has_method("can_attack"):
			can_atk = bool(_weapon.call("can_attack"))
		if can_atk and _weapon.has_method("trigger_attack"):
			_weapon.call("trigger_attack", aim_dir)

# Reproduce la animación correspondiente al estado y dirección actual.
func update_animation(state):
	animated_sprite_2d.play(state + "-" + last_direction)

# Aplica daño primero a escudos y luego a vida, con retroceso e inmunidad.
func take_damage(amount: int = 1, source_position: Vector2 = Vector2.ZERO) -> void:
	if is_spawning or _is_invulnerable:
		return

	_time_since_last_hit = 0.0
	var remaining := amount

	if shields > 0:
		var absorbed: int = min(shields, remaining)
		shields -= absorbed
		remaining -= absorbed

	if remaining > 0:
		life = max(0, life - remaining)

	_emit_health_changed()

	if life <= 0:
		_on_player_died()
		return

	var push_dir := Vector2.ZERO
	if source_position != Vector2.ZERO:
		push_dir = (global_position - source_position).normalized()
	else:
		var nearest_enemy := _get_nearest_enemy_in_range()
		if nearest_enemy != null:
			push_dir = (global_position - nearest_enemy.global_position).normalized()
		else:
			push_dir = Vector2.LEFT if last_direction == "right" else Vector2.RIGHT

	if push_dir == Vector2.ZERO:
		push_dir = Vector2.UP
	
	_knockback_velocity = push_dir * knockback_force
	_start_invulnerability()

# Emite la señal health_changed con los valores actuales de vida y escudos.
func _emit_health_changed() -> void:
	health_changed.emit(life, max_life, shields, max_shields)

# Muestra el aviso en pantalla, detiene al jugador y regresa al menú tras unos segundos.
func _on_player_died() -> void:
	if death_label != null:
		death_label.visible = true
	velocity = Vector2.ZERO
	_knockback_velocity = Vector2.ZERO
	set_physics_process(false)

	await get_tree().create_timer(death_return_delay).timeout
	if is_inside_tree() and main_menu_scene_path != "":
		get_tree().change_scene_to_file(main_menu_scene_path)

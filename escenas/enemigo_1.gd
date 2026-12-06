extends CharacterBody2D

@export_group("Movimiento, Recorrido y Detección")
@export var move_speed: float = 65.0
@export var detection_radius: float = 140.0
@export var patrol_change_interval: float = 2.2
@export var patrol_margin: float = 20.0
@export var separation_radius: float = 28.0
@export var separation_strength: float = 85.0

@export_group("Ataque al Jugador")
@export var contact_damage: int = 1
@export var contact_attack_range: float = 28.0
@export var contact_cooldown: float = 0.8

@export_group("Vida y Barra de Vida")
@export_range(1, 100, 1) var max_hp: int = 60
@export var bar_width: float = 24.0
@export var bar_height: float = 3.0
@export var bar_offset_y: float = -22.0

@export_group("Animaciones")
@export var spawn_animation_name: String = "spawn"
@export var move_right_animation_name: String = "move-right"
@export var move_left_animation_name: String = "move-left"

@export_group("Daño, Retroceso y Muerte")
@export var knockback_force: float = 150.0
@export var knockback_damping: float = 1100.0
@export var hit_flash_duration: float = 0.22
@export var death_fade_duration: float = 0.35

var hp: int = 60
var _is_dead: bool = false
var _is_spawning_anim: bool = false
var _facing_left: bool = false
var _contact_cooldown_timer: float = 0.0
var _knockback_velocity: Vector2 = Vector2.ZERO
var _hit_flash_timer: float = 0.0
var _flash_blink_timer: float = 0.0
var _health_bar_bg: ColorRect = null
var _health_bar_fill: ColorRect = null

var _room_bounds: Rect2 = Rect2()
var _has_room_bounds: bool = false
var _patrol_target: Vector2 = Vector2.ZERO
var _patrol_timer: float = 0.0
var _flank_offset: Vector2 = Vector2.ZERO

@onready var anim_sprite: AnimatedSprite2D = _find_animated_sprite()

# Busca el AnimatedSprite2D del enemigo.
func _find_animated_sprite() -> AnimatedSprite2D:
	var direct := get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if direct != null:
		return direct

	var stack: Array[Node] = [self]
	var idx: int = 0
	var found: AnimatedSprite2D = null

	while idx < stack.size() and found == null:
		var curr: Node = stack[idx]
		idx += 1
		if curr is AnimatedSprite2D:
			found = curr as AnimatedSprite2D
		else:
			for child in curr.get_children():
				stack.append(child)

	return found

# Guarda los límites de la habitación y elige un punto inicial de patrulla.
func set_room_bounds(bounds: Rect2) -> void:
	_room_bounds = bounds
	_has_room_bounds = true
	_pick_new_patrol_target()

# Inicializa vida, barra verde, desplazamiento y animación de entrada.
func _ready() -> void:
	add_to_group("enemies")
	max_hp = clampi(max_hp, 1, 100)
	hp = max_hp
	var angle: float = randf_range(0.0, TAU)
	_flank_offset = Vector2(cos(angle), sin(angle)) * 22.0
	_pick_new_patrol_target()
	_setup_health_bar()
	_update_health_bar()
	_start_spawn_or_move_animation()

# Reproduce spawn si existe o pasa directo a movimiento.
func _start_spawn_or_move_animation() -> void:
	if anim_sprite == null or anim_sprite.sprite_frames == null:
		return

	if not anim_sprite.animation_finished.is_connected(_on_enemy_animation_finished):
		anim_sprite.animation_finished.connect(_on_enemy_animation_finished)

	if anim_sprite.sprite_frames.has_animation(spawn_animation_name):
		_is_spawning_anim = true
		anim_sprite.play(spawn_animation_name)
	else:
		_is_spawning_anim = false
		_play_move_animation()

# Cambia a la animación de movimiento al terminar spawn.
func _on_enemy_animation_finished() -> void:
	if _is_dead:
		return
	if _is_spawning_anim:
		_is_spawning_anim = false
		_play_move_animation()

# Reproduce la animación de el movimiento según la dirección horizontal actual.
func _play_move_animation() -> void:
	if anim_sprite == null or anim_sprite.sprite_frames == null or _is_dead or _is_spawning_anim:
		return

	var target_anim: String = move_left_animation_name if _facing_left else move_right_animation_name
	if anim_sprite.sprite_frames.has_animation(target_anim):
		if anim_sprite.animation != target_anim or not anim_sprite.is_playing():
			anim_sprite.play(target_anim)
	elif anim_sprite.sprite_frames.has_animation(move_right_animation_name):
		if anim_sprite.animation != move_right_animation_name or not anim_sprite.is_playing():
			anim_sprite.play(move_right_animation_name)

# Actualiza la orientación y la animación de movimiento según la velocidad.
func _update_enemy_animation(vel: Vector2) -> void:
	if _is_dead or _is_spawning_anim:
		return

	if absf(vel.x) > 1.0:
		_facing_left = vel.x < 0.0

	_play_move_animation()

# Crea y enlaza una barra de vida verde centrada arriba del enemigo
func _setup_health_bar() -> void:
	var existing_fill := get_node_or_null("HealthBarFill") as ColorRect
	var existing_bg := get_node_or_null("HealthBarBg") as ColorRect

	if existing_bg != null and existing_fill != null:
		_health_bar_bg = existing_bg
		_health_bar_fill = existing_fill
		return

	_health_bar_bg = ColorRect.new()
	_health_bar_bg.name = "HealthBarBg"
	_health_bar_bg.size = Vector2(bar_width, bar_height)
	_health_bar_bg.position = Vector2(-bar_width * 0.5, bar_offset_y)
	_health_bar_bg.color = Color(0.12, 0.12, 0.12, 0.85)
	add_child(_health_bar_bg)

	_health_bar_fill = ColorRect.new()
	_health_bar_fill.name = "HealthBarFill"
	_health_bar_fill.size = Vector2(bar_width, bar_height)
	_health_bar_fill.position = Vector2(-bar_width * 0.5, bar_offset_y)
	_health_bar_fill.color = Color(0.2, 0.9, 0.25, 1.0)
	add_child(_health_bar_fill)

# Ajusta el ancho de la barra verde según el porcentaje de vida restante.
func _update_health_bar() -> void:
	if _health_bar_fill == null:
		return
	var ratio: float = clampf(float(hp) / float(max(max_hp, 1)), 0.0, 1.0)
	_health_bar_fill.size.x = bar_width * ratio

# Elige un nuevo punto de recorrido dentro de la habitación o cerca de su posición.
func _pick_new_patrol_target() -> void:
	_patrol_timer = randf_range(patrol_change_interval * 0.75, patrol_change_interval * 1.35)
	if _has_room_bounds:
		var min_x: float = _room_bounds.position.x + patrol_margin
		var max_x: float = _room_bounds.end.x - patrol_margin
		var min_y: float = _room_bounds.position.y + patrol_margin
		var max_y: float = _room_bounds.end.y - patrol_margin
		if min_x <= max_x and min_y <= max_y:
			_patrol_target = Vector2(randf_range(min_x, max_x), randf_range(min_y, max_y))
			return

	var rand_angle: float = randf_range(0.0, TAU)
	var rand_dist: float = randf_range(24.0, 64.0)
	_patrol_target = global_position + Vector2(cos(rand_angle), sin(rand_angle)) * rand_dist

# Busca al jugador si está dentro de detección.
func _find_detected_player() -> Node2D:
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	var max_dist_sq: float = detection_radius * detection_radius
	var idx: int = 0

	while idx < players.size():
		var p: Node = players[idx]
		idx += 1
		if p != null and is_instance_valid(p) and p is Node2D:
			var p2d := p as Node2D
			if global_position.distance_squared_to(p2d.global_position) <= max_dist_sq:
				return p2d

	return null

# Calcula la separación lateral entre enemigos cercanos
func _compute_separation_velocity() -> Vector2:
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	var push: Vector2 = Vector2.ZERO
	var idx: int = 0

	while idx < enemies.size():
		var other: Node = enemies[idx]
		idx += 1
		if other == self or other == null or not is_instance_valid(other) or not (other is Node2D):
			continue
		var other2d := other as Node2D
		var diff: Vector2 = global_position - other2d.global_position
		var dist: float = diff.length()
		if dist > 0.001 and dist < separation_radius:
			var weight: float = (separation_radius - dist) / separation_radius
			push += (diff / dist) * weight

	return push.limit_length(1.0) * separation_strength

# Calcula la velocidad base y persigue con separación si detecta al jugador o sinó patrulla.
func _compute_base_velocity(delta: float) -> Vector2:
	if _is_spawning_anim:
		return Vector2.ZERO

	var detected_player: Node2D = _find_detected_player()
	var desired_dir: Vector2 = Vector2.ZERO

	if detected_player != null:
		var chase_point: Vector2 = detected_player.global_position + _flank_offset
		var to_chase: Vector2 = chase_point - global_position
		if to_chase.length_squared() > 4.0:
			desired_dir = to_chase.normalized()
	else:
		_patrol_timer -= delta
		var to_patrol: Vector2 = _patrol_target - global_position
		if _patrol_timer <= 0.0 or to_patrol.length() < 10.0:
			_pick_new_patrol_target()
			to_patrol = _patrol_target - global_position
		if to_patrol.length_squared() > 4.0:
			desired_dir = to_patrol.normalized()

	var separation_vel: Vector2 = _compute_separation_velocity()
	return desired_dir * move_speed + separation_vel

# Aplica daño al jugador si está dentro del rango de contacto.
func _process_contact_attack(delta: float) -> void:
	if _is_dead or _is_spawning_anim:
		return

	if _contact_cooldown_timer > 0.0:
		_contact_cooldown_timer -= delta
		return

	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	var range_sq: float = contact_attack_range * contact_attack_range
	var idx: int = 0

	while idx < players.size():
		var p: Node = players[idx]
		idx += 1
		if p != null and is_instance_valid(p) and p is Node2D:
			var player_node := p as Node2D
			var dist_sq: float = global_position.distance_squared_to(player_node.global_position)
			if dist_sq <= range_sq and player_node.has_method("take_damage"):
				var is_invuln: bool = false
				if player_node.has_method("is_invulnerable"):
					is_invuln = bool(player_node.call("is_invulnerable"))
				if not is_invuln:
					player_node.call("take_damage", contact_damage, global_position)
					_contact_cooldown_timer = contact_cooldown

# Actualiza el parpadeo tras recibir daño y el retroceso.
func _process_hit_feedback(delta: float) -> void:
	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		_flash_blink_timer += delta
		if _flash_blink_timer >= 0.06:
			_flash_blink_timer = 0.0
			var c: Color = modulate
			c.a = 0.45 if c.a > 0.7 else 1.0
			modulate = c
		if _hit_flash_timer <= 0.0:
			var restored: Color = modulate
			restored.a = 1.0
			modulate = restored

	if _knockback_velocity.length() > 1.0:
		_knockback_velocity = _knockback_velocity.move_toward(Vector2.ZERO, knockback_damping * delta)
	else:
		_knockback_velocity = Vector2.ZERO

# Ejecuta movimiento, animaciones, ataque de contacto y retroceso o frena al morir.
func _physics_process(delta: float) -> void:
	if _is_dead:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	_process_hit_feedback(delta)
	var base_vel: Vector2 = _compute_base_velocity(delta)
	velocity = base_vel + _knockback_velocity
	move_and_slide()
	_update_enemy_animation(velocity)
	_process_contact_attack(delta)

# Recibe daño sin invulnerabilidad, aplica retroceso, parpadea y muere al llegar a 0.
func take_damage(amount: int = 20, source_position: Vector2 = Vector2.ZERO) -> void:
	if _is_dead:
		return

	hp = max(0, hp - max(amount, 0))
	_update_health_bar()

	var push_dir: Vector2 = Vector2.ZERO
	if source_position != Vector2.ZERO and global_position.distance_squared_to(source_position) > 0.001:
		push_dir = (global_position - source_position).normalized()
	elif velocity.length_squared() > 0.001:
		push_dir = -velocity.normalized()
	else:
		push_dir = Vector2.UP

	_knockback_velocity = push_dir * knockback_force

	if hp <= 0:
		_die_and_fade()
		return

	_hit_flash_timer = hit_flash_duration
	_flash_blink_timer = 0.0
	var c: Color = modulate
	c.a = 0.45
	modulate = c

# Detiene el movimiento, desvanece la opacidad y elimina a el enemigo.
func _die_and_fade() -> void:
	_is_dead = true
	_knockback_velocity = Vector2.ZERO
	_hit_flash_timer = 0.0
	velocity = Vector2.ZERO
	collision_layer = 0
	collision_mask = 0

	if anim_sprite != null:
		anim_sprite.stop()

	if _health_bar_bg != null:
		_health_bar_bg.visible = false
	if _health_bar_fill != null:
		_health_bar_fill.visible = false

	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, death_fade_duration)\
		.set_trans(Tween.TRANS_QUAD)\
		.set_ease(Tween.EASE_OUT)
	tween.tween_callback(queue_free)

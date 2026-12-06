extends Node2D

@export var damage: int = 20
@export var cooldown: float = 0.35
@export var hit_start_ratio: float = 0.2
@export var hit_end_ratio: float = 0.8
@export var attack_animation_name: String = "default"

@export_group("Sonido de Ataque")
@export var attack_sound: AudioStream
@export var animation_fps: float = 16.0
@export var sound_trigger_frame: int = 3
@export var pitch_jitter: float = 0.05

@onready var weapon_pivot: Node2D = get_node_or_null("WeaponPivot")
@onready var static_sprite: Sprite2D = _find_static_sprite()
@onready var attack_sprite: AnimatedSprite2D = _find_attack_sprite()
@onready var hitbox: Area2D = _find_hitbox()
@onready var sound_player: AudioStreamPlayer2D = _find_sound_player()

var _cooldown_timer: float = 0.0
var _is_attacking: bool = false
var _hit_targets: Array[int] = []
var _sound_played_this_swing: bool = false
var _sound_delay_timer: float = 0.0

# Busca el Sprite2D estático dentro de WeaponPivot o del arma sin usar break.
func _find_static_sprite() -> Sprite2D:
	var direct: Sprite2D = get_node_or_null("WeaponPivot/Sprite2D") as Sprite2D
	if direct != null:
		return direct
	var root_node: Node = weapon_pivot if weapon_pivot != null else self
	var stack: Array[Node] = [root_node]
	var idx: int = 0
	var found: Sprite2D = null
	while idx < stack.size() and found == null:
		var curr: Node = stack[idx]
		idx += 1
		if curr is Sprite2D:
			found = curr as Sprite2D
		else:
			for child in curr.get_children():
				stack.append(child)
	return found

# Busca el sprite de ataque dentro del arma.
func _find_attack_sprite() -> AnimatedSprite2D:
	var direct: AnimatedSprite2D = get_node_or_null("WeaponPivot/AttackSprite") as AnimatedSprite2D
	if direct != null:
		return direct
	var root_node: Node = weapon_pivot if weapon_pivot != null else self
	var stack: Array[Node] = [root_node]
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

# Busca el Area2D de golpe dentro del arma.
func _find_hitbox() -> Area2D:
	var direct: Area2D = get_node_or_null("WeaponPivot/Hitbox") as Area2D
	if direct != null:
		return direct
	var root_node: Node = weapon_pivot if weapon_pivot != null else self
	var stack: Array[Node] = [root_node]
	var idx: int = 0
	var found: Area2D = null
	while idx < stack.size() and found == null:
		var curr: Node = stack[idx]
		idx += 1
		if curr is Area2D:
			found = curr as Area2D
		else:
			for child in curr.get_children():
				stack.append(child)
	return found

# Busca el bloque de audio del arma.
func _find_sound_player() -> AudioStreamPlayer2D:
	var direct: AudioStreamPlayer2D = get_node_or_null("AttackSoundPlayer") as AudioStreamPlayer2D
	if direct != null:
		return direct
	var pivot_player: AudioStreamPlayer2D = get_node_or_null("WeaponPivot/AttackSoundPlayer") as AudioStreamPlayer2D
	if pivot_player != null:
		return pivot_player

	var stack: Array[Node] = [self]
	var idx: int = 0
	var found: AudioStreamPlayer2D = null
	while idx < stack.size() and found == null:
		var curr: Node = stack[idx]
		idx += 1
		if curr is AudioStreamPlayer2D:
			found = curr as AudioStreamPlayer2D
		else:
			for child in curr.get_children():
				stack.append(child)

	if found != null:
		return found

	var created := AudioStreamPlayer2D.new()
	created.name = "AttackSoundPlayer"
	add_child(created)
	return created

# Configura el estado inicial del arma y asigna el sonido.
func _ready() -> void:
	if hitbox != null:
		hitbox.monitoring = false
	if sound_player != null and attack_sound != null:
		sound_player.stream = attack_sound
	if attack_sprite != null and not attack_sprite.animation_finished.is_connected(_on_attack_animation_finished):
		attack_sprite.animation_finished.connect(_on_attack_animation_finished)
	_set_idle_state()

# Actualiza enfriamiento, sincronización del sonido y ventana de daño.
func _process(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer -= delta

	if _is_attacking:
		_process_synced_sound(delta)
		_check_hitbox_damage()

# Dispara el sonido en el momento indicado calculando el tiempo según los FPS de la animación(No olvidarme ajustarlo para cada arma).
func _process_synced_sound(delta: float) -> void:
	if _sound_played_this_swing:
		return

	var fps: float = _get_effective_fps()
	var reached_by_frame: bool = false
	if attack_sprite != null and attack_sprite.is_playing() and attack_sprite.frame >= sound_trigger_frame:
		reached_by_frame = true

	_sound_delay_timer -= delta
	if reached_by_frame or _sound_delay_timer <= 0.0:
		_play_attack_sound(fps)

# Obtiene los FPS de la animación
func _get_effective_fps() -> float:
	var base_fps: float = max(animation_fps, 1.0)
	if attack_sprite != null and attack_sprite.sprite_frames != null:
		var frame_fps: float = attack_sprite.sprite_frames.get_animation_speed(attack_animation_name)
		if frame_fps > 0.0:
			base_fps = frame_fps
	var scale_factor: float = attack_sprite.speed_scale if attack_sprite != null and attack_sprite.speed_scale > 0.0 else 1.0
	return max(base_fps * scale_factor, 1.0)

# Reproduce el sonido del ataque.
func _play_attack_sound(fps: float) -> void:
	if _sound_played_this_swing:
		return
	_sound_played_this_swing = true
	_sound_delay_timer = max(float(sound_trigger_frame) / fps, 0.0)

	if sound_player == null:
		return
	if attack_sound != null and sound_player.stream != attack_sound:
		sound_player.stream = attack_sound
	if sound_player.stream == null:
		return

	sound_player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	sound_player.play()

# Indica si el arma puede ejecutar un ataque.
func can_attack() -> bool:
	return not _is_attacking and _cooldown_timer <= 0.0

# Orienta el arma y su pivote hacia la dirección cuando no está atacando.
func aim_at(dir: Vector2) -> void:
	if dir.length_squared() <= 0.001:
		return
	var angle: float = dir.normalized().angle()
	if weapon_pivot != null:
		weapon_pivot.rotation = angle
	elif not _is_attacking:
		rotation = angle

# Inicia la animación de ataque, programa el sonido y oculta el sprite estático.
func trigger_attack(dir: Vector2) -> void:
	if not can_attack():
		return

	aim_at(dir)
	_is_attacking = true
	_cooldown_timer = cooldown
	_hit_targets.clear()
	_sound_played_this_swing = false
	_sound_delay_timer = max(float(sound_trigger_frame) / _get_effective_fps(), 0.0)

	if hitbox != null:
		hitbox.monitoring = false

	if static_sprite != null:
		static_sprite.visible = false

	if attack_sprite != null and attack_sprite.sprite_frames != null and attack_sprite.sprite_frames.has_animation(attack_animation_name):
		attack_sprite.visible = true
		attack_sprite.frame = 0
		attack_sprite.play(attack_animation_name)
	else:
		_play_attack_sound(_get_effective_fps())
		_finish_attack()

# Comprueba si el fotograma actual está en la ventana de golpe y daña enemigos una vez.
func _check_hitbox_damage() -> void:
	if attack_sprite == null or attack_sprite.sprite_frames == null or hitbox == null:
		return

	var anim: StringName = attack_sprite.animation
	var frames: int = attack_sprite.sprite_frames.get_frame_count(anim)
	if frames <= 0:
		return

	var progress: float = float(attack_sprite.frame) / float(max(frames - 1, 1))
	var active: bool = progress >= hit_start_ratio and progress <= hit_end_ratio
	hitbox.monitoring = active

	if active:
		for area in hitbox.get_overlapping_areas():
			_damage_candidate(area.get_parent())
		for body in hitbox.get_overlapping_bodies():
			_damage_candidate(body)

# Aplica daño si el objetivo tiene take_damage y no fue golpeado en el mismo ataque.
func _damage_candidate(node: Node) -> void:
	if node == null:
		return
	var target: Node = node
	if not target.has_method("take_damage") and target.get_parent() != null and target.get_parent().has_method("take_damage"):
		target = target.get_parent()

	if target.has_method("take_damage"):
		var id: int = target.get_instance_id()
		if not _hit_targets.has(id):
			_hit_targets.append(id)
			var origin: Vector2 = weapon_pivot.global_position if weapon_pivot != null else global_position
			target.call("take_damage", damage, origin)

# Cierra el ataque al terminar la animación de Ataque.
func _on_attack_animation_finished() -> void:
	_finish_attack()

# Restaura el sprite estático y desactiva la hitbox al finalizar el ataque.
func _finish_attack() -> void:
	_is_attacking = false
	_hit_targets.clear()
	if hitbox != null:
		hitbox.monitoring = false
	_set_idle_state()

# Muestra el sprite estático y oculta el sprite animado de ataque.
func _set_idle_state() -> void:
	if static_sprite != null:
		static_sprite.visible = true
	if attack_sprite != null:
		attack_sprite.visible = false
		attack_sprite.stop()

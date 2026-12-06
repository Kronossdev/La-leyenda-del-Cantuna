extends Control

@export var level_number: int = 1

@onready var container: AnimatedSprite2D = get_node_or_null("Container")
@onready var heart_1: CanvasItem = get_node_or_null("Heart1")
@onready var heart_2: CanvasItem = get_node_or_null("Heart2")
@onready var heart_3: CanvasItem = get_node_or_null("Heart3")
@onready var shield_1: CanvasItem = get_node_or_null("Shield1")
@onready var shield_2: CanvasItem = get_node_or_null("Shield2")

var _hearts: Array[CanvasItem] = []
var _shields: Array[CanvasItem] = []

# Reúne los nodos del HUD y aplica la animación inicial del nivel.
func _ready() -> void:
	_hearts.clear()
	if heart_1 != null:
		_hearts.append(heart_1)
	if heart_2 != null:
		_hearts.append(heart_2)
	if heart_3 != null:
		_hearts.append(heart_3)

	_shields.clear()
	if shield_1 != null:
		_shields.append(shield_1)
	if shield_2 != null:
		_shields.append(shield_2)

	set_level_animation(level_number)

# Actualiza la visibilidad de corazones y escudos según los valores recibidos.
func update_hud(current_life: int, _max_life: int, current_shields: int, _max_shields: int) -> void:
	var idx: int = 0
	for heart in _hearts:
		if heart != null:
			heart.visible = idx < current_life
		idx += 1

	var shield_idx: int = 0
	for shield in _shields:
		if shield != null:
			shield.visible = shield_idx < current_shields
		shield_idx += 1

# Cambia la animación de Container según el número de nivel (1 a 5), pendiente para la versión final revisar que funcione correctamente, no olvidarme.
func set_level_animation(new_level: int) -> void:
	var clamped_level: int = clampi(new_level, 1, 5)
	level_number = clamped_level
	if container == null or container.sprite_frames == null:
		return

	var anim_name: String = "level_" + str(clamped_level)
	if container.sprite_frames.has_animation(anim_name):
		container.play(anim_name)

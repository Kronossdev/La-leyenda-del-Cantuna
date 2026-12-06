extends Control

const SETTINGS_PATH: String = "user://settings.cfg"

@export_file("*.tscn") var next_scene_path: String = "res://escenas/juego.tscn"

@onready var settings_button: Button = $ButtonBar/SettingsButton
@onready var play_button: Button = $ButtonBar/PlayButton
@onready var credits_button: Button = $ButtonBar/CreditsButton

@onready var settings_panel: Control = get_node_or_null("SettingsPanel")
@onready var credits_panel: Control = get_node_or_null("CreditsPanel")
@onready var close_settings_button: Button = get_node_or_null("SettingsPanel/VBoxContainer/Close")
@onready var close_credits_button: Button = get_node_or_null("CreditsPanel/VBoxContainer/Close")
@onready var menu_music_player: AudioStreamPlayer2D = get_node_or_null("MenuMusicPlayer")

var _music_slider: HSlider = null
var _music_label: Label = null
var _default_music_percent: float = 100.0

# Inicializa la etiqueta, el volumen guardado, los controles y música al entrar al menú.
func _ready() -> void:
	_default_music_percent = _get_initial_music_percent()
	_locate_panel_controls()
	_configure_music_label()
	_hide_all_panels()
	_load_and_apply_music_volume()
	_connect_signals()
	_play_menu_music()

# Calcula el porcentaje inicial según el volumen normal configurado en la música.
func _get_initial_music_percent() -> float:
	var initial_db: float = 0.0
	if menu_music_player != null:
		initial_db = menu_music_player.volume_db
		var bus_idx: int = AudioServer.get_bus_index(menu_music_player.bus)
		if bus_idx >= 0 and AudioServer.is_bus_mute(bus_idx):
			return 0.0
		if bus_idx >= 0:
			initial_db += AudioServer.get_bus_volume_db(bus_idx)
	return clampf(snappedf(db_to_linear(initial_db) * 100.0, 1.0), 0.0, 100.0)

# Localiza el HSlider y el Label de música dentro de SettingsPanel.
func _locate_panel_controls() -> void:
	if settings_panel == null:
		return

	var stack: Array[Node] = [settings_panel]
	var idx: int = 0

	while idx < stack.size():
		var current: Node = stack[idx]
		idx += 1

		if current is HSlider and _music_slider == null:
			_music_slider = current as HSlider
		elif current is Label and _music_label == null:
			var lbl := current as Label
			var lower_name: String = lbl.name.to_lower()
			var lower_text: String = lbl.text.strip_edges().to_lower()
			if "music" in lower_name or "musica" in lower_name or "música" in lower_name or "musica" in lower_text or "música" in lower_text:
				_music_label = lbl

		for child in current.get_children():
			stack.append(child)

# Texto de la música.
func _configure_music_label() -> void:
	if _music_label != null:
		_music_label.text = "Música"

# Conecta señales de botones del menú, botones Close y del deslizador de música.
func _connect_signals() -> void:
	if settings_button != null and not settings_button.pressed.is_connected(_on_settings_pressed):
		settings_button.pressed.connect(_on_settings_pressed)
	if play_button != null and not play_button.pressed.is_connected(_on_play_pressed):
		play_button.pressed.connect(_on_play_pressed)
	if credits_button != null and not credits_button.pressed.is_connected(_on_credits_pressed):
		credits_button.pressed.connect(_on_credits_pressed)

	if close_settings_button != null and not close_settings_button.pressed.is_connected(_hide_all_panels):
		close_settings_button.pressed.connect(_hide_all_panels)
	if close_credits_button != null and not close_credits_button.pressed.is_connected(_hide_all_panels):
		close_credits_button.pressed.connect(_hide_all_panels)

	if _music_slider != null:
		_music_slider.min_value = 0.0
		_music_slider.max_value = 100.0
		_music_slider.step = 1.0
		if not _music_slider.value_changed.is_connected(_on_music_slider_changed):
			_music_slider.value_changed.connect(_on_music_slider_changed)

# Carga el porcentaje guardado o usa el volumen inicial de la música.
func _load_and_apply_music_volume() -> void:
	var percent: float = _default_music_percent
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		percent = clampf(float(cfg.get_value("audio", "music_percent", _default_music_percent)), 0.0, 100.0)

	_apply_music_percent(percent)
	if _music_slider != null:
		_music_slider.value = percent

# Aplica el porcentaj al reproductor de música del menú.
func _apply_music_percent(percent: float) -> void:
	var clamped_percent: float = clampf(percent, 0.0, 100.0)
	if menu_music_player == null:
		return

	if clamped_percent <= 0.0:
		menu_music_player.volume_db = -80.0
	else:
		var linear_vol: float = clamped_percent / 100.0
		menu_music_player.volume_db = linear_to_db(linear_vol)

# Guarda el porcentaje actual de música
func _save_music_percent(percent: float) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("audio", "music_percent", clampf(percent, 0.0, 100.0))
	cfg.save(SETTINGS_PATH)

# Oculta los paneles emergentes de ajustes y créditos.
func _hide_all_panels() -> void:
	if settings_panel != null:
		settings_panel.visible = false
	if credits_panel != null:
		credits_panel.visible = false

# Abre el panel de ajustes.
func _on_settings_pressed() -> void:
	var should_open: bool = settings_panel != null and not settings_panel.visible
	_hide_all_panels()
	if settings_panel != null:
		settings_panel.visible = should_open

# Abre el panel de créditos.
func _on_credits_pressed() -> void:
	var should_open: bool = credits_panel != null and not credits_panel.visible
	_hide_all_panels()
	if credits_panel != null:
		credits_panel.visible = should_open

# Actualiza en tiempo real y guarda el volumen de la música al mover el deslizador.
func _on_music_slider_changed(value: float) -> void:
	_apply_music_percent(value)
	_save_music_percent(value)

# Reproduce la música exclusiva del menú principal
func _play_menu_music() -> void:
	if menu_music_player != null and menu_music_player.stream != null and not menu_music_player.playing:
		menu_music_player.play()

# Detiene la música del menú y pasa a la escena del juego.
func _on_play_pressed() -> void:
	_stop_menu_music()
	if next_scene_path != "":
		get_tree().change_scene_to_file(next_scene_path)

# Detiene la música del menú si está sonando.
func _stop_menu_music() -> void:
	if menu_music_player != null and menu_music_player.playing:
		menu_music_player.stop()

# Asegura detener la música al salir del menú principal.
func _exit_tree() -> void:
	_stop_menu_music()

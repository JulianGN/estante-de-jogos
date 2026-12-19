class_name TutorialToast
extends PanelContainer
## Aviso guiado de alto contraste com fechamento automático, posicionado sem cobrir botões.

var _last_key: String = ""

@onready var _message_label: Label = %ToastMessageLabel
@onready var _timer: Timer = %HideTimer


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _timer != null:
		var err: Error = _timer.timeout.connect(hide_toast)
		if err != OK:
			push_warning("TutorialToast: falha ao conectar timer (%d)." % err)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			hide_toast()
			accept_event()


func show_message(text: String, duration_seconds: float = 4.5, dedupe_key: String = "") -> void:
	var clean: String = text.strip_edges()
	if clean.is_empty():
		return
	if not dedupe_key.is_empty() and dedupe_key == _last_key and visible:
		return
	_last_key = dedupe_key
	if is_node_ready():
		_message_label.text = clean
		visible = true
		if _timer != null:
			_timer.stop()
			_timer.wait_time = maxf(1.0, duration_seconds)
			_timer.start()


func hide_toast() -> void:
	if _timer != null:
		_timer.stop()
	visible = false


func get_message_text() -> String:
	return _message_label.text if is_node_ready() else ""

class_name ConfirmModal
extends ColorRect
## Modal reutilizável de alto contraste para confirmar ações destrutivas (como reiniciar partida).

signal confirmed
signal cancelled

var _title: String = "Confirmar ação?"
var _body: String = "O progresso atual será perdido."
var _confirm_text: String = "Confirmar"
var _cancel_text: String = "Cancelar"

@onready var _title_label: Label = %ConfirmTitleLabel
@onready var _body_label: Label = %ConfirmBodyLabel
@onready var _cancel_button: Button = %CancelConfirmButton
@onready var _confirm_button: Button = %AcceptConfirmButton


func _ready() -> void:
	visible = false
	var e1: Error = _cancel_button.pressed.connect(cancel_modal)
	var e2: Error = _confirm_button.pressed.connect(confirm_modal)
	if e1 != OK or e2 != OK:
		push_warning("ConfirmModal: falha ao conectar sinais.")
	_apply_texts()


func configure(
	title: String,
	body: String,
	confirm_text: String = "Reiniciar",
	cancel_text: String = "Cancelar"
) -> void:
	_title = title.strip_edges()
	_body = body.strip_edges()
	_confirm_text = confirm_text.strip_edges()
	_cancel_text = cancel_text.strip_edges()
	if is_node_ready():
		_apply_texts()


func open_modal() -> void:
	if not is_node_ready():
		return
	_apply_texts()
	visible = true


func close_modal() -> void:
	visible = false


func cancel_modal() -> void:
	if not visible:
		return
	visible = false
	cancelled.emit()


func confirm_modal() -> void:
	if not visible:
		return
	visible = false
	confirmed.emit()


func is_open() -> bool:
	return visible


func handle_back_request() -> bool:
	if not visible:
		return false
	cancel_modal()
	return true


func _apply_texts() -> void:
	_title_label.text = _title
	_body_label.text = _body
	_confirm_button.text = _confirm_text
	_cancel_button.text = _cancel_text

extends VBoxContainer
## Teclado numérico dinâmico (1..N com contagem restante) e ações do KenKen (pack-ready).

signal digit_pressed(digit: int)
signal undo_pressed
signal erase_pressed
signal notes_toggled(enabled: bool)
signal hint_pressed

const SessionScript = preload("res://games/kenken/logic/KenKenSession.gd")
const ICON_UNDO: Texture2D = preload("res://core/assets/icons/icon_undo.svg")
const ICON_ERASE: Texture2D = preload("res://core/assets/icons/icon_erase.svg")
const ICON_NOTES: Texture2D = preload("res://core/assets/icons/icon_notes.svg")
const ICON_HINT: Texture2D = preload("res://core/assets/icons/icon_hint.svg")

var _current_size: int = 0
var _undo_button: Button
var _erase_button: Button
var _notes_button: Button
var _hint_button: Button
var _digits_row: HBoxContainer
var _digit_buttons: Array[Button] = []
var _digit_labels: Array[Label] = []
var _count_labels: Array[Label] = []


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	_build_actions_row()
	_digits_row = HBoxContainer.new()
	_digits_row.add_theme_constant_override("separation", 12)
	add_child(_digits_row)
	_rebuild_digits(4)


func refresh(session: SessionScript, selected_cell: int, notes_mode: bool) -> void:
	var n: int = session.board_size() if session != null else 4
	if n != _current_size:
		_rebuild_digits(n)

	var game_over: bool = session == null or session.is_game_over()
	var locked_cell: bool = (
		session == null or selected_cell < 0 or session.is_cell_locked(selected_cell)
	)
	var can_erase: bool = (
		not game_over
		and not locked_cell
		and (session.values[selected_cell] != 0 or session.notes[selected_cell] != 0)
	)

	_undo_button.disabled = session == null or not session.can_undo()
	_erase_button.disabled = not can_erase

	var hints_rem: int = session.get_hints_remaining() if session != null else 0
	_hint_button.text = "Dica" if hints_rem < 0 else "Dica (%d)" % hints_rem
	_hint_button.disabled = game_over or hints_rem == 0
	_notes_button.disabled = game_over
	_notes_button.set_pressed_no_signal(notes_mode)
	_notes_button.theme_type_variation = &"PrimaryButton" if notes_mode else &""

	for i in range(n):
		var digit: int = i + 1
		var remaining: int = session.count_remaining_for_digit(digit) if session != null else n
		var completed: bool = remaining <= 0
		var btn: Button = _digit_buttons[i]
		btn.disabled = game_over or locked_cell or completed
		_digit_labels[i].modulate.a = 0.42 if btn.disabled else 1.0
		_count_labels[i].text = "✓" if completed else str(remaining)
		(
			_count_labels[i]
			. add_theme_color_override(
				"font_color",
				Color(0.14, 0.36, 0.20, 1.0) if completed else Color(0.45, 0.28, 0.14, 1.0),
			)
		)
		_count_labels[i].modulate.a = 0.55 if btn.disabled else 0.92


func get_digit_button(digit: int) -> Button:
	if digit < 1 or digit > _digit_buttons.size():
		return null
	return _digit_buttons[digit - 1]


func get_undo_button() -> Button:
	return _undo_button


func get_erase_button() -> Button:
	return _erase_button


func get_notes_button() -> Button:
	return _notes_button


func get_hint_button() -> Button:
	return _hint_button


func _build_actions_row() -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)

	_undo_button = _make_action_button("Desfazer", ICON_UNDO, "Desfazer última jogada")
	_erase_button = _make_action_button("Apagar", ICON_ERASE, "Apagar célula selecionada")
	_notes_button = _make_action_button("Notas", ICON_NOTES, "Alternar modo de anotações")
	_notes_button.toggle_mode = true
	_hint_button = _make_action_button("Dica", ICON_HINT, "Preencher uma célula por dica")
	_hint_button.theme_type_variation = &"PrimaryButton"

	row.add_child(_undo_button)
	row.add_child(_erase_button)
	row.add_child(_notes_button)
	row.add_child(_hint_button)

	var e1: Error = _undo_button.pressed.connect(func() -> void: undo_pressed.emit())
	var e2: Error = _erase_button.pressed.connect(func() -> void: erase_pressed.emit())
	var e3: Error = _notes_button.toggled.connect(func(on: bool) -> void: notes_toggled.emit(on))
	var e4: Error = _hint_button.pressed.connect(func() -> void: hint_pressed.emit())
	if e1 != OK or e2 != OK or e3 != OK or e4 != OK:
		push_warning("KenKenKeypad: falha ao conectar botões de ação.")


func _rebuild_digits(count: int) -> void:
	for child in _digits_row.get_children():
		_digits_row.remove_child(child)
		child.free()
	_digit_buttons.clear()
	_digit_labels.clear()
	_count_labels.clear()
	_current_size = count

	for digit in range(1, count + 1):
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(0, 128)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var vb: VBoxContainer = VBoxContainer.new()
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 0)
		btn.add_child(vb)

		var num_lbl: Label = Label.new()
		num_lbl.text = str(digit)
		num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num_lbl.add_theme_font_size_override("font_size", 46)
		num_lbl.add_theme_color_override("font_color", Color(0.14, 0.08, 0.04, 1.0))
		vb.add_child(num_lbl)

		var cnt_lbl: Label = Label.new()
		cnt_lbl.text = str(count)
		cnt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cnt_lbl.add_theme_font_size_override("font_size", 24)
		cnt_lbl.add_theme_color_override("font_color", Color(0.45, 0.28, 0.14, 1.0))
		vb.add_child(cnt_lbl)

		var err: Error = btn.pressed.connect(func() -> void: digit_pressed.emit(digit))
		if err != OK:
			push_warning("KenKenKeypad: falha ao conectar tecla %d." % digit)
		_digits_row.add_child(btn)
		_digit_buttons.append(btn)
		_digit_labels.append(num_lbl)
		_count_labels.append(cnt_lbl)


func _make_action_button(label_text: String, icon_tex: Texture2D, tip: String = "") -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.icon = icon_tex
	btn.expand_icon = true
	btn.tooltip_text = tip
	btn.custom_minimum_size = Vector2(0, 100)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 28)
	return btn

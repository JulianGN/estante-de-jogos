extends VBoxContainer
## Teclado numérico (1-9 em duas linhas com contagem restante) e botões de ação do Sudoku.

signal digit_pressed(digit: int)
signal undo_pressed
signal erase_pressed
signal notes_toggled(enabled: bool)
signal hint_pressed

const Types = preload("res://games/sudoku/logic/SudokuTypes.gd")
const SessionScript = preload("res://games/sudoku/logic/SudokuSession.gd")

var _undo_button: Button
var _erase_button: Button
var _notes_button: Button
var _hint_button: Button
var _digit_buttons: Array[Button] = []
var _digit_labels: Array[Label] = []
var _count_labels: Array[Label] = []


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	_build_actions_row()
	_build_digits_rows()


func refresh(session: SessionScript, selected_cell: int, notes_mode: bool) -> void:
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
	_hint_button.disabled = game_over
	_notes_button.disabled = game_over
	_notes_button.set_pressed_no_signal(notes_mode)
	_notes_button.text = "Notas"
	var target_var: StringName = &"PrimaryButton" if notes_mode else &""
	if _notes_button.theme_type_variation != target_var:
		_apply_button_variation(_notes_button, target_var)
	_notes_button.modulate = Color(1.0, 1.0, 1.0, 1.0)

	for i in range(Types.SIZE):
		var digit: int = i + 1
		var remaining: int = session.count_remaining_for_digit(digit) if session != null else 9
		var completed: bool = remaining <= 0
		var btn: Button = _digit_buttons[i]
		btn.disabled = game_over or locked_cell or completed
		_digit_labels[i].modulate.a = 0.35 if btn.disabled else 1.0
		_count_labels[i].text = "✓" if completed else str(remaining)
		_count_labels[i].modulate.a = 0.45 if btn.disabled else 0.90


func get_digit_button(digit: int) -> Button:
	if digit < 1 or digit > Types.SIZE or digit > _digit_buttons.size():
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
	row.add_theme_constant_override("separation", 10)
	add_child(row)

	_undo_button = _make_action_button("Desfazer")
	_erase_button = _make_action_button("Apagar")
	_notes_button = _make_action_button("Notas")
	_notes_button.toggle_mode = true
	_hint_button = _make_action_button("Dica")
	_apply_button_variation(_hint_button, &"PrimaryButton")

	row.add_child(_undo_button)
	row.add_child(_erase_button)
	row.add_child(_notes_button)
	row.add_child(_hint_button)

	var e1: Error = _undo_button.pressed.connect(func() -> void: undo_pressed.emit())
	var e2: Error = _erase_button.pressed.connect(func() -> void: erase_pressed.emit())
	var e3: Error = _notes_button.toggled.connect(func(on: bool) -> void: notes_toggled.emit(on))
	var e4: Error = _hint_button.pressed.connect(func() -> void: hint_pressed.emit())
	if e1 != OK or e2 != OK or e3 != OK or e4 != OK:
		push_warning("SudokuKeypad: falha ao conectar botões de ação.")


func _build_digits_rows() -> void:
	var row_top: HBoxContainer = HBoxContainer.new()
	row_top.add_theme_constant_override("separation", 10)
	add_child(row_top)

	var row_bottom: HBoxContainer = HBoxContainer.new()
	row_bottom.add_theme_constant_override("separation", 10)
	add_child(row_bottom)

	for d in range(1, Types.SIZE + 1):
		var btn: Button = _make_digit_button(d)
		if d <= 5:
			row_top.add_child(btn)
		else:
			row_bottom.add_child(btn)


func _make_digit_button(d: int) -> Button:
	var btn: Button = Button.new()
	btn.custom_minimum_size = Vector2(0, 104)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = "Inserir %d" % d
	_apply_compact_padding(btn)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 0)
	btn.add_child(vbox)

	var num_lbl: Label = Label.new()
	num_lbl.text = str(d)
	num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	num_lbl.add_theme_font_size_override("font_size", 48)
	num_lbl.add_theme_color_override("font_color", Color(0.14, 0.08, 0.04, 1.0))
	vbox.add_child(num_lbl)

	var count_lbl: Label = Label.new()
	count_lbl.text = "9"
	count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count_lbl.add_theme_font_size_override("font_size", 24)
	count_lbl.add_theme_color_override("font_color", Color(0.45, 0.28, 0.14, 1.0))
	vbox.add_child(count_lbl)

	var conn_err: Error = btn.pressed.connect(_on_digit_button_pressed.bind(d))
	if conn_err != OK:
		push_warning("SudokuKeypad: falha ao conectar dígito %d (%d)." % [d, conn_err])

	_digit_buttons.append(btn)
	_digit_labels.append(num_lbl)
	_count_labels.append(count_lbl)
	return btn


func _make_action_button(label_text: String) -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0, 92)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 32)
	_apply_compact_padding(btn)
	return btn


func _apply_button_variation(btn: Button, variation: StringName) -> void:
	for state_name: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		btn.remove_theme_stylebox_override(state_name)
	btn.theme_type_variation = variation
	_apply_compact_padding(btn)


func _apply_compact_padding(btn: Button) -> void:
	for state_name: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb: StyleBox = btn.get_theme_stylebox(state_name)
		if sb != null:
			var copy: StyleBox = sb.duplicate()
			copy.content_margin_left = 6.0
			copy.content_margin_right = 6.0
			copy.content_margin_top = 8.0
			copy.content_margin_bottom = 8.0
			btn.add_theme_stylebox_override(state_name, copy)


func _on_digit_button_pressed(digit: int) -> void:
	digit_pressed.emit(digit)

extends RefCounted
## Construtor da lista de fases curadas na galeria do Picross (pack-ready, sem class_name).

const PuzzleScript = preload("res://games/picross/logic/PicrossPuzzle.gd")
const Catalog = preload("res://games/picross/logic/PicrossCatalog.gd")
const MiniPreviewScript = preload("res://games/picross/ui/PicrossMiniPreview.gd")


static func populate(
	container: VBoxContainer,
	difficulty: CoreTypes.Difficulty,
	completed: Dictionary,
	on_select: Callable,
) -> void:
	if container == null:
		return
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()

	var levels: Array = Catalog.get_levels_for_difficulty(difficulty)
	for idx: int in range(levels.size()):
		var p: PuzzleScript = levels[idx] as PuzzleScript
		var is_done: bool = completed.has(p.id)
		var reveal_info: bool = is_done or difficulty == CoreTypes.Difficulty.EASY
		var row_box: HBoxContainer = HBoxContainer.new()
		row_box.mouse_filter = Control.MOUSE_FILTER_PASS
		row_box.add_theme_constant_override("separation", 12)

		var preview: MiniPreviewScript = MiniPreviewScript.new()
		preview.configure(p, is_done)
		row_box.add_child(preview)

		var title_text: String = p.title if reveal_info else "Desafio #%d" % (idx + 1)
		var subtitle: String = (
			"%d×%d • %s" % [p.width, p.height, p.category]
			if reveal_info
			else "%d×%d • Forma oculta" % [p.width, p.height]
		)
		if is_done:
			var info: Dictionary = completed[p.id] as Dictionary
			subtitle += " • ✓ %s" % CoreTypes.format_duration(int(info.get("best_time", 0)))

		var btn: Button = Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 96)
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		btn.text = "%s\n%s" % [title_text, subtitle]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 30)
		if is_done:
			btn.theme_type_variation = &"PrimaryButton"
		var err: Error = btn.pressed.connect(on_select.bind(p.id))
		if err != OK:
			push_warning("PicrossLevelsList: falha ao conectar botão da fase '%s'." % p.id)
		row_box.add_child(btn)
		container.add_child(row_box)

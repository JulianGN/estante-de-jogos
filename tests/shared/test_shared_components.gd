extends TestCase


func test_die_view_state_and_no_anim_roll() -> void:
	var die: DieView = DieView.new()
	die.animations_enabled = false
	die.set_state(5, false)
	assert_eq(die.value, 5)
	assert_false(die.is_used)
	assert_true(is_equal_approx(die.modulate.a, 1.0))

	die.set_state(5, true)
	assert_true(die.is_used)
	assert_true(die.modulate.a < 0.5)

	die.animate_roll(6)
	assert_eq(die.value, 6)
	die.free()


func test_dice_tray_normal_and_doubles_used_tracking() -> void:
	var tray: DiceTray = DiceTray.new()
	tray.animations_enabled = false

	tray.set_dice(PackedInt32Array([3, 5]), PackedInt32Array([5]), false)
	assert_eq(tray.get_die_count(), 2)
	assert_eq(tray.get_used_count(), 1)

	tray.set_dice(PackedInt32Array([4, 4, 4, 4]), PackedInt32Array([4, 4]), false)
	assert_eq(tray.get_die_count(), 4)
	assert_eq(tray.get_used_count(), 2)

	tray.set_dice(PackedInt32Array([4, 4, 4, 4]), PackedInt32Array(), false)
	assert_eq(tray.get_used_count(), 4)

	tray.clear_dice()
	assert_eq(tray.get_die_count(), 0)
	tray.free()


func test_piece_animator_handles_headless_and_tree_safely() -> void:
	var detached: Control = Control.new()
	assert_null(PieceAnimator.slide_control(detached, detached, Vector2.ZERO, Vector2(50, 50)))
	assert_null(PieceAnimator.pulse_control(detached, detached))
	detached.free()

	var host: Control = Control.new()
	var child: Control = Control.new()
	child.size = Vector2(40, 40)
	host.add_child(child)
	scene_tree.root.add_child(host)
	await scene_tree.process_frame

	var tw: Tween = PieceAnimator.slide_control(host, child, Vector2.ZERO, Vector2(120, 80), 0.05)
	assert_not_null(tw)
	await tw.finished
	assert_true(child.position.distance_to(Vector2(120, 80)) < 1.0)

	var pulse_tw: Tween = PieceAnimator.pulse_control(host, child, 1.1, 0.04)
	assert_not_null(pulse_tw)
	await pulse_tw.finished

	scene_tree.root.remove_child(host)
	host.free()
	await scene_tree.process_frame


func test_board_grid_drawer_enforces_min_width_and_layer_order() -> void:
	assert_eq(BoardGridDrawer.clamp_line_width(1.5), BoardGridDrawer.MIN_LINE_WIDTH)
	assert_eq(BoardGridDrawer.clamp_line_width(4.5), 4.5)

	var sudoku_rect: Rect2 = Rect2(Vector2(20, 20), Vector2(540, 540))
	var sudoku_bars: Array[Dictionary] = (
		BoardGridDrawer
		. compute_grid_bars(
			sudoku_rect,
			9,
			9,
			3,
			{"thin_width": 1.0},
		)
	)
	# 6 thin vert + 6 thin horiz + 2 major vert + 2 major horiz + 4 outer = 20 barras
	assert_eq(sudoku_bars.size(), 20)
	var seen_major: bool = false
	var seen_outer: bool = false
	for bar: Dictionary in sudoku_bars:
		assert_true(float(bar["width"]) >= BoardGridDrawer.MIN_LINE_WIDTH)
		var kind: String = str(bar["kind"])
		if kind == "thin":
			assert_false(seen_major)
			assert_false(seen_outer)
		elif kind == "major":
			seen_major = true
			assert_false(seen_outer)
		elif kind == "outer":
			seen_outer = true

	var picross_rect: Rect2 = Rect2(Vector2(40, 40), Vector2(350, 500))
	var picross_bars: Array[Dictionary] = (
		BoardGridDrawer
		. compute_grid_bars(
			picross_rect,
			7,
			10,
			5,
		)
	)
	# Colunas 1..6: 1 major (c=5), 5 thin. Linhas 1..9: 1 major (r=5), 8 thin. Outer: 4.
	assert_eq(picross_bars.size(), 19)
	for bar: Dictionary in picross_bars:
		assert_true(float(bar["width"]) >= BoardGridDrawer.MIN_LINE_WIDTH)

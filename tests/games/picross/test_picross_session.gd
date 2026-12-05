extends TestCase

const Types = preload("res://games/picross/logic/PicrossTypes.gd")
const PuzzleScript = preload("res://games/picross/logic/PicrossPuzzle.gd")
const Catalog = preload("res://games/picross/logic/PicrossCatalog.gd")
const SessionScript = preload("res://games/picross/logic/PicrossSession.gd")


func test_checked_mode_tracks_mistakes_and_auto_crosses_completed_line() -> void:
	var puzzle: PuzzleScript = Catalog.find_by_id("easy_heart")
	assert_not_null(puzzle)
	var session: SessionScript = (
		SessionScript
		. create(
			puzzle,
			CoreTypes.Difficulty.EASY,
			Types.RuleMode.CHECKED,
			true,
		)
	)

	# Linha 0 de easy_heart = ".#.#." -> (0,0) é erro
	var bad: Dictionary = session.apply_cell(0, 0, Types.ToolMode.FILL)
	assert_true(bool(bad["changed"]))
	assert_true(bool(bad["mistake"]))
	assert_eq(session.mistakes, 1)
	assert_eq(session.get_cell_state(0, 0), Types.CellState.CROSSED)

	# Desfazer não devolve erro perdido, e erro no mode checked não vai pro undo
	assert_false(session.can_undo())

	# Preenche (0,1) e (0,3) -> completa linha 0 e auto-marca X em (0,2) e (0,4)
	session.apply_cell(0, 1, Types.ToolMode.FILL)
	var done_row: Dictionary = session.apply_cell(0, 3, Types.ToolMode.FILL)
	assert_eq(done_row["completed_rows"], PackedInt32Array([0]))
	assert_eq(session.get_cell_state(0, 2), Types.CellState.CROSSED)
	assert_eq(session.get_cell_state(0, 4), Types.CellState.CROSSED)


func test_checked_mode_loses_on_three_mistakes() -> void:
	var puzzle: PuzzleScript = Catalog.find_by_id("easy_heart")
	var session: SessionScript = (
		SessionScript
		. create(
			puzzle,
			CoreTypes.Difficulty.EASY,
			Types.RuleMode.CHECKED,
			true,
		)
	)
	session.apply_cell(0, 0, Types.ToolMode.FILL)
	session.apply_cell(0, 2, Types.ToolMode.FILL)
	var third: Dictionary = session.apply_cell(0, 4, Types.ToolMode.FILL)
	assert_true(bool(third["status_changed"]))
	assert_eq(session.status, Types.MatchStatus.LOST)
	assert_true(session.is_game_over())


func test_free_mode_allows_arbitrary_toggles_and_stroke_undo() -> void:
	var puzzle: PuzzleScript = Catalog.find_by_id("easy_arrow")
	var session: SessionScript = (
		SessionScript
		. create(
			puzzle,
			CoreTypes.Difficulty.EASY,
			Types.RuleMode.FREE,
			false,
		)
	)

	session.begin_stroke()
	session.apply_cell(0, 0, Types.ToolMode.FILL, Types.CellState.FILLED)
	session.apply_cell(0, 1, Types.ToolMode.FILL, Types.CellState.FILLED)
	assert_true(session.commit_stroke())
	assert_eq(session.mistakes, 0)
	assert_eq(session.get_cell_state(0, 0), Types.CellState.FILLED)
	assert_eq(session.get_cell_state(0, 1), Types.CellState.FILLED)

	assert_true(session.undo())
	assert_eq(session.get_cell_state(0, 0), Types.CellState.EMPTY)
	assert_eq(session.get_cell_state(0, 1), Types.CellState.EMPTY)


func test_serialization_and_win_condition() -> void:
	var puzzle: PuzzleScript = Catalog.find_by_id("easy_arrow")
	var session: SessionScript = (
		SessionScript
		. create(
			puzzle,
			CoreTypes.Difficulty.EASY,
			Types.RuleMode.CHECKED,
			true,
		)
	)
	for r: int in range(puzzle.height):
		for c: int in range(puzzle.width):
			if puzzle.get_cell(r, c) == 1:
				session.apply_cell(r, c, Types.ToolMode.FILL)

	assert_eq(session.status, Types.MatchStatus.WON)
	assert_true(session.is_game_over())

	var saved: Dictionary = session.to_dict()
	var restored: SessionScript = SessionScript.from_dict(saved)
	assert_not_null(restored)
	assert_eq(restored.status, Types.MatchStatus.WON)
	assert_eq(restored.puzzle.id, "easy_arrow")


func test_title_reveal_hint_rules_by_difficulty() -> void:
	var easy_puzzle: PuzzleScript = Catalog.find_by_id("easy_heart")
	var easy_session: SessionScript = (
		SessionScript
		. create(
			easy_puzzle,
			CoreTypes.Difficulty.EASY,
		)
	)
	assert_true(easy_session.title_revealed)
	assert_false(easy_session.can_reveal_title_hint())

	var med_puzzle: PuzzleScript = Catalog.find_by_id("med_mushroom")
	var med_session: SessionScript = (
		SessionScript
		. create(
			med_puzzle,
			CoreTypes.Difficulty.MEDIUM,
		)
	)
	assert_false(med_session.title_revealed)
	assert_true(med_session.can_reveal_title_hint())
	assert_true(med_session.reveal_title_hint())
	assert_true(med_session.title_revealed)
	assert_eq(med_session.hints_used, 1)
	assert_false(med_session.reveal_title_hint())

	var restored: SessionScript = SessionScript.from_dict(med_session.to_dict())
	assert_not_null(restored)
	assert_true(restored.title_revealed)

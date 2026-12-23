extends TestCase

const Levels = preload("res://games/klotski/logic/KlotskiLevels.gd")
const Solver = preload("res://games/klotski/logic/KlotskiSolver.gd")


func test_all_catalog_levels_are_valid_solvable_and_match_par() -> void:
	var levels: Array[Dictionary] = Levels.get_all_levels()
	assert_eq(levels.size(), 12)
	for lvl: Dictionary in levels:
		var lid: String = str(lvl["id"])
		var state: RefCounted = Levels.build_state(lvl)
		assert_true(state.is_valid(), "Fase inválida: %s" % lid)

		var solved: Dictionary = Solver.solve(state)
		assert_true(bool(solved["solved"]), "Fase deve ser solúvel: %s" % lid)
		assert_eq(
			int(solved["par"]),
			int(lvl["par"]),
			"Par divergente na fase %s" % lid,
		)

		# Reproduz todos os movimentos retornados garantindo legalidade e vitória.
		var sim: RefCounted = state.clone()
		var moves: Array = solved["moves"] as Array
		for mv_var: Variant in moves:
			var mv: RefCounted = mv_var as RefCounted
			assert_not_null(mv)
			sim = sim.apply_move(mv)
			assert_not_null(sim, "Movimento inválido na solução de %s" % lid)
		assert_true(sim.is_won(), "Solução não levou à vitória em %s" % lid)


func test_find_hint_returns_optimal_legal_move() -> void:
	var lvl: Dictionary = Levels.find_level("easy_03_degrau")
	var state: RefCounted = Levels.build_state(lvl)
	var hint: Dictionary = Solver.find_hint(state)
	assert_true(bool(hint["found"]))
	assert_eq(int(hint["remaining_moves"]), int(lvl["par"]))
	assert_false(str(hint["explanation"]).is_empty())
	var mv: RefCounted = hint["move"] as RefCounted
	assert_true(state.is_legal_move(mv))

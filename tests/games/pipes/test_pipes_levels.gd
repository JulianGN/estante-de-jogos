extends TestCase

const Levels = preload("res://games/pipes/logic/PipesLevels.gd")


func test_all_catalog_levels_are_valid_unsolved_initially_and_solvable() -> void:
	var levels: Array[Dictionary] = Levels.get_all_levels()
	assert_eq(levels.size(), 12)
	for lvl: Dictionary in levels:
		var lid: String = str(lvl["id"])
		var state: RefCounted = Levels.build_state(lvl)
		assert_not_null(state, "Estado nulo em %s" % lid)
		assert_true(state.is_valid(), "Fase inválida: %s" % lid)
		assert_false(state.is_won(), "Fase não deve iniciar vencida: %s" % lid)
		var par: int = int(state.get_min_remaining_turns())
		assert_true(par > 0, "Par deve ser positivo em %s" % lid)

		# Aplica exatamente `par` dicas e garante vitória exata.
		var steps: int = 0
		var guard: int = 0
		while not state.is_won() and guard < 200:
			var hint: Dictionary = state.find_hint()
			assert_true(bool(hint["found"]), "Deve encontrar dica em %s" % lid)
			assert_true(state.rotate_cell(int(hint["cell_idx"]), 1))
			steps += 1
			guard += 1
		assert_true(state.is_won(), "Solução guiada por dicas falhou em %s" % lid)
		assert_eq(steps, par, "Soma das dicas deve coincidir com o Par em %s" % lid)

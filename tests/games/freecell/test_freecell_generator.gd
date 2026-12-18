extends TestCase

const Generator = preload("res://games/freecell/logic/FreeCellGenerator.gd")
const Types = preload("res://games/freecell/logic/FreeCellTypes.gd")


func test_generator_determinism_and_conservation() -> void:
	var deal_a: Dictionary = Generator.generate(CoreTypes.Difficulty.MEDIUM, 12345)
	var deal_b: Dictionary = Generator.generate(CoreTypes.Difficulty.MEDIUM, 12345)
	var deal_c: Dictionary = Generator.generate(CoreTypes.Difficulty.MEDIUM, 999)

	assert_eq(deal_a["tableau"], deal_b["tableau"], "Mesma semente deve gerar a mesma mesa.")
	assert_ne(deal_a["tableau"], deal_c["tableau"], "Sementes distintas devem variar a mesa.")
	assert_eq(int(deal_a["free_cell_count"]), 4)

	var hard_deal: Dictionary = Generator.generate(CoreTypes.Difficulty.HARD, 12345)
	assert_eq(int(hard_deal["free_cell_count"]), 3, "Difícil deve disponibilizar 3 células.")

	for diff in CoreTypes.all_difficulties():
		for seed_val: int in [1, 7, 42, 314]:
			var deal: Dictionary = Generator.generate(diff, seed_val)
			var tab: Array = deal["tableau"] as Array
			assert_eq(tab.size(), Types.TABLEAU_COUNT)
			var seen: PackedByteArray = PackedByteArray()
			seen.resize(Types.TOTAL_CARDS)
			var total: int = 0
			for col in range(Types.TABLEAU_COUNT):
				var pile: PackedInt32Array = tab[col] as PackedInt32Array
				var expected_size: int = 7 if col < 4 else 6
				assert_eq(pile.size(), expected_size, "Coluna deve respeitar 4x7 + 4x6.")
				for card_id in pile:
					assert_true(CardTypes.is_valid_card(card_id))
					assert_eq(seen[card_id], 0, "Nenhuma carta pode se repetir.")
					seen[card_id] = 1
					total += 1
			assert_eq(total, Types.TOTAL_CARDS)


func test_easy_deal_lifts_buried_aces() -> void:
	for seed_val in range(1, 20):
		var deal: Dictionary = Generator.generate(CoreTypes.Difficulty.EASY, seed_val)
		var tab: Array = deal["tableau"] as Array
		var buried_aces: int = 0
		for col in range(Types.TABLEAU_COUNT):
			var pile: PackedInt32Array = tab[col] as PackedInt32Array
			for pos in range(mini(2, pile.size())):
				if CardTypes.rank_of(pile[pos]) == CardTypes.RANK_ACE:
					buried_aces += 1
		assert_eq(buried_aces, 0, "Modo Fácil não deve deixar Ases nas duas primeiras posições.")

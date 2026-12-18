extends RefCounted
## Gerador determinístico de distribuições do FreeCell (pack-ready, sem class_name).

const Types = preload("res://games/freecell/logic/FreeCellTypes.gd")


static func generate(difficulty: CoreTypes.Difficulty, seed_value: int) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = maxi(1, seed_value)

	var deck: PackedInt32Array = CardTypes.shuffle_cards(CardTypes.create_standard_deck(1), rng)
	var tableau: Array[PackedInt32Array] = []
	for _c in range(Types.TABLEAU_COUNT):
		tableau.append(PackedInt32Array())

	for i in range(deck.size()):
		var col: int = i % Types.TABLEAU_COUNT
		var pile: PackedInt32Array = tableau[col]
		pile.append(deck[i])
		tableau[col] = pile

	if Types.uses_friendly_deal(difficulty):
		_lift_low_aces(tableau)

	return {
		"difficulty": int(difficulty),
		"seed": maxi(1, seed_value),
		"free_cell_count": Types.free_cell_count_for(difficulty),
		"tableau": tableau,
	}


## Move Ases enterrados nas posições inferiores para perto do topo no modo Fácil.
static func _lift_low_aces(tableau: Array[PackedInt32Array]) -> void:
	for col in range(Types.TABLEAU_COUNT):
		var pile: PackedInt32Array = tableau[col]
		for pos in range(mini(2, pile.size())):
			var ace_card: int = pile[pos]
			if CardTypes.rank_of(ace_card) != CardTypes.RANK_ACE:
				continue
			var swapped: bool = false
			for target_col in range(Types.TABLEAU_COUNT):
				var same_col: bool = target_col == col
				var target_pile: PackedInt32Array = pile if same_col else tableau[target_col]
				var start_top: int = maxi(2, target_pile.size() - 2)
				for t_pos in range(target_pile.size() - 1, start_top - 1, -1):
					var cand: int = target_pile[t_pos]
					if CardTypes.rank_of(cand) > 2:
						pile[pos] = cand
						if same_col:
							pile[t_pos] = ace_card
						else:
							target_pile[t_pos] = ace_card
							tableau[target_col] = target_pile
						swapped = true
						break
				if swapped:
					break
		tableau[col] = pile

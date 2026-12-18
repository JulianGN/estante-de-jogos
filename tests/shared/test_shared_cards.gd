extends TestCase


func test_card_types_deck_labels_colors_and_deterministic_shuffle() -> void:
	var deck: PackedInt32Array = CardTypes.create_standard_deck(1)
	assert_eq(deck.size(), CardTypes.DECK_SIZE)

	var seen: Dictionary = {}
	for card_id in deck:
		assert_true(CardTypes.is_valid_card(card_id))
		assert_false(seen.has(card_id), "Carta %d duplicada." % card_id)
		seen[card_id] = true
	assert_eq(seen.size(), 52)

	var double_deck: PackedInt32Array = CardTypes.create_standard_deck(2)
	assert_eq(double_deck.size(), 104)

	var ace_spades: int = CardTypes.make_card(CardTypes.Suit.SPADES, 1)
	var king_hearts: int = CardTypes.make_card(CardTypes.Suit.HEARTS, 13)
	var ten_clubs: int = CardTypes.make_card(CardTypes.Suit.CLUBS, 10)
	var queen_diamonds: int = CardTypes.make_card(CardTypes.Suit.DIAMONDS, 12)

	assert_eq(CardTypes.card_label(ace_spades), "A♠")
	assert_eq(CardTypes.card_label(king_hearts), "K♥")
	assert_eq(CardTypes.card_label(ten_clubs), "10♣")
	assert_eq(CardTypes.card_label(queen_diamonds), "Q♦")
	assert_true(CardTypes.is_opposite_color(ace_spades, king_hearts))
	assert_true(CardTypes.is_opposite_color(ten_clubs, queen_diamonds))
	assert_false(CardTypes.is_opposite_color(ace_spades, ten_clubs))
	assert_false(CardTypes.is_opposite_color(king_hearts, queen_diamonds))
	assert_eq(CardTypes.make_card(CardTypes.Suit.SPADES, 0), -1)
	assert_eq(CardTypes.make_card(CardTypes.Suit.SPADES, 14), -1)

	var rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_a.seed = 4242
	var rng_b: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_b.seed = 4242
	var shuffled_a: PackedInt32Array = CardTypes.shuffle_cards(deck, rng_a)
	var shuffled_b: PackedInt32Array = CardTypes.shuffle_cards(deck, rng_b)
	assert_eq(shuffled_a, shuffled_b, "Embaralhamento com mesma semente deve ser determinístico.")
	assert_true(shuffled_a != deck)


func test_card_drawer_renders_without_errors() -> void:
	var canvas: Control = Control.new()
	canvas.size = Vector2(200, 300)
	scene_tree.root.add_child(canvas)
	var font: Font = canvas.get_theme_default_font()
	var err: Error = canvas.draw.connect(
		func() -> void:
			(
				CardDrawer
				. draw_card_face(
					canvas,
					Rect2(10, 10, 80, 114),
					CardTypes.make_card(CardTypes.Suit.HEARTS, 13),
					font,
					CardDrawer.COLOR_SELECT_GOLD,
					true,
				)
			)
			CardDrawer.draw_card_back(canvas, Rect2(100, 10, 80, 114))
			CardDrawer.draw_empty_slot(
				canvas, Rect2(10, 140, 80, 114), font, "A", int(CardTypes.Suit.SPADES)
			)
	)
	assert_eq(err, OK)
	canvas.queue_redraw()
	await scene_tree.process_frame
	scene_tree.root.remove_child(canvas)
	canvas.free()
	await scene_tree.process_frame

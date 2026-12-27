extends SceneTree
## Checks the game-state and UCI helpers. Run:
##   godot4 --headless --path . --script res://tests/test_api.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	print(("   ok   " if cond else "  FAIL  ") + label)
	if not cond:
		failures += 1


func _init() -> void:
	var e := ChessEngine.new()

	e.set_board_to_fen(ChessEngine.STARTING_FEN)
	check(e.get_legal_moves_uci().size() == 20, "20 legal moves from the start")
	check(e.get_game_state() == ChessEngine.GameState.ONGOING, "start position is ongoing")
	check(not e.play_uci("e2e5"), "illegal move rejected")
	check(e.get_fen_string() == ChessEngine.STARTING_FEN, "rejected move leaves board unchanged")

	# Fool's mate.
	for m in ["f2f3", "e7e5", "g2g4", "d8h4"]:
		check(e.play_uci(m), "plays " + m)
	check(e.is_in_check(), "white is in check")
	check(e.get_game_state() == ChessEngine.GameState.CHECKMATE, "fool's mate is checkmate")

	# Stalemate: black king a8, white queen b6, white king c1, black to move.
	e.set_board_to_fen("k7/8/1Q6/8/8/8/8/2K5 b - - 0 1")
	check(e.get_game_state() == ChessEngine.GameState.STALEMATE, "stalemate detected")

	# Fifty-move rule.
	e.set_board_to_fen("k7/8/8/8/8/8/8/K6R w - - 100 80")
	check(e.get_game_state() == ChessEngine.GameState.FIFTY_MOVE_DRAW, "fifty-move draw detected")

	# Castling through the UCI position command moves the rook too.
	e.receive_uci_message("position startpos moves e2e4 e7e5 g1f3 b8c6 f1c4 g8f6 e1g1")
	check(e.get_fen_string().begins_with("r1bqkb1r/pppp1ppp/2n2n2/4p3/2B1P3/5N2/PPPP1PPP/RNBQ1RK1 b kq"), "castling via UCI moves king and rook")

	# En passant through UCI removes the captured pawn.
	e.receive_uci_message("position startpos moves e2e4 a7a6 e4e5 d7d5 e5d6")
	check(e.get_fen_string().begins_with("rnbqkbnr/1pp1pppp/p2P4/8/8/8/PPPP1PPP/RNBQKBNR b"), "en passant via UCI captures the pawn")

	# Promotion.
	e.set_board_to_fen("8/P6k/8/8/8/8/8/K7 w - - 0 1")
	check(e.play_uci("a7a8n"), "under-promotion to a knight")
	check(e.get_fen_string().begins_with("N7/7k"), "knight placed on a8")

	e.free()
	print("ALL CHECKS PASSED" if failures == 0 else "%d CHECK(S) FAILED" % failures)
	quit(1 if failures else 0)

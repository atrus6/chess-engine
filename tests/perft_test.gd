extends Node
## Small perft smoke test: runs the standard starting position through the
## engine's public API (generate_legal_moves/play_move/get_fen_string/
## set_board_to_fen, via count_positions()) and checks the totals against
## the well-known correct node counts.
##
## For the broader suite covering castling, en passant, promotions, pins,
## and FEN round-tripping across many tricky positions, see fen_test.tscn.

## Depth 5+ takes minutes in GDScript; raise MAX_DEPTH for a deeper check.
const MAX_DEPTH = 4
const EXPECTED_NODES = [20, 400, 8902, 197281, 4865609, 119060324, 3195901860,  84998978956] # index 0 = depth 1

var engine := ChessEngine.new()

func _ready() -> void:
	add_child(engine)
	engine.set_board_to_fen(ChessEngine.STARTING_FEN)

	var all_ok := true
	for depth in range(1, MAX_DEPTH + 1):
		var expected: int = EXPECTED_NODES[depth - 1]
		var start_ms := Time.get_ticks_msec()
		var nodes := engine.count_positions(depth)
		var elapsed := (Time.get_ticks_msec() - start_ms) / 1000.0
		var ok := nodes == expected

		all_ok = all_ok and ok
		print("perft(%d) = %-8d expected %-8d %s  (%.2fs)" % [
			depth, nodes, expected, "OK" if ok else "MISMATCH", elapsed
		])

	print("\n%s" % ("All depths matched." if all_ok else "Mismatch found above."))
	get_tree().quit(0 if all_ok else 1)

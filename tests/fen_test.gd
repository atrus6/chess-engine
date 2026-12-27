extends Node
## Regression suite for known-difficult FEN positions.
##
## Each position below is checked two ways:
##   1. Perft: generate_legal_moves()/play_move() are run to a shallow depth
##      and the total node count is compared against values independently
##      verified with python-chess. These positions are the standard
##      chessprogramming.org perft suite plus a few hand-picked edge cases
##      (en passant discovered check, en passant pin, double check) that are
##      known to trip up naive move generators.
##   2. FEN round-trip: set_board_to_fen() -> get_fen_string() is compared
##      field by field against the input, to catch serialization bugs
##      separately from move-generation bugs.
##
## Run this scene directly (e.g. `godot4 --headless res://tests/fen_test.tscn`).
## Exit code is 0 if everything passed, 1 otherwise.

var engine := ChessEngine.new()

class PerftCase:
	var name: String
	var fen: String
	var expected: Array # expected[i] = node count at depth i+1
	func _init(n: String, f: String, e: Array) -> void:
		name = n
		fen = f
		expected = e

class FenCase:
	var name: String
	var fen: String
	func _init(n: String, f: String) -> void:
		name = n
		fen = f

var perft_cases: Array[PerftCase] = [
	PerftCase.new(
		"Start position",
		"rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
		[20, 400, 8902]),
	PerftCase.new(
		"Kiwipete (castling both sides, near-term en passant/promotions)",
		"r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
		[48, 2039, 97862]),
	PerftCase.new(
		"Position 3 (bare kings/rooks endgame, en passant heavy)",
		"8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1",
		[14, 191, 2812, 43238]),
	PerftCase.new(
		"Position 4 (promotions, white in check, asymmetric castling)",
		"r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1",
		[6, 264, 9467]),
	PerftCase.new(
		"Position 4 mirrored",
		"r2q1rk1/pP1p2pp/Q4n2/bbp1p3/Np6/1B3NBn/pPPP1PPP/R3K2R b KQ - 0 1",
		[6, 264, 9467]),
	PerftCase.new(
		"Position 5 (castling KQ only, nonzero move counters)",
		"rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8",
		[44, 1486, 62379]),
	PerftCase.new(
		"Position 6 (complex middlegame, no castling rights left)",
		"r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P1b1/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10",
		[46, 2079, 89890]),
	PerftCase.new(
		"En passant discovered check (ep capture must be illegal)",
		"8/8/8/8/k2Pp2Q/8/8/3K4 b - d3 0 1",
		[6, 136, 863]),
	PerftCase.new(
		"En passant pin (ep capture legal, no discovered check)",
		"8/8/8/1k6/2Pp4/8/8/4K2R b K c3 0 1",
		[9, 140, 891]),
	PerftCase.new(
		"Double check (only the king may move)",
		"4k3/8/8/8/B7/8/8/4R1K1 b - - 0 1",
		[3, 72, 246]),
]

var fen_roundtrip_cases: Array[FenCase] = [
	FenCase.new("Asymmetric castling rights + nonzero clocks",
		"r3k2r/8/8/8/8/8/8/R3K2R w Kq - 5 12"),
	FenCase.new("En passant target square present",
		"4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1"),
	FenCase.new("Black-only castling, kingside only",
		"r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1"),
	FenCase.new("White-only castling, both sides, move counters",
		"rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8"),
]

const FEN_FIELD_NAMES = [
	"piece placement", "side to move", "castling rights",
	"en passant", "halfmove clock", "fullmove number",
]

var perft_pass := 0
var perft_total := 0
var fen_pass := 0
var fen_total := 0

func _ready() -> void:
	add_child(engine)
	run_perft_suite()
	run_fen_roundtrip_suite()
	var all_ok := print_summary()
	get_tree().quit(0 if all_ok else 1)

# Captures everything play_move() mutates, without touching the engine's own
# (FEN-string-based) save/restore path, so perft failures here can only come
# from generate_legal_moves()/play_move() themselves.
func snapshot_state() -> Dictionary:
	return {
		"board": engine.board.duplicate(),
		"color_to_play": engine.color_to_play,
		"castling_rights": engine.castling_rights.duplicate(true),
		"en_passant_square": engine.en_passant_square,
	}

func restore_state(state: Dictionary) -> void:
	engine.board = state["board"].duplicate()
	engine.color_to_play = state["color_to_play"]
	engine.castling_rights = state["castling_rights"].duplicate(true)
	engine.en_passant_square = state["en_passant_square"]
	engine.board_to_bitstrings()

var king_missing_hit := false

# generate_legal_moves() indexes pregen tables by trailing_zeroes(king bitboard);
# if the side to move has no king on the board it returns 64 and the engine
# crashes with an out-of-bounds array read. That only happens if some earlier
# "legal" move actually left (or walked into) the king being captured, so
# treat it as a distinct, loudly-reported engine bug instead of letting the
# raw engine stack trace spam the output.
func king_on_board_for_side_to_move() -> bool:
	var has_king: bool = engine.piece_bitboards[engine.color_to_play | ChessPiece.KING] != 0
	if not has_king and not king_missing_hit:
		king_missing_hit = true
		push_error("ENGINE BUG: side to move has no king on the board (it was captured). " +
			"This means an earlier move was wrongly generated as legal while leaving the " +
			"king in check. Aborting this branch instead of crashing generate_legal_moves().")
	return has_king

func perft(depth: int) -> int:
	if depth == 0:
		return 1
	if not king_on_board_for_side_to_move():
		return 0
	var nodes := 0
	for move in engine.generate_legal_moves():
		var state := snapshot_state()
		engine.play_move(move)
		nodes += perft(depth - 1)
		restore_state(state)
	return nodes

func divide(depth: int) -> Array:
	var rows := []
	if not king_on_board_for_side_to_move():
		return rows
	for move in engine.generate_legal_moves():
		var state := snapshot_state()
		engine.play_move(move)
		var n := perft(depth - 1)
		restore_state(state)
		rows.append([move.to_string(), n])
	rows.sort_custom(func(a, b): return a[0] < b[0])
	return rows

func run_perft_suite() -> void:
	print("########## PERFT SUITE ##########\n")
	for test_case in perft_cases:
		engine.set_board_to_fen(test_case.fen)
		king_missing_hit = false
		print("=== %s ===" % test_case.name)
		print("FEN: %s" % test_case.fen)

		var first_failed_depth := -1
		for i in range(test_case.expected.size()):
			var depth := i + 1
			var expected: int = test_case.expected[i]
			var start_ms := Time.get_ticks_msec()
			var actual := perft(depth)
			var elapsed := (Time.get_ticks_msec() - start_ms) / 1000.0

			perft_total += 1
			if actual == expected:
				perft_pass += 1
				print("  depth %d: PASS  nodes=%d  (%.2fs)" % [depth, actual, elapsed])
			else:
				if first_failed_depth == -1:
					first_failed_depth = depth
				print("  depth %d: FAIL  expected=%d  actual=%d  diff=%d  (%.2fs)" % [
					depth, expected, actual, actual - expected, elapsed])

		if first_failed_depth != -1:
			print("  -- move breakdown at depth %d (first failing depth) --" % first_failed_depth)
			for row in divide(first_failed_depth):
				print("    %s: %d" % [row[0], row[1]])
		print("")

func run_fen_roundtrip_suite() -> void:
	print("\n########## FEN ROUND-TRIP CHECK ##########")
	print("Parses each FEN with set_board_to_fen(), re-serializes with get_fen_string(),")
	print("and compares the result field by field against the input.\n")

	for test_case in fen_roundtrip_cases:
		engine.set_board_to_fen(test_case.fen)
		var round_tripped := engine.get_fen_string()
		var expected_fields := test_case.fen.split(" ")
		var actual_fields := round_tripped.split(" ")

		print("--- %s ---" % test_case.name)
		print("  in:  %s" % test_case.fen)
		print("  out: %s" % round_tripped)

		for i in range(FEN_FIELD_NAMES.size()):
			fen_total += 1
			var expected: String = expected_fields[i] if i < expected_fields.size() else "<missing>"
			var actual: String = actual_fields[i] if i < actual_fields.size() else "<missing>"
			if expected == actual:
				fen_pass += 1
			else:
				print("    [%s] FAIL  expected='%s'  actual='%s'" % [FEN_FIELD_NAMES[i], expected, actual])
		print("")

func print_summary() -> bool:
	print("\n########## SUMMARY ##########")
	print("Perft:             %d/%d passed" % [perft_pass, perft_total])
	print("FEN round-trip:    %d/%d fields matched" % [fen_pass, fen_total])
	var all_ok := perft_pass == perft_total and fen_pass == fen_total
	print("Overall: %s" % ("PASS" if all_ok else "FAIL"))
	return all_ok

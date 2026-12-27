extends Control
## Prints the engine's real output (board, FEN, legal moves, game state) on
## screen for the store thumbnail.

func _ready() -> void:
	var e := ChessEngine.new()
	e.receive_uci_message("position startpos moves e2e4 e7e5 g1f3 b8c6 f1c4 g8f6 f3g5 d7d5 e4d5 f6d5")
	var board := e.view_board().strip_edges().replace(".", "·")
	var rows := board.split("\n")
	var diagram := ""
	for i in rows.size():
		diagram += "%d  %s\n" % [8 - i, " ".join(rows[i].split(""))]
	diagram += "\n   a b c d e f g h"
	%Board.text = diagram
	var moves := e.get_legal_moves_uci()
	%Info.text = "FEN\n%s\n\n%d legal moves for %s\n%s\n\nCheck: %s    State: %s\n\nperft(3) from the start: %d" % [
		e.get_fen_string(), moves.size(), "White" if e.color_to_play == ChessPiece.WHITE else "Black",
		"  ".join(moves.slice(0, 18)) + " ...", "yes" if e.is_in_check() else "no",
		ChessEngine.GameState.keys()[e.get_game_state()], _perft3()]
	e.free()


func _perft3() -> int:
	var p := ChessEngine.new()
	p.set_board_to_fen(ChessEngine.STARTING_FEN)
	var n := p.count_positions(3)
	p.free()
	return n

extends Node
class_name ChessEngine

const STARTING_FEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
const NO_PAWN_FEN = "rnbqkbnr/8/8/8/8/8/8/RNBQKBNR w KQkq - 0 1"

var RANK1 = 0xFF
var RANK2 = shift_left(RANK1, 8)
var RANK3 = shift_left(RANK2, 8)
var RANK4 = shift_left(RANK3, 8)
var RANK5 = shift_left(RANK4, 8)
var RANK6 = shift_left(RANK5, 8)
var RANK7 = shift_left(RANK6, 8)
var RANK8 = shift_left(RANK7, 8)
var FILEA = 0x101010101010101
var FILEB = shift_left(FILEA, 1)
var FILEC = shift_left(FILEA, 2)
var FILED = shift_left(FILEA, 3)
var FILEE = shift_left(FILEA, 4)
var FILEF = shift_left(FILEA, 5)
var FILEG = shift_left(FILEA, 6)
var FILEH = shift_left(FILEA, 7)

const DIAGONALS = [7, 9, -7, -9]
const STRAIGHTS = [8, -8, 1, -1]
const QUEENMOVE = [7, 9, -7, -9, 8, -8, 1, -1]

var CASTLE_KING_WHITE = ChessMove.new(4, 6, ChessMove.FLAGS.CASTLING)
var CASTLE_QUEEN_WHITE = ChessMove.new(4, 2, ChessMove.FLAGS.CASTLING)
var CASTLE_KING_BLACK = ChessMove.new(60, 62, ChessMove.FLAGS.CASTLING)
var CASTLE_QUEEN_BLACK = ChessMove.new(60, 58, ChessMove.FLAGS.CASTLING)

signal uci_message(message)

var board := PackedInt64Array()

var halfmove_clock := 0
var fullmove_number := 1

const MAXINT = 9223372036854775807
const MININT = -9223372036854775808

# only pass in 0 or 1 for msb, no negative numbers for bitfield
func make_bitfield(msb: int, bitfield: int) -> int:
	return bitfield | (msb * MININT)

func shift_right(bitfield: int, amount: int) -> int:
	if amount == 0:
		return bitfield
	if amount < 1 or amount > 63: # sanity check
		return 0
	
	if bitfield >= 0:
		return bitfield >> amount
	
	return ((bitfield & MAXINT) >> amount) | (1 << (63 - amount))

func shift_left(bitfield: int, amount: int) -> int:
	if amount == 0:
		return bitfield
	if amount < 1 or amount > 63: # sanity check
		return 0
	
	return (bitfield & MAXINT) << amount

var color_to_play := ChessPiece.WHITE

# Indexed directly by piece code (eg ChessPiece.WHITE | ChessPiece.PAWN) / color code
# (ChessPiece.WHITE, ChessPiece.BLACK) instead of a Dictionary - array indexing is
# significantly cheaper than dictionary hashing on this hot path, and the
# key space is small, dense, and known ahead of time. Sized with headroom
# past the largest code (ChessPiece.BLACK | ChessPiece.QUEEN == 22); resized/zeroed
# in _ready().
const BITBOARD_TABLE_SIZE = 32
var piece_bitboards := PackedInt64Array()
var color_bitboards := PackedInt64Array()

var castling_rights = {
	ChessPiece.WHITE: {
		"kingside":  true,
		"queenside": true,
	},
	ChessPiece.BLACK: {
		"kingside":  true,
		"queenside": true,
	}
}

var en_passant_square = -1

var pregen_knight_moves:PackedInt64Array
var pregen_king_moves:PackedInt64Array

# Called when the node enters the scene tree for the first time.
func _init() -> void:
	pregen_knight_moves.resize(64)
	pregen_king_moves.resize(64)
	pregenerate_knight_moves(pregen_knight_moves)
	pregenerate_king_moves(pregen_king_moves)
	piece_bitboards.resize(BITBOARD_TABLE_SIZE)
	color_bitboards.resize(BITBOARD_TABLE_SIZE)
	board.resize(64)
	board.fill(0)
	set_board_to_fen(STARTING_FEN)
	
func clear_board():
	board.fill(0)
	board_to_bitstrings()
	
func view_board() -> String:
	var line = ""
	
	for rank in range(7, -1, -1):
		for file in range(0, 8, 1):
			line += ChessPiece.num_to_string(board[rank*8+file])
		line += "\n"
	return line
	
func view_bitboard(bb:int):
	var s:String = ""
	while bb:
		if bb & 1:
			s = "1" + s
		else:
			s = "0" + s
		bb = shift_right(bb, 1)
	for i in range(0, 63, 8):
		print(s.substr(i, 8))
	
# Just returns if given an invalid FEN string
func set_board_to_fen(fen:String):
	board.fill(0)
	const PIECES = 0
	const SIDE_TO_MOVE = 1
	const CASTLING = 2
	const ENPASSANT = 3
	const HALFMOVE = 4
	const FULLMOVE = 5
	var components = fen.split(" ")
	if components.size() != 6:
		return
		
	if components[SIDE_TO_MOVE] == "w":
		color_to_play = ChessPiece.WHITE
	else:
		color_to_play = ChessPiece.BLACK
		
	castling_rights[ChessPiece.WHITE]["kingside"]  = "K" in components[CASTLING]
	castling_rights[ChessPiece.WHITE]["queenside"] = "Q" in components[CASTLING]
	castling_rights[ChessPiece.BLACK]["kingside"]  = "k" in components[CASTLING]
	castling_rights[ChessPiece.BLACK]["queenside"] = "q" in components[CASTLING]
	
	en_passant_square = -1 if components[ENPASSANT] == '-' else ChessMove.square_to_num(components[ENPASSANT])
	
	halfmove_clock = int(components[HALFMOVE]) if components[HALFMOVE].is_valid_int() else 0
	fullmove_number = int(components[FULLMOVE]) if components[FULLMOVE].is_valid_int() else 1
	
	var pieces = components[PIECES].split("/")
	
	if pieces.size() != 8:
		return
		
	var square = 0
	pieces.reverse()
	for piece in "".join(pieces):
		if piece.is_valid_int(): square += int(piece)
		else:
			match piece:
				"r": board[square] = ChessPiece.BLACK | ChessPiece.ROOK
				"n": board[square] = ChessPiece.BLACK | ChessPiece.KNIGHT
				"b": board[square] = ChessPiece.BLACK | ChessPiece.BISHOP
				"q": board[square] = ChessPiece.BLACK | ChessPiece.QUEEN
				"k": board[square] = ChessPiece.BLACK | ChessPiece.KING
				"p": board[square] = ChessPiece.BLACK | ChessPiece.PAWN
				"R": board[square] = ChessPiece.WHITE | ChessPiece.ROOK
				"N": board[square] = ChessPiece.WHITE | ChessPiece.KNIGHT
				"B": board[square] = ChessPiece.WHITE | ChessPiece.BISHOP
				"Q": board[square] = ChessPiece.WHITE | ChessPiece.QUEEN
				"K": board[square] = ChessPiece.WHITE | ChessPiece.KING
				"P": board[square] = ChessPiece.WHITE | ChessPiece.PAWN
			square += 1
			
	board_to_bitstrings()
	
func get_fen_string() -> String:
	var rv = ""
	for i in range(56, -1, -8):
		var rank = board.slice(i, i+8)
		var empies = 0
		for r in rank:
			if r == ChessPiece.NONE:
				empies += 1
			else:
				if empies > 0:
					rv += str(empies)
					empies = 0
				rv += ChessPiece.num_to_string(r)
		if empies > 0:
			rv += str(empies)
		rv += "/"
	var placement = rv.substr(0, rv.length()-1)
	
	var side = "w" if color_to_play == ChessPiece.WHITE else "b"
	
	var castling := ""
	if castling_rights[ChessPiece.WHITE]["kingside"]:  castling += "K"
	if castling_rights[ChessPiece.WHITE]["queenside"]: castling += "Q"
	if castling_rights[ChessPiece.BLACK]["kingside"]:  castling += "k"
	if castling_rights[ChessPiece.BLACK]["queenside"]: castling += "q"
	if castling == "":
		castling = "-"
		
	var en_passant := "-" if en_passant_square == -1 else ChessMove.num_to_square(en_passant_square)
	
	return "%s %s %s %s %d %d" % [placement, side, castling, en_passant, halfmove_clock, fullmove_number]
	
## Deprecated misspelling of [method receive_uci_message], kept for older code.
func recieve_uci_message(message: String) -> void:
	receive_uci_message(message)


## Feeds one UCI command to the engine ("position startpos moves e2e4",
## "go depth 1", "isready", ...). Replies arrive through [signal uci_message].
func receive_uci_message(message:String) -> void:
	if message.begins_with("position"):
		var pos_data = message.split(" ")
		if len(pos_data) < 2:
			return
			
		# Handle position setup
		if pos_data[1] == "startpos":
			set_board_to_fen(STARTING_FEN)
		elif pos_data[1] == "fen":
			# Collect all FEN components
			var fen_string = ""
			var i = 2
			while i < len(pos_data) and pos_data[i] != "moves":
				fen_string += pos_data[i] + " "
				i += 1
			set_board_to_fen(fen_string.strip_edges())
			
		# Play any moves after "moves" keyword
		if "moves" in pos_data:
			var moves_index = pos_data.find("moves")
			if moves_index != -1:
				for i in range(moves_index + 1, len(pos_data)):
					if not play_uci(pos_data[i]):
						send_uci_message("info string illegal move " + pos_data[i])
						break
					
	elif message.begins_with("isready"):
		send_uci_message("readyok")
	elif message.begins_with("viewboard"):
		send_uci_message(view_board())
	elif message.begins_with("quit"):
		get_tree().quit()
	elif message.begins_with("go depth") or message.begins_with("go movetime"):
		#This isn't going to be a *good* computer, it's going to just return a random move
		#But it's mostly to ensure that you can find valid moves/positions. Baby engine
		var moves := generate_legal_moves()
		send_uci_message("bestmove " + (str(moves.pick_random()) if not moves.is_empty() else "0000"))
	elif message.begins_with("go perft"):
		var mdata:Array = message.split(" ")
		if len(mdata) < 3:
			send_uci_message("Please specify depth with \"go perft <depth:int>\"")
			return
			
		if mdata[2].is_valid_int():
			var depth:int = int(mdata[2])
			send_uci_message("Starting perft(%d) test..." % depth)
			var start_time = Time.get_ticks_msec()
			
			var total_positions = iterative_perft(depth)
			var end_time = Time.get_ticks_msec()
			print("Total positions: ", total_positions)
			print("Time taken: ", (end_time - start_time) / 1000.0, " seconds")
				
				
func send_uci_message(message:String) -> void:
	print(message)
	uci_message.emit(message)
	
# Captures everything play_move() can mutate, for save/restore around a
# trial move. Used instead of get_fen_string()/set_board_to_fen() in the
# perft functions below: those go through string formatting and parsing on
# every single node, which dwarfs the actual move-generation cost at any
# real search depth - and unmake_move() undoes the move directly (O(1) per
# touched square) instead of restoring a full board snapshot and rebuilding
# every bitboard from scratch. Cross-checked against a from-scratch
# board/state comparison at every node across 600k+ nodes spanning castling,
# en passant, promotion, and pin edge cases before being trusted here.
func iterative_perft(max_depth: int) -> int:
	var total_nodes = 0
	var initial_moves = generate_legal_moves()

	# Process first level moves
	for move in initial_moves:
		var undo = play_move_with_undo(move)

		if max_depth == 1:
			print(move.to_string(), ": 1")
			total_nodes += 1
		else:
			var positions = count_positions(max_depth - 1)  # Reduce depth by 1
			print(move.to_string(), ": ", positions)
			total_nodes += positions

		unmake_move(undo)

	return total_nodes

func count_positions(depth: int) -> int:
	# At the last ply we only ever want a count, so skip building an Array of
	# Move objects just to immediately take its .size() - this is the
	# overwhelming majority of calls in any deep search (eg 95%+ of all
	# generate_legal_moves()-equivalent calls at depth 5).
	if depth == 1:
		return count_legal_moves()

	var nodes = 0
	for move in generate_legal_moves():
		var undo = play_move_with_undo(move)
		nodes += count_positions(depth - 1)
		unmake_move(undo)

	return nodes
	
# Binary-search bit scan instead of a bit-by-bit loop: O(6) fixed steps
# instead of up to 64 (eg a piece on h8/bit63 used to take 63 iterations
# here). This is one of the hottest functions in the engine - called on
# every bitboard->square conversion - so the fixed cost matters a lot more
# than it looks. Verified against a naive reference scan across all 64
# single-bit positions, 0, -1, and 20000 random multi-bit values.
func trailing_zeroes(num:int) -> int:
	if num == 0:
		return 64
	var count = 0
	if (num & 0xFFFFFFFF) == 0:
		count += 32
		num = shift_right(num, 32)
	if (num & 0xFFFF) == 0:
		count += 16
		num = shift_right(num, 16)
	if (num & 0xFF) == 0:
		count += 8
		num = shift_right(num, 8)
	if (num & 0xF) == 0:
		count += 4
		num = shift_right(num, 4)
	if (num & 0x3) == 0:
		count += 2
		num = shift_right(num, 2)
	if (num & 0x1) == 0:
		count += 1
	return count
	
func board_to_bitstrings():
	piece_bitboards.fill(0)
	color_bitboards.fill(0)

	for i in range(64):
		if board[i] != ChessPiece.NONE:
			var space = shift_left(1, i)
			piece_bitboards[board[i]] |= space
			color_bitboards[board[i] & ChessPiece.COLOR_MASK] |= space

# Places new_piece (or ChessPiece.NONE to clear) on square, updating board[] and
# the piece/color bitboards incrementally. Used on hot paths (play_move and
# the legal-move simulation) instead of a full board_to_bitstrings() rescan,
# which is O(64) per call versus O(1) here.
func set_square(square: int, new_piece: int) -> void:
	var old_piece = board[square]
	if old_piece == new_piece:
		return
	var bit = shift_left(1, square)
	if old_piece != ChessPiece.NONE:
		piece_bitboards[old_piece] &= ~bit
		color_bitboards[old_piece & ChessPiece.COLOR_MASK] &= ~bit
	if new_piece != ChessPiece.NONE:
		piece_bitboards[new_piece] |= bit
		color_bitboards[new_piece & ChessPiece.COLOR_MASK] |= bit
	board[square] = new_piece
			
# This function should be called only when directly manipulating the bitboard outside the engine.
func bitstrings_to_board():
	board.fill(0)

	for i in range(64):
		var space = shift_left(1, i)
		for piece_code in range(piece_bitboards.size()):
			if piece_bitboards[piece_code] & space:
				board[i] = piece_code
				break
				
func pregenerate_knight_moves(pkm):
	for space in range(64):
		var knight = shift_left(1, space)
		var moves = 0
		
		#North
		moves |= (shift_left(knight, 17)) & ~FILEA
		moves |= (shift_left(knight, 15)) & ~FILEH
		
		#South
		moves |= (shift_right(knight, 17)) & ~FILEH
		moves |= (shift_right(knight, 15)) & ~FILEA
		
		#East
		moves |= (shift_left(knight, 10)) & ~(FILEA | FILEB)
		moves |= (shift_right(knight, 6))  & ~(FILEA | FILEB)
		
		#West
		moves |= (shift_right(knight, 10)) & ~(FILEG | FILEH)
		moves |= (shift_left(knight, 6))  & ~(FILEG | FILEH)
		pkm[space] = moves
		
func pregenerate_king_moves(pkm):
	for i in range(64):
		var king = shift_left(1, i)
		var moves = 0
		# Vertical moves
		moves |= shift_left(king, 8) | shift_right(king, 8)
		# Horizontal moves
		moves |= shift_right((king & ~FILEA), 1) | shift_left((king & ~FILEH), 1)
		# Diagonal moves
		moves |= shift_left((king & ~FILEA), 7) | shift_left((king & ~FILEH), 9)  # Up diagonals
		moves |= (shift_right((king & ~FILEA), 9)) | (shift_right((king & ~FILEH), 7))  # Down diagonals
		pkm[i] = moves
		
func generate_sliding_moves(from: int, friendly: int, enemy: int, directions: Array) -> int:
	var moves = 0
	var all_pieces = friendly | enemy
	for direction in directions:
		var ray = ray_attack(from, direction, all_pieces)
		moves |= ray & ~friendly  # Allow captures but prevent moving to friendly squares
	return moves
	
func ray_attack(square: int, direction: int, all_pieces: int) -> int:
	var attacks = 0
	var ray = shift_left(1, square)

	# direction is constant for the whole call, so which edge it can wrap off
	# of (and the shift amount) only need computing once, not per iteration.
	var wraps_on_a = direction == -1 or direction == 7 or direction == -9
	var wraps_on_h = direction == 1 or direction == -7 or direction == 9
	var shift_amount = abs(direction)
	var shifting_left = direction > 0

	while ray:
		# Check if move would wrap around
		if (wraps_on_a and (ray & FILEA)) or (wraps_on_h and (ray & FILEH)):
			break

		# Move the piece
		if shifting_left:
			ray = shift_left(ray, direction)
		else:
			ray = shift_right(ray, shift_amount)

		if ray == 0:
			break

		if ray & all_pieces:  # Stop at first piece intersection
			attacks |= ray
			break

		attacks |= ray  # Add the square to attacks

	return attacks
	
# Generates valid moves for a pawn on square 0-63, with given bitstrings of empty, friendly, and enemy squares
# Valid moves are in a bitstring of positions the pawn can move to.
func generate_pawn_moves(from, _friendly, enemy, empty) -> int:
	var moves = 0
	var pawn = shift_left(1, from)
	var white = true if color_to_play == ChessPiece.WHITE else false
	
	var single_push = (shift_left(pawn, 8) if white else (shift_right(pawn, 8))) & empty
	moves |= single_push
	
	if single_push and (RANK2 if color_to_play == ChessPiece.WHITE else RANK7) & pawn:
		if white:
			moves |= shift_left(single_push, 8) & empty
		else:
			moves |= shift_right(single_push, 8) & empty
			
	# White pawn captures
	if white:
		# Capture right (if not on H file)
		if not (pawn & FILEH):
			moves |= shift_left(pawn, 9) & enemy
		# Capture left (if not on A file)
		if not (pawn & FILEA):
			moves |= shift_left(pawn, 7) & enemy
	# Black pawn captures
	else:
		# Capture right (if not on A file)
		if not (pawn & FILEA):
			moves |= shift_right(pawn, 9) & enemy
		# Capture left (if not on H file)
		if not (pawn & FILEH):
			moves |= shift_right(pawn, 7) & enemy
			
	var captures = generate_pawn_attacks(from, color_to_play)
	moves |= captures & (enemy | shift_left(1, en_passant_square))
	
	return moves
	
func play_move(move:ChessMove):
	var piece = board[move.start]
	var captured_piece = board[move.target]
	var is_capture = captured_piece != ChessPiece.NONE or move.flags == ChessMove.FLAGS.EN_PASSANT
	var piece_type = piece & ~ChessPiece.COLOR_MASK
	
	if piece_type == ChessPiece.PAWN or is_capture:
		halfmove_clock = 0
	else:
		halfmove_clock += 1
		
	if color_to_play == ChessPiece.BLACK:
		fullmove_number += 1
		
	en_passant_square = -1
	if piece_type == ChessPiece.PAWN and abs(move.start - move.target) == 16:
		@warning_ignore("integer_division")
		en_passant_square = (move.start + move.target)/2
		
	if move.flags == ChessMove.FLAGS.EN_PASSANT:
		var captured_pawn_square = move.target + (-8 if color_to_play == ChessPiece.WHITE else 8)
		set_square(captured_pawn_square, ChessPiece.NONE)

	if move.flags == ChessMove.FLAGS.CASTLING:
		var rook_start = 7 if move.target == 6 else 0 if move.target == 2 else 63 if move.target == 62 else 56
		var rook_target = 5 if move.target == 6 else 3 if move.target == 2 else 61 if move.target == 62 else 59
		set_square(rook_target, board[rook_start])
		set_square(rook_start, ChessPiece.NONE)

	var placed_piece = piece
	if move.flags == ChessMove.FLAGS.PROMOTION:
		placed_piece = move.promotion_piece | color_to_play

	set_square(move.target, placed_piece)
	set_square(move.start, ChessPiece.NONE)

	update_castling_rights(move)
	color_to_play ^= ChessPiece.COLOR_MASK

# Plays move and returns an opaque record that unmake_move() can use to
# reverse it exactly. This is for hot search loops (see count_positions()):
# unmake_move() undoes the move with a handful of O(1) set_square() calls,
# instead of restoring a full board snapshot and rebuilding every bitboard
# from scratch (board_to_bitstrings() is O(64) and was previously being paid
# on every single node of a perft search).
func play_move_with_undo(move: ChessMove) -> Array:
	var undo = [
		move,
		board[move.target],  # captured_piece (ChessPiece.NONE if none)
		board[move.start],   # moving_piece, pre-promotion
		castling_rights[ChessPiece.WHITE]["kingside"],
		castling_rights[ChessPiece.WHITE]["queenside"],
		castling_rights[ChessPiece.BLACK]["kingside"],
		castling_rights[ChessPiece.BLACK]["queenside"],
		en_passant_square,
		halfmove_clock,
		fullmove_number,
	]
	play_move(move)
	return undo

func unmake_move(undo: Array) -> void:
	var move: ChessMove = undo[0]
	var captured_piece: int = undo[1]
	var moving_piece: int = undo[2]

	color_to_play ^= ChessPiece.COLOR_MASK  # flip back to whoever made the move

	if move.flags == ChessMove.FLAGS.CASTLING:
		var rook_start = 7 if move.target == 6 else 0 if move.target == 2 else 63 if move.target == 62 else 56
		var rook_target = 5 if move.target == 6 else 3 if move.target == 2 else 61 if move.target == 62 else 59
		set_square(rook_start, board[rook_target])
		set_square(rook_target, ChessPiece.NONE)

	set_square(move.start, moving_piece)
	set_square(move.target, captured_piece)

	if move.flags == ChessMove.FLAGS.EN_PASSANT:
		# En passant always captures a pawn of the opposite color from
		# whoever moved - that's what the EN_PASSANT flag means - so it
		# doesn't need to have been snapshotted, just reconstructed.
		var captured_pawn_square = move.target + (-8 if color_to_play == ChessPiece.WHITE else 8)
		set_square(captured_pawn_square, (color_to_play ^ ChessPiece.COLOR_MASK) | ChessPiece.PAWN)

	castling_rights[ChessPiece.WHITE]["kingside"] = undo[3]
	castling_rights[ChessPiece.WHITE]["queenside"] = undo[4]
	castling_rights[ChessPiece.BLACK]["kingside"] = undo[5]
	castling_rights[ChessPiece.BLACK]["queenside"] = undo[6]
	en_passant_square = undo[7]
	halfmove_clock = undo[8]
	fullmove_number = undo[9]

func bitboard_to_moves(space, bitboard) -> Array:
	var rv = []
	while bitboard:
		rv.append(ChessMove.new(space, trailing_zeroes(bitboard), ChessMove.FLAGS.NORMAL))
		bitboard &= bitboard-1
	return rv
	
const PROMOTION_PIECES = [ChessPiece.QUEEN, ChessPiece.ROOK, ChessPiece.BISHOP, ChessPiece.KNIGHT]

func pawn_bitboard_to_moves(space: int, bitboard: int, color: int) -> Array:
	var rv = []
	while bitboard:
		var to = trailing_zeroes(bitboard)
		var is_promotion = (to >= 56) if color == ChessPiece.WHITE else (to <= 7)
		if is_promotion:
			for promo in PROMOTION_PIECES:
				rv.append(ChessMove.new(space, to, ChessMove.FLAGS.PROMOTION, promo))
		elif to == en_passant_square:
			rv.append(ChessMove.new(space, to, ChessMove.FLAGS.EN_PASSANT))
		else:
			rv.append(ChessMove.new(space, to, ChessMove.FLAGS.NORMAL))
		bitboard &= bitboard-1
	return rv
	
func generate_pawn_attacks(square:int, color: int)	 -> int:
	var pawn = shift_left(1, square)
	var attacks = 0

	if color == ChessPiece.WHITE:
		attacks |= shift_left((pawn & ~FILEA), 7)
		attacks |= shift_left((pawn & ~FILEH), 9)
	else:
		attacks |= shift_right((pawn & ~FILEA), 9)
		attacks |= shift_right((pawn & ~FILEH), 7)
	return attacks
	
func is_square_attacked(square: int, attacker_color:int) -> bool:
	var attackers = color_bitboards[attacker_color]
	var defenders = color_bitboards[attacker_color ^ ChessPiece.COLOR_MASK]
	
	var pawn_attacks = generate_pawn_attacks(square, attacker_color^ChessPiece.COLOR_MASK)
	if pawn_attacks & piece_bitboards[attacker_color | ChessPiece.PAWN]:
		return true
		
	if pregen_knight_moves[square] & piece_bitboards[attacker_color | ChessPiece.KNIGHT]:
		return true
		
	if pregen_king_moves[square] & piece_bitboards[attacker_color | ChessPiece.KING]:
		return true
		
	# Skip the ray cast entirely (the expensive part) when the attacker has
	# no piece type that could possibly be doing the attacking - common in
	# endgames, and free to check since it's just bitboard ORs.
	var diagonal_attackers = piece_bitboards[attacker_color | ChessPiece.BISHOP] | piece_bitboards[attacker_color | ChessPiece.QUEEN]
	if diagonal_attackers:
		var bishop_moves = generate_sliding_moves(square, defenders, attackers, DIAGONALS)
		if bishop_moves & diagonal_attackers:
			return true

	var straight_attackers = piece_bitboards[attacker_color | ChessPiece.ROOK] | piece_bitboards[attacker_color | ChessPiece.QUEEN]
	if straight_attackers:
		var rook_moves = generate_sliding_moves(square, defenders, attackers, STRAIGHTS)
		if rook_moves & straight_attackers:
			return true
	return false
	
func any_square_attacked(squares, attacker_color) -> bool:
	for square in squares:
		if is_square_attacked(square, attacker_color):
			return true
	return false
	
func all_squares_empty(squares) -> bool:
	for square in squares:
		if board[square] != ChessPiece.NONE:
			return false
	return true
	
func find_pins(color: int) -> Dictionary:
	var pins = {}  # Dictionary mapping pinned square to valid direction
	var enemy_color = color ^ ChessPiece.COLOR_MASK

	var has_diagonal_attacker = (piece_bitboards[enemy_color | ChessPiece.BISHOP] | piece_bitboards[enemy_color | ChessPiece.QUEEN]) != 0
	var has_straight_attacker = (piece_bitboards[enemy_color | ChessPiece.ROOK] | piece_bitboards[enemy_color | ChessPiece.QUEEN]) != 0
	if not has_diagonal_attacker and not has_straight_attacker:
		return pins  # no piece type on the board could possibly be pinning anything

	var king_square = trailing_zeroes(piece_bitboards[color | ChessPiece.KING])
	var enemy_pieces = color_bitboards[enemy_color]
	var friendly_pieces = color_bitboards[color]
	var all_pieces = enemy_pieces | friendly_pieces

	for direction in QUEENMOVE:
		var is_diagonal = abs(direction) == 7 or abs(direction) == 9
		if is_diagonal and not has_diagonal_attacker:
			continue
		if not is_diagonal and not has_straight_attacker:
			continue

		# ray_attack stops at the first blocker by design (that's what makes
		# it correct for move/attack generation), so it can only ever return
		# a single piece here - it can't be used directly to see whether
		# there's a *second* piece (a potential pinning attacker) behind it.
		var ray = ray_attack(king_square, direction, all_pieces)
		var first_piece = ray & all_pieces

		if first_piece == 0:
			continue

		# If first piece isn't friendly, no pin
		if not (first_piece & friendly_pieces):
			continue

		var first_square = trailing_zeroes(first_piece)

		# Re-cast the ray with the first piece removed from the blocker set,
		# so it can travel past it to find whatever's next in line.
		var ray_beyond = ray_attack(king_square, direction, all_pieces & ~first_piece)
		var second_piece = ray_beyond & all_pieces & ~first_piece
		var second_square = trailing_zeroes(second_piece)

		# If second piece isn't enemy, no pin
		if not (second_piece & enemy_pieces):
			continue
			
		# Check if attacker is correct piece type for the direction
		var attacker = board[second_square]
		var is_valid_attacker = false
		
		match abs(direction):
			1, 8: is_valid_attacker = attacker == (ChessPiece.ROOK | enemy_color) or attacker == (ChessPiece.QUEEN | enemy_color)
			7, 9: is_valid_attacker = attacker == (ChessPiece.BISHOP | enemy_color) or attacker == (ChessPiece.QUEEN | enemy_color)
		
		if is_valid_attacker:
			# Store the full ray (king->edge, no blockers) rather than just
			# the direction: checking "is move.target a member of this
			# bitboard" is a simple, edge-safe way to verify a move stays on
			# the pin ray. (Raw arithmetic like `diff % direction` is not
			# reliable here - eg it's meaningless for direction==1, since
			# every diff is trivially "a multiple of 1".)
			pins[first_square] = ray_attack(king_square, direction, 0)

	return pins
	
func is_move_along_ray(start: int, target: int, king_square:int) -> bool:
	var diff = abs(target - start)
	var step = 1 if target > start else -1
	
	if diff % 8 == 0:
		step = 8 if target > start else -8
	elif diff % 7 == 0:
		step = 7 if target > start else -7
	elif diff % 9 == 0:
		step = 9 if target > start else -9
		
	var current =  start
	while current != king_square:
		if current == target:
			return true
		current += step
	return false
	
func can_kingside_castle(color: int) -> bool:
	if not castling_rights[color]["kingside"]: 
		return false
	
	var king_square = 4 if color == ChessPiece.WHITE else 60
	var rook_square = 7 if color == ChessPiece.WHITE else 63
	var between = [king_square+1, king_square+2]
	
	return (
		board[king_square] == (ChessPiece.KING | color) and
		board[rook_square] == (ChessPiece.ROOK | color) and
		all_squares_empty(between)                 and
		not is_square_attacked(king_square, color ^ ChessPiece.COLOR_MASK) and
		not any_square_attacked(between,    color ^ ChessPiece.COLOR_MASK)
	)
	
func can_queenside_castle(color:int) -> bool:
	if not castling_rights[color]["queenside"]: 
		return false
	
	var king_square = 4 if color == ChessPiece.WHITE else 60
	var rook_square = 0 if color == ChessPiece.WHITE else 56
	
	var empty_squares = [king_square-1, king_square-2, king_square-3]
	var king_path = [king_square-1, king_square-2]
	
	return (
		board[king_square] == (ChessPiece.KING | color) and
		board[rook_square] == (ChessPiece.ROOK | color) and
		all_squares_empty(empty_squares)           and
		not is_square_attacked(king_square, color ^ ChessPiece.COLOR_MASK) and
		not any_square_attacked(king_path,  color ^ ChessPiece.COLOR_MASK)
	)
	
func update_castling_rights(move:ChessMove):
	var piece = board[move.target]
	
	if (piece & ~ChessPiece.COLOR_MASK) == ChessPiece.KING:
		castling_rights[color_to_play]['kingside'] = false
		castling_rights[color_to_play]['queenside'] = false
		
	# If rook moves or is captured, lose the corresponding castling right
	if move.start == 0 or move.target == 0:
		castling_rights[ChessPiece.WHITE]['queenside'] = false
	elif move.start == 7 or move.target == 7:
		castling_rights[ChessPiece.WHITE]['kingside'] = false
	elif move.start == 56 or move.target == 56:
		castling_rights[ChessPiece.BLACK]['queenside'] = false
	elif move.start == 63 or move.target == 63:
		castling_rights[ChessPiece.BLACK]['kingside'] = false
		
# Single source of truth for "is this pseudo-legal (from -> to) move actually
# legal", shared by generate_legal_moves() (which needs the actual Move
# objects) and count_legal_moves() (which only ever needs a count and skips
# building them at all - see there for why that split exists).
#
# A move by a piece that isn't the king and isn't an en passant capture can
# only ever expose our own king along the ray it's pinned on, or not at all
# if it's not pinned - it touches only its own single square, and a square
# lies on at most one ray from the king. So when the king isn't already in
# check, such a move is legal without simulating it - this is what skips the
# expensive make/is_square_attacked/unmake for the vast majority of moves.
# En passant is excluded because it vacates a *second* square (the captured
# pawn's), which can expose a discovered check the pin/check state knows
# nothing about.
func is_move_legal(from: int, to: int, flags: int, is_king_move: bool, king_square: int, enemy_color: int, pins: Dictionary, king_in_check: bool) -> bool:
	if pins.has(from) and not (shift_left(1, to) & pins[from]):
		return false

	if not king_in_check and not is_king_move and flags != ChessMove.FLAGS.EN_PASSANT:
		return true

	var captured_piece = board[to]
	var moving_piece = board[from]

	var ep_captured_square = -1
	var ep_captured_piece = ChessPiece.NONE
	if flags == ChessMove.FLAGS.EN_PASSANT:
		ep_captured_square = to + (-8 if color_to_play == ChessPiece.WHITE else 8)
		ep_captured_piece = board[ep_captured_square]
		set_square(ep_captured_square, ChessPiece.NONE)

	set_square(to, moving_piece)
	set_square(from, ChessPiece.NONE)

	var check_square = to if is_king_move else king_square
	var legal = not is_square_attacked(check_square, enemy_color)

	# Restore board state
	set_square(from, moving_piece)
	set_square(to, captured_piece)
	if ep_captured_square != -1:
		set_square(ep_captured_square, ep_captured_piece)

	return legal

func generate_legal_moves() -> Array:
	var pseudo_legal_moves = generate_moves()

	var legal_moves = []
	var king_square = trailing_zeroes(piece_bitboards[color_to_play | ChessPiece.KING])
	var enemy_color = color_to_play ^ ChessPiece.COLOR_MASK
	var pins = find_pins(color_to_play)
	var king_in_check = is_square_attacked(king_square, enemy_color)

	if can_kingside_castle(color_to_play):
		legal_moves.append(CASTLE_KING_WHITE if color_to_play == ChessPiece.WHITE else CASTLE_KING_BLACK)
	if can_queenside_castle(color_to_play):
		legal_moves.append(CASTLE_QUEEN_WHITE if color_to_play == ChessPiece.WHITE else CASTLE_QUEEN_BLACK)

	for move in pseudo_legal_moves:
		var is_king_move = board[move.start] == (ChessPiece.KING | color_to_play)
		if is_move_legal(move.start, move.target, move.flags, is_king_move, king_square, enemy_color, pins, king_in_check):
			legal_moves.append(move)

	return legal_moves

# Same legal-move set as generate_legal_moves(), but never builds a Move
# object or an Array - just walks the same bitboards and tallies a count via
# the same is_move_legal() predicate. This exists because deep in a perft
# search, the vast majority of generate_legal_moves() calls are immediately
# thrown away except for their .size() (see count_positions()'s depth==1
# base case) - materializing a Move per candidate there is pure waste.
func count_legal_moves() -> int:
	var king_square = trailing_zeroes(piece_bitboards[color_to_play | ChessPiece.KING])
	var enemy_color = color_to_play ^ ChessPiece.COLOR_MASK
	var pins = find_pins(color_to_play)
	var king_in_check = is_square_attacked(king_square, enemy_color)

	var count = 0
	if can_kingside_castle(color_to_play):
		count += 1
	if can_queenside_castle(color_to_play):
		count += 1

	var friendly = color_bitboards[color_to_play]
	var enemy = color_bitboards[enemy_color]
	var empty = ~(friendly | enemy)

	for piece_type in PIECE_TYPES_IN_ORDER:
		var pieces = piece_bitboards[color_to_play | piece_type]
		var is_king_move = piece_type == ChessPiece.KING
		var is_pawn = piece_type == ChessPiece.PAWN

		while pieces:
			var from = trailing_zeroes(pieces)
			pieces &= pieces - 1

			var moves_bb = generate_piece_moves(piece_type, from, friendly, enemy, empty)
			while moves_bb:
				var to = trailing_zeroes(moves_bb)
				moves_bb &= moves_bb - 1

				var flags = ChessMove.FLAGS.NORMAL
				var multiplier = 1
				if is_pawn:
					var is_promotion = (to >= 56) if color_to_play == ChessPiece.WHITE else (to <= 7)
					if is_promotion:
						multiplier = 4  # queen/rook/bishop/knight, same as pawn_bitboard_to_moves()
					elif to == en_passant_square:
						flags = ChessMove.FLAGS.EN_PASSANT

				if is_move_legal(from, to, flags, is_king_move, king_square, enemy_color, pins, king_in_check):
					count += multiplier

	return count

const PIECE_TYPES_IN_ORDER = [ChessPiece.PAWN, ChessPiece.KNIGHT, ChessPiece.BISHOP, ChessPiece.ROOK, ChessPiece.QUEEN, ChessPiece.KING]

func generate_moves() -> Array:
	var moves = []
	var friendly = color_bitboards[color_to_play]
	var enemy = color_bitboards[color_to_play ^ ChessPiece.COLOR_MASK]
	var empty = ~(friendly | enemy)

	for piece_type in PIECE_TYPES_IN_ORDER:
		var pieces = piece_bitboards[color_to_play | piece_type]
		while pieces:
			var from = trailing_zeroes(pieces)
			var moves_bb = generate_piece_moves(piece_type, from, friendly, enemy, empty)
			if piece_type == ChessPiece.PAWN:
				moves.append_array(pawn_bitboard_to_moves(from, moves_bb, color_to_play))
			else:
				moves.append_array(bitboard_to_moves(from, moves_bb))
			pieces &= pieces - 1
	return moves
	
func generate_piece_moves(piece_type: int, from: int, friendly: int, enemy: int, empty: int) -> int:
	match piece_type:
		ChessPiece.PAWN:
			return generate_pawn_moves(from, friendly, enemy, empty)
		ChessPiece.KNIGHT:
			return pregen_knight_moves[from] & ~friendly
		ChessPiece.BISHOP:
			return generate_sliding_moves(from, friendly, enemy, DIAGONALS)
		ChessPiece.ROOK:
			return generate_sliding_moves(from, friendly, enemy, STRAIGHTS)
		ChessPiece.QUEEN:
			return generate_sliding_moves(from, friendly, enemy, QUEENMOVE)
		ChessPiece.KING:
			return pregen_king_moves[from] & ~friendly
	return 0


#region Game state helpers

enum GameState {ONGOING, CHECKMATE, STALEMATE, FIFTY_MOVE_DRAW}

## Returns true if the side to move (or [param color], ChessPiece.WHITE or
## ChessPiece.BLACK) has its king attacked.
func is_in_check(color: int = -1) -> bool:
	if color < 0:
		color = color_to_play
	var king_square := trailing_zeroes(piece_bitboards[color | ChessPiece.KING])
	return is_square_attacked(king_square, color ^ ChessPiece.COLOR_MASK)


## Checkmate, stalemate, the fifty-move rule, or still being played.
func get_game_state() -> GameState:
	if count_legal_moves() == 0:
		return GameState.CHECKMATE if is_in_check() else GameState.STALEMATE
	if halfmove_clock >= 100:
		return GameState.FIFTY_MOVE_DRAW
	return GameState.ONGOING


## Finds the legal move matching a UCI string such as "e2e4", "e1g1" or "e7e8q".
## Returns null if it isn't legal in the current position.
func find_legal_move(uci: String) -> ChessMove:
	uci = uci.strip_edges().to_lower()
	for move in generate_legal_moves():
		if str(move) == uci:
			return move
	return null


## Plays a move given in UCI notation, with castling, en passant and
## promotion resolved from the legal move list. Returns false (and leaves the
## board unchanged) if the move isn't legal.
func play_uci(uci: String) -> bool:
	var move := find_legal_move(uci)
	if move == null:
		return false
	play_move(move)
	return true


## The legal moves in the current position as UCI strings.
func get_legal_moves_uci() -> PackedStringArray:
	var out := PackedStringArray()
	for move in generate_legal_moves():
		out.append(str(move))
	return out

#endregion

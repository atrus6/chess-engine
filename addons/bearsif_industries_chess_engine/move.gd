extends RefCounted
class_name ChessMove

# Perft-style search allocates thousands of these per second; RefCounted is
# far cheaper to create/destroy than Node and frees itself automatically
# instead of leaking (Move never needed scene-tree membership anyway).

var start: int = 0
var target: int = 0
enum FLAGS {NORMAL, PAWN_DOUBLE_PUSH, EN_PASSANT, CASTLING, PROMOTION}
var flags:FLAGS
var promotion_piece: int = ChessPiece.NONE

const FILES = ["a", "b", "c", "d", "e", "f", "g", "h"]

func _init(startsquare, targetsquare, flag=FLAGS.NORMAL, promo=ChessPiece.NONE):
	start = startsquare
	target = targetsquare
	flags = flag
	promotion_piece = promo

static func file_to_num(f:String) -> int:
	match f.to_lower():
		"a": return 0
		"b": return 1
		"c": return 2
		"d": return 3
		"e": return 4
		"f": return 5
		"g": return 6
		"h": return 7
		_:   return -1

static func piece_to_num(p:String) -> int:
	match p.to_lower():
		"q": return ChessPiece.QUEEN
		"r": return ChessPiece.ROOK
		"b": return ChessPiece.BISHOP
		"n": return ChessPiece.KNIGHT
		_:   return ChessPiece.PAWN

static func piece_to_uci_char(piece: int) -> String:
	match piece:
		ChessPiece.QUEEN:  return "q"
		ChessPiece.ROOK:   return "r"
		ChessPiece.BISHOP: return "b"
		ChessPiece.KNIGHT: return "n"
		_:            return ""

# Converts an algebraic square (eg "e3") into a 0-63 index. A1 is 0, H8 is 63.
static func square_to_num(square: String) -> int:
	return (int(square[1]) - 1) * 8 + file_to_num(square[0])

static func num_to_square(square: int) -> String:
	@warning_ignore("integer_division")
	return "%s%d" % [FILES[square % 8], (square / 8) + 1]

# This method assumes valid input.
@warning_ignore("shadowed_variable")
static func pcn(pcn:String) -> ChessMove:
	@warning_ignore("shadowed_variable")
	var start = 0
	@warning_ignore("shadowed_variable")
	var target = 0

	var sr = pcn[1]
	var sf = pcn[0]
	var er = pcn[3]
	var ef = pcn[2]

	start =  (int(sr)-1) * 8 + file_to_num(sf)
	target = (int(er)-1) * 8 + file_to_num(ef)

	if len(pcn) > 4:
		return ChessMove.new(start, target, FLAGS.PROMOTION, piece_to_num(pcn[4]))
	else:
		return ChessMove.new(start, target, FLAGS.NORMAL)

func _to_string() -> String:
	@warning_ignore("integer_division")
	var sr = (start  / 8) + 1
	var sf = start  % 8
	@warning_ignore("integer_division")
	@warning_ignore("shadowed_variable_base_class")
	var tr = (target / 8) + 1
	var tf = target % 8
	var s = "{}{}{}{}".format([FILES[sf], sr, FILES[tf], tr], "{}")
	if flags == FLAGS.PROMOTION:
		s += piece_to_uci_char(promotion_piece)
	return s

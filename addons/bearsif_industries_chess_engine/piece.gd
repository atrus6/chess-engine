extends Node
class_name ChessPiece

const WHITE_KING_CHAR   = "K"
const WHITE_QUEEN_CHAR  = "Q" 
const WHITE_ROOK_CHAR   = "R"
const WHITE_BISHOP_CHAR = "B"
const WHITE_KNIGHT_CHAR = "N"
const WHITE_PAWN_CHAR   = "P"
const BLACK_KING_CHAR   = "k"
const BLACK_QUEEN_CHAR  = "q" 
const BLACK_ROOK_CHAR   = "r"
const BLACK_BISHOP_CHAR = "b"
const BLACK_KNIGHT_CHAR = "n"
const BLACK_PAWN_CHAR   = "p"

const NONE   = 0
const KING   = 1
const PAWN   = 2
const KNIGHT = 3
const BISHOP = 4
const ROOK   = 5
const QUEEN  = 6

const WHITE = 8
const BLACK = 16

const BLACK_BISHOP = BLACK | BISHOP
const BLACK_KING = BLACK | KING
const BLACK_KNIGHT = BLACK | KNIGHT
const BLACK_PAWN = BLACK | PAWN
const BLACK_ROOK = BLACK | ROOK
const BLACK_QUEEN = BLACK | QUEEN

const WHITE_BISHOP = WHITE | BISHOP
const WHITE_KING = WHITE | KING
const WHITE_KNIGHT = WHITE | KNIGHT
const WHITE_PAWN = WHITE | PAWN
const WHITE_ROOK = WHITE | ROOK
const WHITE_QUEEN = WHITE | QUEEN
const COLOR_MASK = 24

static func num_to_string(num:int) -> String:
	match num:
		(WHITE | KING):   return WHITE_KING_CHAR
		(WHITE | PAWN):   return WHITE_PAWN_CHAR
		(WHITE | KNIGHT): return WHITE_KNIGHT_CHAR
		(WHITE | BISHOP): return WHITE_BISHOP_CHAR
		(WHITE | ROOK):   return WHITE_ROOK_CHAR
		(WHITE | QUEEN):  return WHITE_QUEEN_CHAR
		(BLACK | KING):   return BLACK_KING_CHAR
		(BLACK | PAWN):   return BLACK_PAWN_CHAR
		(BLACK | KNIGHT): return BLACK_KNIGHT_CHAR
		(BLACK | BISHOP): return BLACK_BISHOP_CHAR
		(BLACK | ROOK):   return BLACK_ROOK_CHAR
		(BLACK | QUEEN):  return BLACK_QUEEN_CHAR
		_:                return " "
		

# Called when the node enters the scene tree for the first time.
func _ready():
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta):
	pass

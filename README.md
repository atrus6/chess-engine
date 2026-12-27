# Chess Engine

A chess rules engine in pure GDScript. It knows every rule of chess, including
castling, en passant, promotion, pins and checks, so your game only ever accepts
legal moves. Use it as the referee for a chess game, as the base of your own
chess AI, or to talk to other chess software over UCI.

![Screenshot](media/screenshot_demo.png)

- Legal move generation, verified against the standard perft node counts.
- FEN import and export.
- Checkmate, stalemate and fifty-move-rule detection.
- Moves in UCI notation (`e2e4`, `e1g1`, `e7e8q`), with castling, en passant and
  promotion worked out for you.
- A small UCI command interface (`position`, `go perft`, `isready`...).
- No dependencies, nothing to compile: it runs wherever Godot runs.

## Install

Copy `addons/bearsif_industries_chess_engine` into your project's `addons`
folder. The classes (`ChessEngine`, `ChessMove`, `ChessPiece`) are available
right away; enabling the plugin is optional.

## Quick start

```gdscript
var engine := ChessEngine.new()
engine.set_board_to_fen(ChessEngine.STARTING_FEN)

print(engine.get_legal_moves_uci())   # ["a2a3", "a2a4", ..., "g1h3"]
engine.play_uci("e2e4")               # true: legal, and played
engine.play_uci("e2e4")               # false: there's no pawn on e2 any more

match engine.get_game_state():
	ChessEngine.GameState.CHECKMATE: print("checkmate")
	ChessEngine.GameState.STALEMATE: print("stalemate")
	ChessEngine.GameState.FIFTY_MOVE_DRAW: print("draw")

print(engine.get_fen_string())
print(engine.view_board())            # text diagram of the board
engine.free()                         # ChessEngine is a Node
```

## API

| Method | What it does |
|---|---|
| `set_board_to_fen(fen)` / `get_fen_string()` | Load or save a position. |
| `generate_legal_moves()` | All legal moves as `ChessMove` objects. |
| `get_legal_moves_uci()` | The same, as UCI strings. |
| `find_legal_move(uci)` | The legal `ChessMove` matching a UCI string, or `null`. |
| `play_uci(uci)` | Plays a move if it's legal; returns `false` otherwise. |
| `play_move(move)` | Plays a `ChessMove` (no legality check). |
| `is_in_check(color = side to move)` | Whether that side's king is attacked. |
| `get_game_state()` | `ONGOING`, `CHECKMATE`, `STALEMATE` or `FIFTY_MOVE_DRAW`. |
| `count_positions(depth)` | Perft count, for testing. |
| `receive_uci_message(text)` | Feeds a UCI command; replies arrive on the `uci_message` signal. |
| `board[square]` | Piece code on each square, 0 = a1 to 63 = h8. |
| `color_to_play` | `ChessPiece.WHITE` or `ChessPiece.BLACK`. |

Piece codes are a color (`ChessPiece.WHITE` = 8, `ChessPiece.BLACK` = 16) plus a
type (`KING`, `PAWN`, `KNIGHT`, `BISHOP`, `ROOK`, `QUEEN`), e.g.
`ChessPiece.WHITE | ChessPiece.QUEEN`. Constants such as `ChessPiece.BLACK_KNIGHT`
are predefined.

## UCI

```gdscript
engine.uci_message.connect(func(reply): print(reply))
engine.receive_uci_message("position startpos moves e2e4 e7e5 g1f3")
engine.receive_uci_message("go perft 3")
engine.receive_uci_message("go depth 1")   # replies "bestmove <a random legal move>"
```

The engine doesn't search for good moves: `go` answers with a random legal move.
It's a rules engine to build on, not a chess player.

## Changes from earlier versions

- The classes were renamed from `Piece` and `Move` to `ChessPiece` and `ChessMove`,
  so they don't clash with your own classes.
- `recieve_uci_message()` is now `receive_uci_message()`; the old spelling still works.
- The engine is usable straight after `new()`; it no longer has to be added to
  the scene tree first.

## Demo

This repository has no visual demo; the tests show the API in use. For a playable board, see the Chess Board View addon.

## Tests

```bash
godot4 --headless --path . res://tests/perft_test.tscn
godot4 --headless --path . res://tests/fen_test.tscn
godot4 --headless --path . --script res://tests/test_api.gd
```

## License

MIT, see [LICENSE](LICENSE). Made by Bearsif Industries.

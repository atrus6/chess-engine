# Changelog

## 1.0.0 (2026-12-27)

First Asset Store release.

- Renamed `Piece` and `Move` to `ChessPiece` and `ChessMove` so they don't clash with game classes.
- Added `play_uci()`, `find_legal_move()`, `get_legal_moves_uci()`, `is_in_check()` and `get_game_state()` (checkmate, stalemate, fifty-move rule).
- Fixed UCI `position ... moves` handling of castling, en passant and double pawn pushes.
- Fixed `go` crashing (string + object) and with no legal moves; `viewboard` now sends the board.
- The engine works straight after `new()`, without being added to the scene tree.
- Added `receive_uci_message()`; the old `recieve_uci_message()` spelling still works.
- Relicensed from AGPL-3.0 to MIT.
- Fixed all GDScript warnings.

# Store listing: Chess Engine

Draft for the Godot Asset Store (store.godotengine.org). Copy each field into
the asset's Settings, Media and Versions tabs.

## Settings

**Asset name:** Chess Engine

**Publisher:** Bearsif Industries

**Summary:** Pure-GDScript chess rules engine: legal move generation, FEN, UCI, checkmate and draw detection.

**Description:**

A chess rules engine in pure GDScript. It knows every rule of chess, including
castling, en passant, promotion, pins and checks, so your game only ever accepts
legal moves. Use it as the referee for a chess game, as the base of your own
chess AI, or to talk to other chess software over UCI.

- Legal move generation, verified against the standard perft node counts.
- FEN import and export.
- Checkmate, stalemate and fifty-move-rule detection.
- Moves in UCI notation (`e2e4`, `e1g1`, `e7e8q`), with castling, en passant and
  promotion worked out for you.
- A small UCI command interface (`position`, `go perft`, `isready`...).
- No dependencies, nothing to compile: it runs wherever Godot runs.

Install by copying `addons/bearsif_industries_chess_engine` into your project's `addons` folder. Full documentation, a demo project and tests are in the source repository.

**Dependencies:** None.

**Asset type:** Addon

**Category:** Scripts (pick the closest available)

**Tags:** chess, board-game, ai, uci

**License:** MIT

**Source code link:** (the repository URL once it's published)

**AI usage disclosure:** Yes. Parts of this addon's code and documentation were written with AI assistance and then reviewed and tested. (The store makes this field mandatory when AI was used; adjust the wording if you prefer.)

## Media

**Thumbnail (16:9):** `media/thumbnail.png`

**Screenshots:** `media/screenshot_demo.png`

## Version 1.0.0

**Files:** the ZIP from `git archive` (see `RELEASING.md` in the parent folder); it contains only `addons/bearsif_industries_chess_engine`.

**Minimum Godot version:** 4.7 (developed and tested on 4.7.2)

**Changelog:** see `CHANGELOG.md`.

# Flow · h3x4x

What is this project's, for the Flow skills (`~/.claude/skills/flow/contract.md`). When this file and a skill
disagree, this file wins here.

## What it is

The hexagonal-4X layer on top of D5Star: hex-grid math, the board views (2D and 3D), the field and the map generator with its steps and checks. Generic to any hex board game.

It was born in `engine/h3x4x` of Scrap Tribes (`Slaxis/ScrapWarriorsOne`, branch `tribes`), 33 commits, and left with its history on 2026-12-03. It is changed **only here**, in
`Gaming/libs/h3x4x`, by the session opened in `Gaming/`. A game mounts it as a git submodule at `engine/h3x4x`,
pinned to a tag, and never edits it: it asks with a row `R<n>` of its own roadmap, to `h3x4x`.

It needs D5Star (`Gaming/d5star`), 0.17.0 or later, in the same Godot project. It has no checkout of it: `uses` is
empty.

## Where things live

| Path | What |
|---|---|
| `hex/` | hex math, layout, rings, the map |
| `board/` | the board views, cameras, highlight |
| `field/` | the field over the hexes |
| `worldgen/` | the generator: runner, steps, checks |
| `VERSION` | the version, `x.y.z` |
| `docs/ROADMAP.md`, `docs/CHECKLIST.md` | the plan |

Reference: `docs/H3X4X.md` of Scrap Tribes, until it moves here.

## Ids and areas

`H`: the lib (hex board, field and worldgen). `T`: tools and process. `T1` is the author's hand test.

## How behavior is written

GDScript, Godot official style, type hints everywhere. Every `class_name` is global (GDScript has no namespaces): new classes start with `Hex`, `Arena`, `Worldgen` or end in `Step`/a check's rule. No path of a game, no id of a Thing of a game, no number that is a game's rule.

## Validation

The suites still live in the game: `tests/test_hex.gd`, `test_field.gd`, `test_board_3d.gd`, `test_worldgen.gd` of Scrap Tribes. So a change here is proved in a game: check out the feature branch in the game's submodule and run
that game's suite. That is the game's session, or the author; this session does not write in a game. A host project
of the engine level, to run the libs' suites with no game, is `T3` of D5Star's roadmap.

## Version and build

- The version is `VERSION`. A release is the tag `v<version>` on `main`: the tag is what a game pins, and what
  `flow.py` reads to say a delivery is in use.
- None: the lib is its source.
- A change that breaks a game's code or content moves `y` and says so in the PR; `x` stays 0 until the author says.

## Commits

In Portuguese, as the history that came from the game; they start with the ids (`H3: ...`). A commit
that answers a request names it (`sw1:R2`). Push, PR, merge and tag wait for `--act` or the author's word. `gh` is not
installed: `/pr` prints the text and the URL for the author to open.

## Subagents

No recipe yet: serial, in the main session.

## Closing report

To the author, in Portuguese: what changed, the version and the tag, which games use the lib and the line each one
runs to take it (`git -C engine/h3x4x fetch --tags && git -C engine/h3x4x checkout v<version>`, then
`git add engine/h3x4x`).

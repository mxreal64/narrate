# Script Studio
Animate a whole script from one text file. Godot 4.3+. Run `godot --path .`.

Plain lines are narration (blank line ends a beat). `# Title`, `---` new scene, `//` comment.
Lines starting with `>` are actions:

    show NAME as sphere|box|cylinder|capsule|torus [at PLACE] [in COLOR] [size N]
    text NAME "words" [at PLACE] [in COLOR]
    move NAME to PLACE
    scale NAME to N
    color NAME COLOR
    hide NAME
    camera orbit DEGREES      camera zoom DISTANCE
    wait SECONDS              clear              theme NAME

Add `over N` for duration in seconds. Actions run together; start one with `then` to run it after.
PLACE: center, left, right, top, bottom, front, back, x,y,z, above NAME, below NAME.
COLOR: a theme role (accent, surface, text, danger).

New: `scene 2d|3d` (2D shapes: circle, rect, text), `hold SECONDS`, and cues: put `{name}` in narration,
then `> on name: ACTION` under that paragraph.

Tests: `godot --headless --path . -s tests/run.gd`

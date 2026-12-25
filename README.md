# narrate

Write a script, get an animated video. Narration types itself on screen while objects, diagrams and the camera follow your directions. Built in Godot.

```
> scene 2d
> show table as row of 8 boxes in surface
> show key as text "apple" at -4,2
A key arrives.

> move key above table[3] over 1.5
The hash {pick}picks a slot.
> on pick: highlight table[3]
```

## Run

Needs Godot 4 (tested on 4.8).

```
godot --path .
```

Edit on the left, preview on the right. Click the timeline to seek, or an error to jump to its line. **Play from line** starts at the cursor. **Copy chapters** gives YouTube timestamps.

**Render** saves `script.txt`, records `out.avi` and converts it to `out.mp4` (needs `ffmpeg`).

Without the editor:

```
godot --path . --write-movie out.avi --fixed-fps 60 -- --render --file=examples/hashmap.txt
```

The video is silent unless the script uses `music` or `sound`. Voiceover is added in a video editor.

## Script syntax

| Line | Meaning |
| --- | --- |
| plain text | Narration. A blank line ends the beat. |
| `# Title` | Title card |
| `---` | New scene, clears everything |
| `// note` | Comment |
| `> ...` | Action |

### Actions

```
show NAME as SHAPE [at PLACE] [in COLOR] [size N]
show NAME as row|column|ring|grid of N SHAPES
text NAME "words" [at PLACE] [in COLOR]
line NAME from A to B          arrow NAME from A to B
group NAME as A B C
move NAME to PLACE             scale NAME to N
color NAME COLOR               highlight NAME
hide NAME                      clear
camera orbit DEGREES           camera zoom DISTANCE
focus NAME|center
wait SECONDS                   hold SECONDS
scene 2d|3d                    theme plain|archive
```

- Actions run together. Prefix one with `then` to run it after the earlier ones.
- `over 2` sets an action's duration in seconds.
- **Shapes:** `sphere box cylinder capsule torus cone` in 3D, `circle rect triangle` in 2D.
- **Places:** `center left right top bottom front back`, `x,y,z`, a name, `above NAME`, `below NAME`, `left of NAME`, `right of NAME`.
- **Colors:** `accent surface text danger`, defined by the theme.
- **Indexing:** layouts count from 0, so `table[3]` is the fourth item.
- **Cues:** put `{name}` in narration, then `> on name: ACTION` below that paragraph.

## Media

```
image pic "images/cat.png" at left size 1
code src "code/hash.py"          mark src 2-3
bars sales 3,8,5                 highlight sales[1]
music "audio/track.ogg" volume -12
sound "audio/click.wav"
```

Paths are inside the project folder. Images, code and bars sit on the 2D layer. `scale sales[0] to 0.5` changes a bar's height, where 1 is the tallest starting value.

## Reuse

```
> define slot name x
> show $name as rect at $x,0 in surface
> end
> slot a -1
> then slot b 1

> repeat 3
> show dot$i as circle at $i,1 size 0.3
> end
```

`repeat` counts `$i` from 0. Define a block above where you use it.

## Extending

- A shape is one file in `shapes/`: set `DIM` to `"2d"` or `"3d"` and write `make()`.
- An action is one file in `actions/`: write `run(targets, words, start, dur)`. See `blink.gd`.

## Themes

A theme is `themes/NAME/theme.cfg`: colors, typing and reading speed, and text sizes.

## Tests

```
godot --headless --path . -s tests/run.gd
```

## License

MIT, see `LICENSE`.

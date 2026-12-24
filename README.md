# CranKest

A tube shooter for [Playdate](https://play.date). Creatures climb the walls of a
wireframe well toward your claw. Turn the crank to run round the rim, fire down
the lanes, and ride the warp down through each cleared well into the next of
sixteen shapes.

**[Get it on itch.io](https://kurbelgeist.itch.io/crankest)**

## Controls

| Input | Action |
| --- | --- |
| Crank | Move around the rim: one 55° flick is exactly one lane |
| D-pad Left/Right | Move (rotational, Tempest 2000 convention) |
| A | Fire |
| B | Superzapper (two charges per level) |

## Building

Requires the [Playdate SDK](https://play.date/dev/) (`pdc` on your PATH).

```sh
pdc source CranKest.pdx
open CranKest.pdx   # launches the Simulator on macOS
```

`generate_cards.py` (Python 3 + Pillow) regenerates the launcher art from the
banner illustration.

## Design notes

- The world is `(lane, depth)`, not `(x, y)`: screen coordinates exist only at
  draw time, produced by one perspective projection in `source/tube.lua`.
  Collision is a 1-D depth-crossing test per lane, without any radius math.
- All sixteen well shapes are authored as corner polylines and resampled to a
  uniform sixteen lanes (`source/levels.lua`), so every difficulty formula is
  shape-independent.
- The tube is baked to an image once per level; the warp re-projects it live
  through a camera-depth parameter, so the flight down the well is the same
  projection function with one extra argument.

## Credits

An original game by Kai Kunze, made as an homage to Dave Theurer's arcade
game *Tempest* (Atari, 1981), which was played with a rotary spinner. Designed
from public documentation. All code and art are original.

## License

[MIT](LICENSE)

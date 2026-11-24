# Loose Pixels

*Every pixel counts.*

A puzzle-platformer where your body is made of pixels: your health, your size, your weight and your toolkit all come from the same pixels.

## Concept

The Smoother has blurred the world, and you woke up in pieces. You are a small square sprite, and every pixel of you is a real, separate pixel on screen. That pixel count runs everything:

- **Health.** Get hit and pixels physically fly off you. Grab them before they fade.
- **Size and weight.** More pixels make you bigger and heavier. A heavy body breaks cracked floors and holds down plates, but it jumps lower and moves slower. A light body jumps high and fits through gaps.
- **Reach.** Stretch into a line as long as half your pixels, as a bridge or a tower.
- **Building material.** Drop 64 of your pixels as a solid block (a step, a weight, a laser plug), then call them home. They fly back through walls.

Around you the world stays soft and smudged. The more pixels you carry, the larger the circle of sharp, crisp pixels around you. Clearing a room snaps the whole room back into focus.

**Draw yourself.** Pick DRAW YOURSELF on the title screen and paint your hero on an 8×8 grid. Your drawing is mapped onto your pixel body at whatever size it is: 16 pixels, 100 or 300, and it squashes and stretches with you. It is saved with your settings.

## Worlds

| World | Name | What it teaches |
|---|---|---|
| 1 | Shard Fields | Collecting, weight, stomping smudges, cracked floors |
| 2 | The Long Lines | Stretching across gaps and up shafts |
| 3 | Brickworks | Dropping, pushing and recalling blocks, pressure plates |
| 4 | Prism Lab | Laser beams, switches, munchers and wisps |
| 5 | The Smooth | Boss fight against The Smoother |

21 rooms in total, plus a hidden gem in some rooms. Every room shows a hint in the pause menu after three failed tries, and after six tries you can skip the room so that nobody gets stuck.

Each world has its own palette, music, layered parallax background, drifting ambient pixels and surface details (crystals, cables, bricks, lab parts).

## Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Move | Arrow keys / WASD | D-pad / left stick |
| Jump | Z / Space / K | A |
| Stretch sideways (hold Up for upward) | X / J | B |
| Drop a block (64 pixels) | C / L | X |
| Recall your pixels | V / I | Y |
| Restart room | R | Back |
| Pause | Esc / P | Start |
| Fullscreen | F11 / F | |

Menus: arrow keys to move, Z or Enter to choose, X or Esc to go back.

## Engine

Godot 4.7.2 (GDScript, Compatibility renderer). The game runs at a native 320×180 and scales by whole numbers with nearest-neighbour filtering, so every pixel stays square.

## Play

- **Windows:** run `LoosePixels.exe` (one file, nothing to install).
- **Web:** open the hosted page, or serve `build/web/` with any static file server and open `index.html`.

## Build from source

1. Install [Godot 4.7.2](https://godotengine.org/download) and its export templates (Editor → Manage Export Templates).
2. Open `project.godot` in Godot.
3. Use **Project → Export**. Two presets are included:
   - `Windows` → `build/windows/LoosePixels.exe`
   - `Web` → `build/web/index.html` (single-threaded, so it runs on any static host, itch.io and GitHub Pages included)

Command line:

```sh
godot --headless --path . --export-release "Windows" build/windows/LoosePixels.exe
godot --headless --path . --export-release "Web" build/web/index.html
```

### Regenerating assets

All art and audio is produced by scripts in `tools/` (Python 3, with Pillow and NumPy):

```sh
python3 tools/gen_art.py      # tiles, props, backgrounds, decor, icon -> art/
python3 tools/gen_audio.py    # sound effects and music -> audio/
python3 tools/lint_levels.py  # checks every room file
```

Rooms are plain text files in `levels/`, listed in order in `levels/index.txt`.

### Tests

Each room has a scripted solution stored in its file. The test mode plays every room headlessly and reports whether it was cleared:

```sh
godot --headless --path . -- --test
godot --headless --path . -- --test --only=20 --trace   # one room, with a trace
```

### Showcase

The same solutions drive a self-playing tour of the game, with a caption for each new idea. It was used to record the demo video in one take:

```sh
godot --path . --write-movie tour.avi --fixed-fps 60 -- --screen=showcase
```

## Credits

Everything in this game was made from scratch for this project:

- Design, programming, level design: the Loose Pixels team
- Pixel art, tiles, backgrounds and the bitmap font: drawn in code in `tools/gen_art.py` and `scripts/pixel_font.gd`
- Sound effects and music: synthesised from square, triangle and noise waves in `tools/gen_audio.py`

No third-party art, fonts, sounds or music are used.

Engine: [Godot Engine](https://godotengine.org), MIT license, © Juan Linietsky, Ariel Manzur and contributors.

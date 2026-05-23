# docs/

Static assets for the README.

## What to drop here

- `hero.gif` — a short terminal recording of `/humanize` in action. ~10 seconds, ~700px wide. Recommended tools:
  - [charmbracelet/vhs](https://github.com/charmbracelet/vhs) — write a `.tape` script, get a deterministic gif. Easiest to keep in version control.
  - [asciinema](https://asciinema.org/) + [agg](https://github.com/asciinema/agg) — record once, convert to gif.
  - [ttyrec](http://0xcc.net/ttyrec/) + [ttygif](https://github.com/icholy/ttygif) — old-school but reliable.

Once `hero.gif` is in place, uncomment the `<img>` line at the top of the root `README.md`.

## A working VHS tape

If you use [vhs](https://github.com/charmbracelet/vhs), this `.tape` script reproduces a clean demo from the included `demo/input.txt`:

```
Output docs/hero.gif

Set FontSize 16
Set Width 1100
Set Height 600
Set Theme "Catppuccin Mocha"

Type "cat demo/input.txt | head -c 200"
Enter
Sleep 2s

Type "python skill/scripts/detect/detect.py demo/input.txt --only zippy"
Enter
Sleep 3s

Type "npx ts-node skill/scripts/transform.ts demo/input.txt --fix-dashes -o /tmp/clean.txt"
Enter
Sleep 3s

Type "python skill/scripts/detect/detect.py demo/after-rewrite.txt --only zippy"
Enter
Sleep 4s
```

Save as `docs/demo.tape`, then run `vhs docs/demo.tape`.

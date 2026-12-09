# Third-party notices

Orbit is MIT-licensed (see `LICENSE`). The components below are third-party
work that Orbit reimplemented or builds on; each keeps its own licence.

## Colour palettes

Orbit's Appearance presets use published hex values from four MIT-licensed
colour schemes. Only colour values are used: no code, theme files or assets
from these projects are copied or bundled.

### Catppuccin (Mocha)

- **Where:** <https://github.com/catppuccin/catppuccin>
- **Licence:** MIT. Copyright (c) 2021 Catppuccin.

### Tokyo Night

- **Where:** <https://github.com/enkia/tokyo-night-vscode-theme>
- **Licence:** MIT. Copyright (c) 2018-present Enkia.

### Nord

- **Where:** <https://github.com/nordtheme/nord>
- **Licence:** MIT. Copyright (c) 2016-present Sven Greb
  <development@svengreb.de> (svengreb.de).

### Gruvbox

- **Where:** <https://github.com/morhetz/gruvbox>
- **Licence:** MIT. Copyright (c) Pavel Pertsev <morhetz@gmail.com>.

The MIT licence text for all four:

```
MIT License

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Watermelon UI

- **What was ported:** the behaviour and interaction of the *Create New
  disclosure* — a small "Create new" pill that expands into a menu panel —
  reimplemented from scratch in Dart for Flutter in
  `lib/core/widgets/create_menu.dart`. No JavaScript, CSS or other source
  from the project is copied or bundled; only the interaction pattern and its
  layout/animation intent were used as a reference.
- **Where:** <https://ui.watermelon.sh/animated-components/create-new-disclosure>
- **Licence:** MIT, full text below.

```
MIT License

Copyright (c) 2025-present Watermelon Contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

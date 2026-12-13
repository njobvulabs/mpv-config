# MPV Configuration

## Quick Install

```bash
git clone https://github.com/njobvulabs/mpv-config /tmp/mpv-config
bash /tmp/mpv-config/install.sh
```

Existing config files are **not overwritten** — only missing files are added. Safe to re-run after updates.

### Updating

```bash
git clone https://github.com/njobvulabs/mpv-config /tmp/mpv-config
bash /tmp/mpv-config/install.sh
rm -rf /tmp/mpv-config
```

## Keybindings (VLC-style)

### Playback
| Key | Action |
|-----|--------|
| SPACE | Pause/Resume |
| s | Stop (quit) |
| S | Quit (save position) |
| n | Next |
| p | Previous |

### Volume
| Key | Action |
|-----|--------|
| UP | Volume +5 |
| DOWN | Volume -5 |
| m | Mute |
| Two-finger scroll up | Volume +5 |
| Two-finger scroll down | Volume -5 |

### Seeking
| Key | Action |
|-----|--------|
| LEFT | Seek -10s |
| RIGHT | Seek +10s |
| Shift+LEFT | Seek -5s (exact) |
| Shift+RIGHT | Seek +5s (exact) |
| Ctrl+A / Ctrl+J | Seek -10s |
| Ctrl+D / Ctrl+L | Seek +10s |
| Two-finger scroll left | Seek -10s |
| Two-finger scroll right | Seek +10s |

### Speed
| Key | Action |
|-----|--------|
| [ | Speed -10% |
| ] | Speed +10% |
| { | Speed x0.5 |
| } | Speed x2.0 |
| Backspace | Reset speed |

### Fullscreen
| Key | Action |
|-----|--------|
| f | Toggle fullscreen |
| Double-click | Toggle fullscreen |

### Audio
| Key | Action |
|-----|--------|
| a | Cycle audio track |
| Shift+a | Cycle audio device |
| Ctrl+LEFT | Audio delay -0.1s |
| Ctrl+RIGHT | Audio delay +0.1s |

### Subtitles
| Key | Action |
|-----|--------|
| j | Cycle subtitle |
| v | Toggle subtitle visibility / OSC visibility |
| r | Subtitle delay -0.1s |
| R | Subtitle delay +0.1s |

### Screenshots
| Key | Action |
|-----|--------|
| Shift+s | Take screenshot |

### Video Filters
| Key | Action |
|-----|--------|
| d | Toggle deinterlace |
| b | Toggle debanding |

### Scripts
| Key | Action |
|-----|--------|
| F1 | File browser |
| Shift+o | Legacy playlist manager |
| Ctrl+p | Playlist browser (keyboard and mouse) |
| Alt+p | Picture-in-Picture toggle |
| e | Smart seek (evafast) |
| w | Toggle persistent progress bar |
| Ctrl+e | Equalizer menu |
| Shift+e | Next equalizer preset |
| Ctrl+Shift+e | Previous equalizer preset |
| 0-9 | Select equalizer preset while menu is open |
| Ctrl+t | Aspect ratio menu |
| Alt+a | Next aspect ratio |
| Ctrl+Alt+a | Previous aspect ratio |

### Misc
| Key | Action |
|-----|--------|
| l | A-B loop |
| L | Toggle loop |

---

## Installed Scripts (16)

| Script | Description |
|--------|-------------|
| modernz.lua | Modern OSC UI (compact layout) |
| thumbfast.lua | Seekbar thumbnails |
| pause_indicator_lite.lua | Pause indicator |
| autoload.lua | Auto-queue next episode from folder |
| sponsorblock_minimal.lua | Skip YouTube sponsors |
| celebi.lua | Restore volume from last session |
| file-browser.lua | In-player file browser |
| playlistmanager.lua | Legacy enhanced playlist manager |
| playlist_ui.lua | Visual playlist browser with keyboard and mouse navigation |
| pip_lite.lua | Picture-in-Picture mode |
| ytdlautoformat.lua | Auto yt-dlp format for domains |
| boxtowide.lua | Auto aspect-ratio correction |
| clipshot.lua | Screenshot to clipboard |
| evafast.lua | Smart seeking with preview |
| equalizer.lua | 10-band equalizer with an on-screen mixer and VLC-style presets |
| aspect_ratio.lua | VLC-style aspect-ratio menu and preset cycling |

---

## Equalizer

Press `Ctrl+e` to open the preset menu. Use `Shift+e` / `Ctrl+Shift+e` to cycle presets without opening the menu, or `0`-`9` while the menu is open.

The menu shows a responsive two-column preset list, a highlighted active preset, and live 10-band response bars with frequency labels.

Presets: Flat, Rock, Pop, Jazz, Classical, Dance, Bass, Treble, Vocal, Electronic.

The selected preset is saved to `~/.config/mpv/equalizer-state.txt` and restored on the next launch.

---

## Aspect Ratio

Press `Ctrl+t` to open the aspect-ratio menu, `Alt+a` to cycle to the next preset, or `Ctrl+Alt+a` to cycle backwards. The ModernZ `AR` button opens the menu and its tooltip shows the active ratio; right-clicking the button cycles to the next preset.

Presets: Default, 1:1, 4:3, 16:9, 16:10, 2.21:1, 2.35:1, 2.39:1, 5:4.

The override applies to the current file only and is not saved in watch-later. Opening another file, or reopening the same file, returns to the source/default aspect ratio.

---

## Playlist

Press `Ctrl+p` to open the playlist browser. Use `↑`/`↓` to move, `PgUp`/`PgDn` to page, `Home`/`End` to jump, `Enter` or `→` to play, `Backspace`/`Delete` to remove, and `Esc` to close. The mouse wheel moves the selection, and clicking a row plays it. Clicking outside the panel closes the browser.

The legacy playlist manager remains available on `Shift+o`.

---

## Config Files

- `mpv.conf` — Main config
- `input.conf` — Keybindings
- `bin/mpv-single` — Single-window launcher installed to `~/.local/bin/mpv-single`
- `mpv.desktop` — Local mpv desktop-entry override installed to `~/.local/share/applications/mpv.desktop`; keeps the normal mpv icon/app name while using `mpv-single`
- `script-opts/modernz.conf` — ModernZ OSC settings (compact layout, teal accent)
- `script-opts/thumbfast.conf` — Thumbnail settings
- `script-opts/pip_lite.conf` — PiP settings
- `script-opts/celebi.conf` — Persistent volume state

## Single-Window Media Opening

Clicking video or audio files in any file manager uses the normal `mpv.desktop` entry, overridden locally to launch `mpv-single`. If mpv is already running from `mpv-single`, the clicked media replaces the current file in the same window. If mpv is not running, one new window is started with IPC enabled.

---

## ModernZ Settings

- **Layout:** compact
- **Icon theme:** fluent (outline style)
- **Persistent progress bar:** enabled
- **Accent color:** teal (#00d4aa)

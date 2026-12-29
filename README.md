Midnight Commander (mc) – fzf Folder Navigator

A single-file wrapper for Midnight Commander (mc) that adds a fast, floating fzf directory search overlay with live tree size previews, wildcard matching, built-in help, and a shared LRU (recently visited) folder list—without touching your existing tmux configuration or ~/.bashrc.

Features

• Zero external config files: Runs inside an isolated, per-window tmux socket with inline configuration, preserving independent terminal window sizes and native mouse-wheel scrollback.
• Three search scopes: Switch seamlessly between the current directory (Dir), your home directory (Full), and the entire filesystem (Global).
• Live directory size preview: Displays a color-coded tree preview on the right showing true recursive folder and file sizes (--du --dirsfirst).
• Fast prefix & wildcard search: Matches from the start of the path by default and supports * wildcards anywhere in the query.
• Shared LRU history (↺): Remembers your top 6 most recently selected folders across mc and standalone terminal navigation.
• Built-in help overlay: Press Alt + H inside the search popup anytime for a quick reference of all shortcuts.
• Standalone terminal navigation (--cd): Use the exact same popup to cd directly in your regular shell.

Dependencies

Install the required packages on Debian/Ubuntu-based systems:
bash
sudo apt update && sudo apt install -y mc tmux fzf fd-find tree
Verwende Code mit Vorsicht.
(Note: On distributions where fd-find is packaged as fd, replace fdfind with fd inside the script).

Installation

1. Save the wrapper script as /usr/local/bin/mc and make it executable:
bash
sudo install -m 755 mc /usr/local/bin/mc
Verwende Code mit Vorsicht.
2. (Optional) Add a shell function to your ~/.bashrc to use the standalone directory switcher (cf) outside of mc:
bash
cf() { local d; d=$(mc --cd) && [ -n "$d" ] && cd "$d"; }
Verwende Code mit Vorsicht.

Usage & Shortcuts


CLI Options

• mc — Start Midnight Commander with the fzf overlay ready in the background.
• mc --dir [path] — Start mc and immediately open the search popup in the current directory (or [path]).
• mc --full — Start mc and immediately open the search popup in your Home directory (~/).
• mc --global — Start mc and immediately open the search popup across the entire filesystem (/).
• mc --cd — Open the standalone search popup in ~/ and print the chosen path to stdout.
• mc -h / mc --help — Display wrapper options and shortcuts.

Keyboard Shortcuts

• Alt + D: Search in current directory (Dir)
• Alt + F: Search in Home directory (Full)
• Alt + G: Search across the entire filesystem (Global)
• Alt + .: Toggle hidden folders ([+hidden]) inside the popup
• Alt + H: Show the help overlay inside the search popup
• Alt + Q / Esc: Close the popup without changing directories
• *: Wildcard matching anywhere in the path
Co-developed with AI assistance by Google.

#!/bin/bash

# --- Help function (used by CLI -h/--help and Alt+H inside search popup) ---
show_help() {
    cat << 'EOF'
Midnight Commander (mc) - fzf Folder Navigation Wrapper

CLI Options:
  mc                  Start Midnight Commander with fzf folder search overlay
  mc --dir [path]     Start mc and immediately open search in current dir (or [path])
  mc --full           Start mc and immediately open search in Full Home (~/)
  mc --global         Start mc and immediately open search Globally (/)
  mc --cd             Open standalone folder search in Full Home (~/) and print chosen path
  mc -h, --help       Show this help message (use /usr/bin/mc --help for native mc help)

Shortcuts (inside mc & inside search popup):
  Alt + D             Search in current directory (Dir)
  Alt + F             Search in Full Home directory (~/)
  Alt + G             Search Globally across entire filesystem (/)

Shortcuts (inside search popup):
  Alt + .             Toggle hidden folders ([+hidden])
  Alt + H             Show this help popup
  Alt + Q / Esc       Close search popup without changing directory
  *                   Wildcard anywhere in query (default matches from path start)
  ↺ <path>            Top 6 recently selected folders (LRU)
EOF
}

# --- Standalone Help Popup Mode (triggered by Alt+H inside fzf) ---
if [[ "$1" == "--help-popup" ]]; then
    clear
    show_help
    printf '\nPress Enter or Esc to return to search...'
    while IFS= read -rsn1 key; do
        case "$key" in
            ""|$'\e') break ;;
        esac
    done
    exit 0
fi

# --- Internal mode: triggered by tmux display-popup or standalone --cd mode ---
if [[ "$1" == "--popup" ]]; then
    readonly MAX_LRU=6
    readonly STATE_FILE="$HOME/.local/state/mc-recent"

    SOCK="$2"
    MC_START_DIR="${3:-$PWD}"
    INIT_MODE="${4:-Dir}"
    SELF_PATH="$(realpath "$0")"

    # Remove one-time startup hook if running inside tmux
    if [[ "$SOCK" != "CD_ONLY" ]]; then
        tmux -L "$SOCK" set-hook -gu client-attached 2>/dev/null
    fi

    export LS_COLORS="di=1;34:ln=1;36:fi=0"
    export MAX_LRU STATE_FILE

    get_recent() {
        if [ -f "$STATE_FILE" ]; then
            head -n "$MAX_LRU" "$STATE_FILE" | while IFS= read -r dir; do
                [ -d "$dir" ] && printf '↺ %s\n' "$dir"
            done
        fi
    }

    get_base_dir() {
        local prompt="$1"
        local start_dir="$2"
        case "$prompt" in
            Full*)   printf '%s' "$HOME" ;;
            Global*) printf '%s' "/" ;;
            *)       printf '%s' "$start_dir" ;;
        esac
    }

    run_fdfind() {
        local base="$1"
        local h_flag="$2"
        cd "$base" 2>/dev/null || return
        if [ "$base" = "/" ]; then
            fdfind $h_flag -L --one-file-system --type d \
                -E proc -E sys -E dev -E run -E tmp -E var/tmp -E lost+found \
                | LC_ALL=C sort -f --parallel=$(nproc)
        else
            fdfind $h_flag -L --one-file-system --type d \
                | LC_ALL=C sort -f --parallel=$(nproc)
        fi
    }

    rebuild_cache() {
        local prompt="$1"
        local start_dir="$2"
        local base
        base=$(get_base_dir "$prompt" "$start_dir")
        local h_flag=""
        case "$prompt" in *hidden*) h_flag="-H" ;; esac

        get_recent
        run_fdfind "$base" "$h_flag"
    }

    filter_stream() {
        local q="$1"
        if [ -z "$q" ]; then
            cat
        else
            local regex="^(↺ )?$(printf "%s" "$q" | sed 's/[][\.^$()+?{|]/\\&/g; s/\*/.*/g')"
            grep -i -E -- "$regex"
        fi
    }

    render_preview() {
        local prompt="$1"
        local start_dir="$2"
        local target="$3"
        local base
        base=$(get_base_dir "$prompt" "$start_dir")
        local t_flag=""
        case "$prompt" in *hidden*) t_flag="-a" ;; esac

        case "$target" in
            "↺ "*)
                local abs_target="${target#↺ }"
                tree $t_flag -C -l -h --du --dirsfirst --noreport "$abs_target"
                return
                ;;
        esac

        cd "$base" 2>/dev/null || return
        tree $t_flag -C -l -h --du --dirsfirst --noreport "$target"
    }

    export -f get_recent get_base_dir run_fdfind rebuild_cache filter_stream render_preview

    INIT_BASE=$(get_base_dir "$INIT_MODE" "$MC_START_DIR")
    cd "$INIT_BASE" 2>/dev/null || exit 1

    # Add rounded popup styling when running directly in terminal (--cd) without tmux
    FZF_EXTRA=()
    if [[ "$SOCK" == "CD_ONLY" ]]; then
        FZF_EXTRA=(--border=rounded --margin=15%,7%)
    fi

    # Initial fast stream (with system exclusions if starting in /)
    initial_stream() {
        get_recent
        if [ "$INIT_BASE" = "/" ]; then
            fdfind -L --one-file-system --type d -E proc -E sys -E dev -E run -E tmp -E var/tmp -E lost+found
        else
            fdfind -L --one-file-system --type d
        fi
    }

    DIR=$(initial_stream | fzf \
        --disabled \
        --no-sort \
        --layout=reverse \
        "${FZF_EXTRA[@]}" \
        --prompt="$INIT_MODE: " \
        --header="Alt+: [D]ir [F]ull [G]lobal [.]Hidden [H]elp [Q]uit | *:Wild" \
        --preview="bash -c 'render_preview \"\$1\" \"$MC_START_DIR\" \"\$2\"' _ \"\$FZF_PROMPT\" {}" \
        --preview-window="right:50%" \
        --bind "alt-q:abort" \
        --bind "alt-h:execute($SELF_PATH --help-popup)" \
        --bind "load:reload-sync(bash -c 'rebuild_cache \"$INIT_MODE: \" \"$MC_START_DIR\" | filter_stream \"\$FZF_QUERY\"')+unbind(load)" \
        --bind "change:reload-sync(bash -c 'rebuild_cache \"\$FZF_PROMPT\" \"$MC_START_DIR\" | filter_stream \"\$FZF_QUERY\"')" \
        --bind "alt-.:transform:
            NEW_P=\"\$FZF_PROMPT\"
            case \"\$NEW_P\" in
                *hidden*) NEW_P=\$(printf '%s' \"\$NEW_P\" | sed 's/ \[+hidden\]//') ;;
                *)        NEW_P=\$(printf '%s' \"\$NEW_P\" | sed 's/: / [+hidden]: /') ;;
            esac
            echo \"change-prompt(\$NEW_P)+reload-sync(bash -c 'rebuild_cache \\\"\$NEW_P\\\" \\\"$MC_START_DIR\\\" | filter_stream \\\"\\\$FZF_QUERY\\\"')+refresh-preview\"
        " \
        --bind "alt-d:transform:
            HID=\"\"; case \"\$FZF_PROMPT\" in *hidden*) HID=\" [+hidden]\" ;; esac
            NEW_P=\"Dir\${HID}: \"
            echo \"change-prompt(\$NEW_P)+reload-sync(bash -c 'rebuild_cache \\\"\$NEW_P\\\" \\\"$MC_START_DIR\\\" | filter_stream \\\"\\\$FZF_QUERY\\\"')+refresh-preview\"
        " \
        --bind "alt-f:transform:
            HID=\"\"; case \"\$FZF_PROMPT\" in *hidden*) HID=\" [+hidden]\" ;; esac
            NEW_P=\"Full\${HID}: \"
            echo \"change-prompt(\$NEW_P)+reload-sync(bash -c 'rebuild_cache \\\"\$NEW_P\\\" \\\"$MC_START_DIR\\\" | filter_stream \\\"\\\$FZF_QUERY\\\"')+refresh-preview\"
        " \
        --bind "alt-g:transform:
            HID=\"\"; case \"\$FZF_PROMPT\" in *hidden*) HID=\" [+hidden]\" ;; esac
            NEW_P=\"Global\${HID}: \"
            echo \"change-prompt(\$NEW_P)+reload-sync(bash -c 'rebuild_cache \\\"\$NEW_P\\\" \\\"$MC_START_DIR\\\" | filter_stream \\\"\\\$FZF_QUERY\\\"')+refresh-preview\"
        ")

    if [ -n "$DIR" ]; then
        case "$DIR" in
            "↺ "*)
                FULL_PATH="${DIR#↺ }"
                ;;
            *)
                TARGET="${DIR%/}"
                if [ -d "$HOME/$TARGET" ] && [[ "$INIT_MODE" == "Full" ]]; then
                    FULL_PATH="$HOME/$TARGET"
                elif [ -d "/$TARGET" ] && [ ! -d "$MC_START_DIR/$TARGET" ] && [ ! -d "$HOME/$TARGET" ]; then
                    FULL_PATH="/$TARGET"
                elif [ -d "$MC_START_DIR/$TARGET" ]; then
                    FULL_PATH="$MC_START_DIR/$TARGET"
                elif [ -d "$HOME/$TARGET" ]; then
                    FULL_PATH="$HOME/$TARGET"
                else
                    FULL_PATH="/$TARGET"
                fi
                ;;
        esac

        FULL_PATH=$(realpath -s "$FULL_PATH" 2>/dev/null || printf '%s' "$FULL_PATH")

        # Update LRU list (top $MAX_LRU unique paths)
        mkdir -p "${STATE_FILE%/*}"
        { printf '%s\n' "$FULL_PATH"; cat "$STATE_FILE" 2>/dev/null; } | awk '!seen[$0]++' | head -n "$MAX_LRU" > "${STATE_FILE}.tmp" && mv "${STATE_FILE}.tmp" "$STATE_FILE"

        if [[ "$SOCK" == "CD_ONLY" ]]; then
            printf '%s\n' "$FULL_PATH"
        else
            ESC_DIR=$(printf "%s" "$FULL_PATH" | sed 's/ /\\ /g')
            tmux -L "$SOCK" send-keys "cd $ESC_DIR" C-m
        fi
    fi
    exit 0
fi

# --- Normal mc wrapper startup ---
REAL_MC=$(PATH="/usr/bin:/bin" command -v mc)
if [ -z "$REAL_MC" ]; then
    echo "Error: System mc not found in /usr/bin or /bin" >&2
    exit 1
fi

SELF="$(realpath "$0")"
SOCK="mc-$$"
INIT_POPUP_MODE=""
INIT_POPUP_DIR="$PWD"
MC_ARGS=()

# Parse arguments safely (handles prepended alias flags like --xterm)
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            show_help
            exit 0
            ;;
        --cd)
            exec "$SELF" --popup CD_ONLY "$PWD" Full
            ;;
        --dir)
            INIT_POPUP_MODE="Dir"
            if [[ -n "$2" && "$2" != -* && -d "$2" ]]; then
                INIT_POPUP_DIR=$(realpath -s "$2")
                shift 2
            else
                INIT_POPUP_DIR="$PWD"
                shift
            fi
            ;;
        --full)
            INIT_POPUP_MODE="Full"
            INIT_POPUP_DIR="$PWD"
            shift
            ;;
        --global)
            INIT_POPUP_MODE="Global"
            INIT_POPUP_DIR="$PWD"
            shift
            ;;
        *)
            MC_ARGS+=("$1")
            shift
            ;;
    esac
done

# Start isolated detached tmux session
if [ ${#MC_ARGS[@]} -eq 0 ]; then
    tmux -L "$SOCK" -f /dev/null new-session -d -s mc "$REAL_MC"
else
    tmux -L "$SOCK" -f /dev/null new-session -d -s mc "$REAL_MC" "${MC_ARGS[@]}"
fi

# Configure tmux session (full height, mouse scrollback, instant Esc, folder popups)
tmux -L "$SOCK" source-file - << EOF
set -g status off
set -g mouse on
set -g history-limit 10000
set -g escape-time 0

bind -n WheelUpPane if-shell -F -t = "#{mouse_any_flag}" "send-keys -M" "if -Ft= '#{pane_in_mode}' 'send-keys -M' 'select-pane -t=; copy-mode -e; send-keys -M'"
bind -n WheelDownPane select-pane -t= \; send-keys -M

bind -n M-d display-popup -E -w 85% -h 70% -b rounded -d "#{pane_current_path}" "$SELF --popup $SOCK '' Dir"
bind -n M-f display-popup -E -w 85% -h 70% -b rounded -d "#{pane_current_path}" "$SELF --popup $SOCK '' Full"
bind -n M-g display-popup -E -w 85% -h 70% -b rounded -d "#{pane_current_path}" "$SELF --popup $SOCK '' Global"
EOF

# Trigger initial popup over mc panels if --dir, --full, or --global was provided
if [[ -n "$INIT_POPUP_MODE" ]]; then
    tmux -L "$SOCK" set-hook -g client-attached "display-popup -E -w 85% -h 70% -b rounded -d '$INIT_POPUP_DIR' '$SELF --popup $SOCK \"$INIT_POPUP_DIR\" $INIT_POPUP_MODE'"
fi

exec tmux -L "$SOCK" attach-session -t mc

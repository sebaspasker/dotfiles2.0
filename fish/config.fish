# VI mode
fish_vi_key_bindings

# Sin mensaje "Welcome to fish..."
set -g fish_greeting

# PATH
fish_add_path $HOME/.config/scripts
fish_add_path $HOME/.local/bin

# Aliases
alias pbpaste "xclip -selection clipboard -o"

# Zoxide
zoxide init fish | source

# Keybindings
source ~/.config/fish/keybind.fish

# Prompt
starship init fish | source

set -Ux CLAUDE_CODE_USE_OPENAI 1
set -Ux OPENAI_BASE_URL "http://localhost:11434/v1"
set -Ux OPENAI_MODEL "gemma4:e2b"
eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv fish)"

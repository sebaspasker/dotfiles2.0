# 
# KEYBINDINGS
# 

# Reverse search

function run_history_fzf
	bat ~/.local/share/fish/fish_history | grep cmd | sed -e 's/- cmd\://g' | fzf
end 

function fish_user_key_bindings
  # Ranger
	bind -M insert \co 'lf'

  # Rebinds Control+C to clear the input line.
	bind -M insert \cc kill-whole-line force-repaint

	# Reverse history
	bind -M insert \cr history-token-search-backward

	# Bytop
	bind -M insert \ct 'bpytop'

  # Fzf
	bind -M insert \cf 'cdfzf'

	# Vim command line mode
	bind -M insert \ce edit_command_buffer

	# Search in history
	# bind -M insert \ch 'history'

	#bind -M insert \ch run_history_fzf

	bind -M insert \cw tmux
end

 funcsave -q fish_user_key_bindings

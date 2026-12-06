# Installed by the kde-setup "Terminal setup" item. Remove with its uninstall.
if status is-interactive
    # fastfetch on every new terminal (CachyOS's own fish config does this too)
    if command -q fastfetch
        function fish_greeting
            fastfetch
        end
    end

    if command -q eza
        alias ls 'eza -al --color=always --group-directories-first --icons=always'
        alias la 'eza -a --color=always --group-directories-first --icons=always'
        alias ll 'eza -l --color=always --group-directories-first --icons=always --git'
        alias lt 'eza -aT --color=always --group-directories-first --icons=always'
    end

    if command -q bat
        alias cat 'bat --style=plain --paging=never'
    end

    if command -q starship
        starship init fish | source
    end
end

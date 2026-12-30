# Autocomplete dinâmico para o comando commiter (compatível com Bash e Zsh)

if [ -n "$ZSH_VERSION" ]; then
    autoload -U +X bashcompinit && bashcompinit
fi

_commiter_get_cached_list() {
    local tipo="$1" # "orgs" ou "templates"
    local config_dir="$HOME/.config/commiter"
    local cache_file="$config_dir/${tipo}_cache"
    local token_file="$config_dir/token"
    local config_file="$config_dir/config"
    local itens=""

    if [ "$tipo" = "orgs" ]; then
        itens="user"
        if [ -f "$config_file" ]; then
            local saved_owner
            saved_owner=$(grep -E '^DEFAULT_OWNER=' "$config_file" 2>/dev/null | cut -d'"' -f2)
            [ -n "$saved_owner" ] && [ "$saved_owner" != "user" ] && itens="$itens $saved_owner"
        fi
    elif [ "$tipo" = "templates" ]; then
        if [ -f "$config_file" ]; then
            local saved_tpl
            saved_tpl=$(grep -E '^DEFAULT_TEMPLATE=' "$config_file" 2>/dev/null | cut -d'"' -f2)
            [ -n "$saved_tpl" ] && itens="$saved_tpl"
        fi
    fi

    # Verifica se o cache existe, não está vazio e tem menos de 24h
    local atualizar_cache=1
    if [ -s "$cache_file" ]; then
        local agora mod_time
        agora=$(date +%s)
        mod_time=$(stat -c %Y "$cache_file" 2>/dev/null || stat -f %m "$cache_file" 2>/dev/null || echo 0)
        if [ $((agora - mod_time)) -lt 86400 ]; then
            atualizar_cache=0
        fi
    fi

    if [ "$atualizar_cache" -eq 1 ]; then
        mkdir -p "$config_dir"
        local fetched=""

        if command -v gh &> /dev/null && gh auth status &> /dev/null; then
            if [ "$tipo" = "orgs" ]; then
                fetched=$(gh api user/orgs --jq '.[].login' 2>/dev/null | tr '\n' ' ')
            else
                fetched=$(gh api "user/repos?per_page=100" --jq '.[] | select(.is_template == true) | .full_name' 2>/dev/null | tr '\n' ' ')
            fi
        else
            local token=""
            if [ -n "$GITHUB_TOKEN" ]; then
                token=$(printf '%s' "$GITHUB_TOKEN" | tr -d '[:space:]')
            elif [ -f "$token_file" ]; then
                token=$(tr -d '[:space:]' < "$token_file")
            elif [ -f "$HOME/.github_token" ]; then
                token=$(tr -d '[:space:]' < "$HOME/.github_token")
            fi

            if [ -n "$token" ]; then
                if [ "$tipo" = "orgs" ]; then
                    fetched=$(curl -sS --max-time 4 \
                        -H "Authorization: Bearer $token" \
                        -H "Accept: application/vnd.github+json" \
                        "https://api.github.com/user/orgs" 2>/dev/null | \
                        grep -o '"login"[[:space:]]*:[[:space:]]*"[^"]*"' | cut -d'"' -f4 | tr '\n' ' ')
                else
                    fetched=$(curl -sS --max-time 5 \
                        -H "Authorization: Bearer $token" \
                        -H "Accept: application/vnd.github+json" \
                        "https://api.github.com/user/repos?per_page=100" 2>/dev/null | \
                        tr '{' '\n' | grep '"is_template"[[:space:]]*:[[:space:]]*true' | \
                        grep -o '"full_name"[[:space:]]*:[[:space:]]*"[^"]*"' | cut -d'"' -f4 | tr '\n' ' ')
                fi
            fi
        fi

        if [ -n "$fetched" ]; then
            printf '%s\n' "$fetched" > "$cache_file"
        fi
    fi

    if [ -s "$cache_file" ]; then
        local cached
        cached=$(tr '\n' ' ' < "$cache_file" 2>/dev/null)
        [ -n "$cached" ] && itens="$itens $cached"
    fi

    printf '%s\n' $itens | awk 'NF && !seen[$0]++' | tr '\n' ' '
}

_commiter_completions() {
    local cur prev
    COMPREPLY=()
    cur="${COMP_WORDS[COMP_CWORD]}"
    prev="${COMP_WORDS[COMP_CWORD-1]}"

    local comandos="status pull sync config"
    local opcoes="-o --org -t --template -B --branch -p --private -P --public -b --open -f --force --no-gitignore -h --help"

    # Completa subcomandos de 'config'
    if [ "$prev" = "config" ]; then
        COMPREPLY=( $(compgen -W "nano edit" -- "$cur") )
        return 0
    fi

    # Completa organizações para '-o' ou '--org'
    if [ "$prev" = "-o" ] || [ "$prev" = "--org" ]; then
        local orgs
        orgs=$(_commiter_get_cached_list "orgs")
        COMPREPLY=( $(compgen -W "$orgs" -- "$cur") )
        return 0
    fi

    # Completa repositórios template para '-t' ou '--template'
    if [ "$prev" = "-t" ] || [ "$prev" = "--template" ]; then
        local tpls
        tpls=$(_commiter_get_cached_list "templates")
        COMPREPLY=( $(compgen -W "$tpls" -- "$cur") )
        return 0
    fi

    # Completa branches locais + sugestões comuns para '-B' ou '--branch'
    if [ "$prev" = "-B" ] || [ "$prev" = "--branch" ]; then
        local branches="main master dev develop staging"
        if [ -d ".git" ]; then
            local local_branches
            local_branches=$(git branch --format='%(refname:short)' 2>/dev/null | tr '\n' ' ')
            branches="$local_branches $branches"
        fi
        COMPREPLY=( $(compgen -W "$branches" -- "$cur") )
        return 0
    fi

    # Sugere flags se começar com '-'
    if [[ "$cur" == -* ]]; then
        COMPREPLY=( $(compgen -W "$opcoes" -- "$cur") )
        return 0
    fi

    # Na primeira posição, sugere comandos e flags
    if [ "$COMP_CWORD" -eq 1 ]; then
        COMPREPLY=( $(compgen -W "$comandos $opcoes" -- "$cur") )
        return 0
    fi

    # Nas demais posições, sugere apenas flags
    COMPREPLY=( $(compgen -W "$opcoes" -- "$cur") )
    return 0
}

complete -F _commiter_completions commiter

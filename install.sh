#!/bin/bash

set -e

REPO_SLUG="ronikeury/commiter"
RAW_BASE_URL="https://raw.githubusercontent.com/${REPO_SLUG}/main"

BIN_DIR="$HOME/.local/bin"
CONFIG_DIR="$HOME/.config/commiter"

# Descobre o diretório local SOMENTE se não estiver rodando via pipe (curl | bash)
SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]}" ] && [ "${BASH_SOURCE[0]}" != "bash" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

echo "=== Instalador Automático do Commiter ==="

mkdir -p "$BIN_DIR"
mkdir -p "$CONFIG_DIR"

# 1. Instala o executável principal (local se existir na mesma pasta, senão baixa do GitHub)
if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/commiter.sh" ]; then
    cp "$SCRIPT_DIR/commiter.sh" "$BIN_DIR/commiter"
    echo "[1/4] Comando 'commiter' instalado localmente em $BIN_DIR/commiter"
else
    echo "[1/4] Baixando 'commiter.sh' de ${REPO_SLUG}..."
    if ! curl -fsSL "${RAW_BASE_URL}/commiter.sh" -o "${BIN_DIR}/commiter.tmp"; then
        echo "ERRO: Não foi possível baixar commiter.sh de ${RAW_BASE_URL}/commiter.sh"
        rm -f "${BIN_DIR}/commiter.tmp"
        exit 1
    fi
    mv "${BIN_DIR}/commiter.tmp" "$BIN_DIR/commiter"
    echo "      -> Instalado em $BIN_DIR/commiter"
fi
chmod +x "$BIN_DIR/commiter"

# 2. Instala o autocomplete (local se existir na mesma pasta, senão baixa do GitHub)
if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/commiter-completion.bash" ]; then
    cp "$SCRIPT_DIR/commiter-completion.bash" "$CONFIG_DIR/commiter-completion.bash"
    echo "[2/4] Autocomplete instalado localmente em $CONFIG_DIR/commiter-completion.bash"
else
    echo "[2/4] Baixando 'commiter-completion.bash' de ${REPO_SLUG}..."
    if curl -fsSL "${RAW_BASE_URL}/commiter-completion.bash" -o "${CONFIG_DIR}/commiter-completion.bash.tmp"; then
        mv "${CONFIG_DIR}/commiter-completion.bash.tmp" "$CONFIG_DIR/commiter-completion.bash"
        echo "      -> Instalado em $CONFIG_DIR/commiter-completion.bash"
    else
        rm -f "${CONFIG_DIR}/commiter-completion.bash.tmp"
        echo "      -> AVISO: Não foi possível baixar o autocomplete (pulando etapa)."
    fi
fi

# 3. Configura PATH e autocomplete no .bashrc e .zshrc
PATH_LINE='export PATH="$HOME/.local/bin:$PATH"'
COMP_LINE='[ -f "$HOME/.config/commiter/commiter-completion.bash" ] && source "$HOME/.config/commiter/commiter-completion.bash"'

configurar_shell_rc() {
    local rc_file="$1"
    if [ -f "$rc_file" ]; then
        if ! grep -Fq '.local/bin' "$rc_file"; then
            printf '\n# Adiciona ~/.local/bin ao PATH\n%s\n' "$PATH_LINE" >> "$rc_file"
            echo "      -> PATH adicionado em $rc_file"
        fi
        if [ -f "$CONFIG_DIR/commiter-completion.bash" ] && ! grep -Fq 'commiter-completion.bash' "$rc_file"; then
            printf '\n# Autocomplete do commiter\n%s\n' "$COMP_LINE" >> "$rc_file"
            echo "      -> Autocomplete adicionado em $rc_file"
        fi
    fi
}

echo "[3/4] Configurando perfis do shell (.bashrc / .zshrc)..."
if [ ! -f "$HOME/.bashrc" ] && [ ! -f "$HOME/.zshrc" ]; then
    touch "$HOME/.bashrc"
fi
configurar_shell_rc "$HOME/.bashrc"
configurar_shell_rc "$HOME/.zshrc"

# 4. Limpa caches antigos para forçar atualização na próxima execução
rm -f "$CONFIG_DIR/orgs_cache" "$CONFIG_DIR/templates_cache" "$CONFIG_DIR/latest_version"

INSTALADA=$("$BIN_DIR/commiter" --version 2>/dev/null || echo "commiter")
echo "[4/4] Instalação concluída! ($INSTALADA)"
echo ""
echo "Comandos úteis:"
echo "  - Recarregar terminal:  source ~/.bashrc   (ou source ~/.zshrc)"
echo "  - Configurar preferências: commiter config"
echo "  - Atualizar no futuro:  commiter update   (ou commiter u)"
#linha de teste

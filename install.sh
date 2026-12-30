#!/bin/bash

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="$HOME/.local/bin"
CONFIG_DIR="$HOME/.config/commiter"
SOURCE_SCRIPT="$SCRIPT_DIR/commiter.sh"
SOURCE_COMPLETION="$SCRIPT_DIR/commiter-completion.bash"

echo "=== Instalador Automático do Commiter ==="

# 1. Verifica se os arquivos estão na mesma pasta que o install.sh
if [ ! -f "$SOURCE_SCRIPT" ]; then
    echo "ERRO: Arquivo 'commiter.sh' não encontrado em $SCRIPT_DIR."
    echo "Certifique-se de manter install.sh, commiter.sh e commiter-completion.bash na mesma pasta."
    exit 1
fi

# 2. Cria diretórios necessários
mkdir -p "$BIN_DIR"
mkdir -p "$CONFIG_DIR"

# 3. Instala o executável principal em ~/.local/bin/commiter
cp "$SOURCE_SCRIPT" "$BIN_DIR/commiter"
chmod +x "$BIN_DIR/commiter"
echo "[1/4] Comando 'commiter' instalado em $BIN_DIR/commiter"

# 4. Instala o script de autocomplete se estiver presente
if [ -f "$SOURCE_COMPLETION" ]; then
    cp "$SOURCE_COMPLETION" "$CONFIG_DIR/commiter-completion.bash"
    echo "[2/4] Autocomplete instalado em $CONFIG_DIR/commiter-completion.bash"
else
    echo "[2/4] AVISO: 'commiter-completion.bash' não encontrado (pulando autocomplete)."
fi

# 5. Garante que ~/.local/bin esteja no PATH do Bash e/ou Zsh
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
# Se nenhum dos dois existir, cria ~/.bashrc
if [ ! -f "$HOME/.bashrc" ] && [ ! -f "$HOME/.zshrc" ]; then
    touch "$HOME/.bashrc"
fi
configurar_shell_rc "$HOME/.bashrc"
configurar_shell_rc "$HOME/.zshrc"

# 6. Limpa caches antigos para forçar atualização na primeira execução
rm -f "$CONFIG_DIR/orgs_cache" "$CONFIG_DIR/templates_cache"

echo "[4/4] Instalação concluída com sucesso!"
echo ""
echo "Próximos passos:"
echo "  1. Recarregue seu terminal rodando:  source ~/.bashrc   (ou source ~/.zshrc)"
echo "  2. Configure seu nome, email e token: commiter config"
echo "  3. Use 'commiter -h' para ver todas as opções disponíveis."

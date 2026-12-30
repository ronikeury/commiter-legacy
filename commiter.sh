#!/bin/bash

COMMITER_VERSION="1.1.1"
REPO_SLUG="ronikeury/commiter"
RAW_BASE_URL="https://raw.githubusercontent.com/${REPO_SLUG}/main"

CONFIG_DIR="$HOME/.config/commiter"
CONFIG_FILE="$CONFIG_DIR/config"
TOKEN_FILE="$CONFIG_DIR/token"
ORGS_CACHE_FILE="$CONFIG_DIR/orgs_cache"
TEMPLATES_CACHE_FILE="$CONFIG_DIR/templates_cache"
VERSION_CACHE_FILE="$CONFIG_DIR/latest_version"
GLOBAL_GITIGNORE="$CONFIG_DIR/gitignore_template"
API_BASE="https://api.github.com"

# Cria estrutura limpa em ~/.config/commiter na primeira execução
mkdir -p "$CONFIG_DIR"

# Migra automaticamente ~/.github_token antigo para ~/.config/commiter/token se existir
if [ -f "$HOME/.github_token" ] && [ ! -f "$TOKEN_FILE" ]; then
    mv "$HOME/.github_token" "$TOKEN_FILE"
    chmod 600 "$TOKEN_FILE"
fi

# Cria arquivo de configurações padrão caso não exista
if [ ! -f "$CONFIG_FILE" ]; then
    cat << 'EOF' > "$CONFIG_FILE"
# Configurações padrão do commiter
DEFAULT_GIT_NAME=""
DEFAULT_GIT_EMAIL=""
DEFAULT_OWNER=""          # Ex: "user", "keuryns", "keurynbackup" ou "" para perguntar
DEFAULT_VISIBILITY=""     # "private", "public" ou "" para perguntar
DEFAULT_BRANCH="main"     # Nome da branch inicial para novos repositórios (ex: "main", "master", "dev")
DEFAULT_TEMPLATE=""       # Template padrão opcional (ex: "user/meu-template" ou "")
AUTO_OPEN="false"         # "true" ou "false"
AUTO_GITIGNORE="true"     # "true" ou "false"
MAX_FILE_SIZE_MB="95"     # Alerta para arquivos próximos ao limite de 100MB do GitHub
EOF
fi

# Cria template padrão de .gitignore caso ainda não exista em ~/.config/commiter
if [ ! -f "$GLOBAL_GITIGNORE" ]; then
    cat << 'EOF' > "$GLOBAL_GITIGNORE"
# Ambientes e Segredos
.env
.env.*
*.pem
*.key
.github_token

# Node / Web
node_modules/
dist/
build/
.next/
.nuxt/
npm-debug.log*
yarn-error.log*

# Python
__pycache__/
*.py[cod]
.venv/
venv/
env/
.pytest_cache/

# IDEs e Sistema
.vscode/
.idea/
.DS_Store
Thumbs.db
*.swp
*.log
EOF
fi

# Carrega preferências salvas em ~/.config/commiter/config
# shellcheck source=/dev/null
source "$CONFIG_FILE"
: "${DEFAULT_BRANCH:=main}"

salvar_config() {
    cat << EOF > "$CONFIG_FILE"
# Configurações padrão do commiter
DEFAULT_GIT_NAME="$DEFAULT_GIT_NAME"
DEFAULT_GIT_EMAIL="$DEFAULT_GIT_EMAIL"
DEFAULT_OWNER="$DEFAULT_OWNER"
DEFAULT_VISIBILITY="$DEFAULT_VISIBILITY"
DEFAULT_BRANCH="$DEFAULT_BRANCH"
DEFAULT_TEMPLATE="$DEFAULT_TEMPLATE"
AUTO_OPEN="$AUTO_OPEN"
AUTO_GITIGNORE="$AUTO_GITIGNORE"
MAX_FILE_SIZE_MB="$MAX_FILE_SIZE_MB"
EOF
}

localizar_token() {
    if [ -n "$GITHUB_TOKEN" ]; then
        printf '%s' "$GITHUB_TOKEN" | tr -d '[:space:]'
    elif [ -f "$TOKEN_FILE" ]; then
        tr -d '[:space:]' < "$TOKEN_FILE"
    elif [ -f "$HOME/.github_token" ]; then
        tr -d '[:space:]' < "$HOME/.github_token"
    elif [ -f ".github_token" ]; then
        tr -d '[:space:]' < .github_token
    fi
}

# Atualiza caches de orgs, templates e checa versão remota em segundo plano (sem atrasar o comando)
atualizar_caches() {
    local token_atual
    token_atual=$(localizar_token)
    (
        local fetched_orgs=""
        local fetched_templates=""

        if command -v gh &> /dev/null && gh auth status &> /dev/null; then
            fetched_orgs=$(gh api user/orgs --jq '.[].login' 2>/dev/null | tr '\n' ' ')
            fetched_templates=$(gh api "user/repos?per_page=100" --jq '.[] | select(.is_template == true) | .full_name' 2>/dev/null | tr '\n' ' ')
        elif [ -n "$token_atual" ]; then
            fetched_orgs=$(curl -sS --max-time 4 \
                -H "Authorization: Bearer $token_atual" \
                -H "Accept: application/vnd.github+json" \
                "${API_BASE}/user/orgs" 2>/dev/null | \
                grep -o '"login"[[:space:]]*:[[:space:]]*"[^"]*"' | cut -d'"' -f4 | tr '\n' ' ')

            fetched_templates=$(curl -sS --max-time 5 \
                -H "Authorization: Bearer $token_atual" \
                -H "Accept: application/vnd.github+json" \
                "${API_BASE}/user/repos?per_page=100" 2>/dev/null | \
                tr '{' '\n' | grep '"is_template"[[:space:]]*:[[:space:]]*true' | \
                grep -o '"full_name"[[:space:]]*:[[:space:]]*"[^"]*"' | cut -d'"' -f4 | tr '\n' ' ')
        fi

        if [ -n "$fetched_orgs" ]; then
            printf '%s\n' "$fetched_orgs" > "${ORGS_CACHE_FILE}.tmp" && mv "${ORGS_CACHE_FILE}.tmp" "$ORGS_CACHE_FILE"
        fi
        if [ -n "$fetched_templates" ]; then
            printf '%s\n' "$fetched_templates" > "${TEMPLATES_CACHE_FILE}.tmp" && mv "${TEMPLATES_CACHE_FILE}.tmp" "$TEMPLATES_CACHE_FILE"
        fi

        # Verifica versão mais recente no repositório remoto (máx 1 vez a cada 6 horas)
        local checar_ver=1
        if [ -f "$VERSION_CACHE_FILE" ]; then
            local agora mod_time
            agora=$(date +%s)
            mod_time=$(stat -c %Y "$VERSION_CACHE_FILE" 2>/dev/null || stat -f %m "$VERSION_CACHE_FILE" 2>/dev/null || echo 0)
            [ $((agora - mod_time)) -lt 21600 ] && checar_ver=0
        fi

        if [ "$checar_ver" -eq 1 ]; then
            local remote_ver
            remote_ver=$(curl -fsSL --max-time 4 "${RAW_BASE_URL}/commiter.sh" 2>/dev/null | \
                grep -m1 '^COMMITER_VERSION=' | cut -d'"' -f2 | tr -d '[:space:]')
            if [ -n "$remote_ver" ]; then
                printf '%s\n' "$remote_ver" > "${VERSION_CACHE_FILE}.tmp" && mv "${VERSION_CACHE_FILE}.tmp" "$VERSION_CACHE_FILE"
            fi
        fi
    ) >/dev/null 2>&1 &
}

# Compara versões semânticas (retorna 0 se $1 > $2)
versao_maior() {
    [ "$1" = "$2" ] && return 1
    local maior
    maior=$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n1)
    [ "$maior" = "$1" ]
}

notificar_atualizacao() {
    if [ -s "$VERSION_CACHE_FILE" ]; then
        local remote_ver
        remote_ver=$(tr -d '[:space:]' < "$VERSION_CACHE_FILE" 2>/dev/null)
        if [ -n "$remote_ver" ] && versao_maior "$remote_ver" "$COMMITER_VERSION"; then
            echo ""
            echo "💡 Nova atualização disponível para o commiter: v${remote_ver} (atual: v${COMMITER_VERSION})."
            echo "   Rode 'commiter update' ou 'commiter u' para atualizar automaticamente."
        fi
    fi
}

# Subcomando: commiter update | u
if [ "$1" = "update" ] || [ "$1" = "u" ]; then
    echo "=== Atualizando Commiter a partir de ${REPO_SLUG} ==="
    if ! command -v curl &> /dev/null; then
        echo "ERRO: O comando 'curl' não está instalado nesta máquina."
        exit 1
    fi

    # Limpa cache de versão antes de atualizar
    rm -f "$VERSION_CACHE_FILE"

    if curl -fsSL "${RAW_BASE_URL}/install.sh" | bash; then
        echo ""
        echo "Dica: Rode 'source ~/.bashrc' (ou 'source ~/.zshrc') se o autocomplete também foi atualizado."
        exit 0
    else
        echo "ERRO: Falha ao baixar ou executar o instalador remoto em ${RAW_BASE_URL}/install.sh."
        echo "Verifique se o repositório '${REPO_SLUG}' está público no GitHub e possui o arquivo 'install.sh' na branch 'main'."
        exit 1
    fi
fi

# Subcomando: commiter --version | -v
if [ "$1" = "--version" ] || [ "$1" = "-v" ]; then
    echo "commiter v${COMMITER_VERSION} (${REPO_SLUG})"
    notificar_atualizacao
    exit 0
fi

menu_config() {
    while true; do
        echo ""
        echo "=== Configurações do Commiter v${COMMITER_VERSION} ($CONFIG_FILE) ==="
        echo "  1) Nome padrão Git:         ${DEFAULT_GIT_NAME:-"(não definido)"}"
        echo "  2) Email padrão Git:        ${DEFAULT_GIT_EMAIL:-"(não definido)"}"
        echo "  3) Dono/Org padrão:         ${DEFAULT_OWNER:-"(perguntar sempre)"}"
        echo "  4) Visibilidade padrão:     ${DEFAULT_VISIBILITY:-"(perguntar sempre)"}"
        echo "  5) Branch inicial padrão:   ${DEFAULT_BRANCH:-"main"}"
        echo "  6) Template padrão:         ${DEFAULT_TEMPLATE:-"(nenhum)"}"
        echo "  7) Abrir navegador no push: $AUTO_OPEN"
        echo "  8) .gitignore automático:   $AUTO_GITIGNORE"
        echo "  9) Limite alerta arquivo:   ${MAX_FILE_SIZE_MB}MB"
        echo " 10) Atualizar Token GitHub"
        echo " 11) Abrir arquivo no nano"
        echo "  0) Sair"
        read -p "Escolha uma opção [0-11]: " OPT

        case "$OPT" in
            1)
                read -p "Novo nome padrão Git: " DEFAULT_GIT_NAME
                salvar_config
                ;;
            2)
                read -p "Novo email padrão Git: " DEFAULT_GIT_EMAIL
                salvar_config
                ;;
            3)
                read -p "Dono/Org padrão ('user', nome da org ou Enter para perguntar sempre): " DEFAULT_OWNER
                salvar_config
                ;;
            4)
                read -p "Visibilidade padrão ('private', 'public' ou Enter para perguntar sempre): " DEFAULT_VISIBILITY
                salvar_config
                ;;
            5)
                read -p "Branch inicial padrão (ex: main, master, dev): " NOVA_BRANCH
                [ -n "$NOVA_BRANCH" ] && DEFAULT_BRANCH="$NOVA_BRANCH"
                salvar_config
                ;;
            6)
                read -p "Template padrão ('dono/repo-template' ou Enter para nenhum): " DEFAULT_TEMPLATE
                salvar_config
                ;;
            7)
                if [ "$AUTO_OPEN" = "true" ]; then AUTO_OPEN="false"; else AUTO_OPEN="true"; fi
                salvar_config
                ;;
            8)
                if [ "$AUTO_GITIGNORE" = "true" ]; then AUTO_GITIGNORE="false"; else AUTO_GITIGNORE="true"; fi
                salvar_config
                ;;
            9)
                read -p "Tamanho máximo em MB antes de alertar: " NOVO_LIMITE
                [ -n "$NOVO_LIMITE" ] && MAX_FILE_SIZE_MB="$NOVO_LIMITE"
                salvar_config
                ;;
            10)
                read -s -p "Cole seu novo Token GitHub (não aparece ao digitar): " NOVO_TOKEN
                echo ""
                if [ -n "$NOVO_TOKEN" ]; then
                    printf '%s\n' "$NOVO_TOKEN" | tr -d '[:space:]' > "$TOKEN_FILE"
                    chmod 600 "$TOKEN_FILE"
                    atualizar_caches
                    echo "Token salvo com sucesso em $TOKEN_FILE."
                fi
                ;;
            11)
                ${EDITOR:-nano} "$CONFIG_FILE"
                # shellcheck source=/dev/null
                source "$CONFIG_FILE"
                ;;
            0)
                notificar_atualizacao
                exit 0
                ;;
            *)
                echo "Opção inválida."
                ;;
        esac
    done
}

# Subcomando: commiter config
if [ "$1" = "config" ]; then
    if [ "$2" = "nano" ] || [ "$2" = "edit" ]; then
        ${EDITOR:-nano} "$CONFIG_FILE"
        exit 0
    fi
    menu_config
    exit 0
fi

# Trava de segurança: impede rodar na pasta Home (~) ou na raiz (/)
if [ "$(pwd)" = "$HOME" ] || [ "$(pwd)" = "/" ]; then
    echo "ERRO: Por segurança, não execute este comando diretamente na sua pasta Home ou na raiz do sistema."
    exit 1
fi

# Subcomando: commiter status
if [ "$1" = "status" ]; then
    atualizar_caches
    echo "=== Status do Commiter v${COMMITER_VERSION} ==="
    echo "Pasta atual: $(pwd)"
    if [ ! -d ".git" ]; then
        echo "Status Git:  Não é um repositório Git ainda (será criado na branch '${DEFAULT_BRANCH:-main}')."
        notificar_atualizacao
        exit 0
    fi

    REPO_URL=$(git remote get-url origin 2>/dev/null)
    REPO_LIMPO=$(echo "${REPO_URL:-"(nenhum repositório vinculado)"}" | sed -E 's|https://[^@]+@|https://|')
    BRANCH=$(git branch --show-current)
    [ -z "$BRANCH" ] && BRANCH="(sem commits ainda)"

    echo "Repositório: $REPO_LIMPO"
    echo "Branch:      $BRANCH"

    UPSTREAM=$(git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null)
    if [ -n "$UPSTREAM" ]; then
        AHEAD=$(git rev-list --count "${UPSTREAM}..HEAD" 2>/dev/null || echo 0)
        BEHIND=$(git rev-list --count "HEAD..${UPSTREAM}" 2>/dev/null || echo 0)
        echo "Sincronia:   ${AHEAD} commit(s) à frente, ${BEHIND} atrás de $UPSTREAM"
    fi

    echo ""
    ALTERACOES=$(git status --short)
    if [ -z "$ALTERACOES" ]; then
        echo "Arquivos:    Nenhuma alteração pendente (tudo limpo)."
    else
        echo "Arquivos modificados/novos:"
        git status --short
    fi
    notificar_atualizacao
    exit 0
fi

# Subcomando: commiter pull / sync
if [ "$1" = "pull" ] || [ "$1" = "sync" ]; then
    if [ ! -d ".git" ]; then
        echo "ERRO: Esta pasta ainda não é um repositório Git."
        exit 1
    fi

    REPO_URL=$(git remote get-url origin 2>/dev/null)
    if [ -z "$REPO_URL" ]; then
        echo "ERRO: Nenhum repositório remoto 'origin' configurado nesta pasta."
        exit 1
    fi

    atualizar_caches
    BRANCH=$(git branch --show-current)
    [ -z "$BRANCH" ] && BRANCH="${DEFAULT_BRANCH:-main}"
    TOKEN=$(localizar_token)

    echo "=== Sincronizando alterações do GitHub ($BRANCH) ==="
    if command -v gh &> /dev/null && gh auth status &> /dev/null; then
        gh auth setup-git
        git pull --rebase origin "$BRANCH"
    elif [ -n "$TOKEN" ]; then
        AUTH_URL=$(echo "$REPO_URL" | sed -E "s|https://([^@]+@)?|https://x-access-token:${TOKEN}@|")
        git -c credential.helper= pull --rebase "$AUTH_URL" "$BRANCH"
    else
        git pull --rebase origin "$BRANCH"
    fi
    echo "=== Sincronização concluída! ==="
    notificar_atualizacao
    exit 0
fi

# --- PARSE DE FLAGS ---
ORG_FLAG="$DEFAULT_OWNER"
VIS_FLAG="$DEFAULT_VISIBILITY"
BRANCH_FLAG=""
TEMPLATE_FLAG="$DEFAULT_TEMPLATE"
OPEN_BROWSER="$AUTO_OPEN"
USE_GITIGNORE="$AUTO_GITIGNORE"
FORCE_PUSH="false"
MENSAGEM_COMMIT=""

show_help() {
    cat << EOF
Commiter v${COMMITER_VERSION} — Automação rápida de repositórios GitHub
Uso: commiter [comando|opções] ["mensagem do commit"]

Comandos:
  "mensagem"             Cria repo (se novo) OU atualiza repo existente (add + commit + pull/push)
  status                 Mostra o repositório vinculado, branch atual e arquivos modificados
  pull | sync            Apenas baixa atualizações remotas do GitHub para sua pasta (git pull --rebase)
  config                 Abre o menu interativo de configurações
  config nano            Abre ~/.config/commiter/config diretamente no nano
  update | u             Atualiza o commiter para a versão mais recente direto do GitHub

Opções:
  -o, --org <nome>       Define o dono/organização sem menu (ex: -o keurynbackup ou -o user)
  -t, --template <repo>  Cria repositório novo a partir de um template (ex: -t user/meu-molde)
  -B, --branch <nome>    Define a branch inicial ou troca a branch atual (ex: -B dev)
  -p, --private          Cria repositório como privado sem perguntar
  -P, --public           Cria repositório como público sem perguntar
  -b, --open             Abre o repositório no navegador após o push
  -f, --force            Força o envio com segurança (--force-with-lease) sem fazer pull antes
      --no-gitignore     Não cria .gitignore automático caso a pasta não tenha um
  -v, --version          Mostra a versão instalada
  -h, --help             Mostra esta ajuda

Arquivos em $CONFIG_DIR:
  - config               Preferências padrão (nome, email, org, visibilidade, branch, template)
  - token                Token de acesso ao GitHub
  - gitignore_template   Modelo padrão de .gitignore
  - orgs_cache           Cache automático de organizações para o autocomplete
  - templates_cache      Cache automático de repositórios template para o autocomplete
  - latest_version       Cache da verificação de atualização
EOF
    notificar_atualizacao
    exit 0
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -o|--org)
            ORG_FLAG="$2"
            shift 2
            ;;
        -t|--template)
            TEMPLATE_FLAG="$2"
            shift 2
            ;;
        -B|--branch)
            BRANCH_FLAG="$2"
            shift 2
            ;;
        -p|--private)
            VIS_FLAG="private"
            shift
            ;;
        -P|--public)
            VIS_FLAG="public"
            shift
            ;;
        -b|--open)
            OPEN_BROWSER="true"
            shift
            ;;
        -f|--force)
            FORCE_PUSH="true"
            shift
            ;;
        --no-gitignore)
            USE_GITIGNORE="false"
            shift
            ;;
        -v|--version)
            echo "commiter v${COMMITER_VERSION}"
            exit 0
            ;;
        -h|--help)
            show_help
            ;;
        -*)
            echo "Opção desconhecida: $1 (use -h para ajuda)"
            exit 1
            ;;
        *)
            MENSAGEM_COMMIT="$1"
            shift
            ;;
    esac
done

[ -z "$MENSAGEM_COMMIT" ] && MENSAGEM_COMMIT="feat: atualiza arquivos e pastas do projeto"
NOME_PASTA=$(basename "$(pwd)" | tr -d '\n')

# Atualiza caches de orgs, templates e versão em segundo plano
atualizar_caches

echo "=== Iniciando envio da pasta: $NOME_PASTA ==="

# 1. Localiza o Token ("o que encontrar primeiro")
TOKEN=$(localizar_token)

# 2. Cria .gitignore a partir de ~/.config/commiter/gitignore_template se não houver na pasta
if [ "$USE_GITIGNORE" = "true" ] && [ ! -f ".gitignore" ]; then
    cp "$GLOBAL_GITIGNORE" ".gitignore"
    echo "[0/5] Arquivo .gitignore criado a partir de $GLOBAL_GITIGNORE"
fi

# 3. Verifica arquivos grandes acima do limite configurado (padrão 95MB)
LIMITE_BYTES=$((${MAX_FILE_SIZE_MB:-95} * 1024 * 1024))
ARQUIVOS_GRANDES=$(find . -path ./.git -prune -o -type f -size +"${LIMITE_BYTES}c" -print 2>/dev/null)
if [ -n "$ARQUIVOS_GRANDES" ]; then
    echo "AVISO: Arquivos maiores que ${MAX_FILE_SIZE_MB}MB detectados (o GitHub bloqueia arquivos > 100MB):"
    echo "$ARQUIVOS_GRANDES"
    read -p "Deseja continuar mesmo assim? (s/n): " CONT_GRANDE
    [[ ! "$CONT_GRANDE" =~ ^[Ss]$ ]] && exit 1
fi

# 4. Inicializa o Git e detecta/define a branch personalizada
TARGET_BRANCH="${BRANCH_FLAG:-${DEFAULT_BRANCH:-main}}"
if [ ! -d ".git" ]; then
    echo "[1/5] Inicializando repositório Git na branch '$TARGET_BRANCH'..."
    git init
    git branch -M "$TARGET_BRANCH"
elif [ -n "$BRANCH_FLAG" ]; then
    CURRENT_B=$(git branch --show-current)
    if [ "$CURRENT_B" != "$BRANCH_FLAG" ]; then
        echo "[1/5] Alternando/criando branch '$BRANCH_FLAG'..."
        git checkout -B "$BRANCH_FLAG"
    fi
fi
BRANCH=$(git branch --show-current)
[ -z "$BRANCH" ] && BRANCH="$TARGET_BRANCH"

# 5. Configura autor usando o config padrão ou perguntando uma única vez
if [ -z "$(git config user.email)" ]; then
    if [ -n "$DEFAULT_GIT_EMAIL" ]; then
        git config user.email "$DEFAULT_GIT_EMAIL"
    else
        read -p "Digite seu email do GitHub para o commit: " GIT_EMAIL
        git config user.email "$GIT_EMAIL"
        read -p "Deseja salvar '$GIT_EMAIL' como email padrão no config? (s/n): " SALVAR_AUTOR
        if [[ "$SALVAR_AUTOR" =~ ^[Ss]$ ]]; then
            DEFAULT_GIT_EMAIL="$GIT_EMAIL"
            salvar_config
        fi
    fi
fi

if [ -z "$(git config user.name)" ]; then
    if [ -n "$DEFAULT_GIT_NAME" ]; then
        git config user.name "$DEFAULT_GIT_NAME"
    else
        read -p "Digite seu nome de usuário para o commit: " GIT_NAME
        git config user.name "$GIT_NAME"
        read -p "Deseja salvar '$GIT_NAME' como nome padrão no config? (s/n): " SALVAR_NOME
        if [[ "$SALVAR_NOME" =~ ^[Ss]$ ]]; then
            DEFAULT_GIT_NAME="$GIT_NAME"
            salvar_config
        fi
    fi
fi

# 6. Verifica se já existe remote 'origin'; se não, cria (normal ou via template) ou vincula
REPO_URL=$(git remote get-url origin 2>/dev/null)
CRIADO_DE_TEMPLATE="false"

if [ -z "$REPO_URL" ]; then
    echo "[2/5] Nenhum repositório remoto vinculado."

    if [ -n "$ORG_FLAG" ] || [ -n "$TEMPLATE_FLAG" ]; then
        CRIAR="s"
    else
        read -p "Deseja CRIAR um repositório novo no GitHub chamado '$NOME_PASTA'? (s/n): " CRIAR
    fi

    if [[ "$CRIAR" =~ ^[Ss]$ ]]; then
        DONO_SELECIONADO=""
        USUARIO_ATUAL=""

        if command -v gh &> /dev/null && gh auth status &> /dev/null; then
            USUARIO_ATUAL=$(gh api user --jq '.login' 2>/dev/null)
        elif [ -n "$TOKEN" ]; then
            USER_JSON=$(curl -sS -H "Authorization: Bearer $TOKEN" -H "Accept: application/vnd.github+json" "${API_BASE}/user")
            USUARIO_ATUAL=$(echo "$USER_JSON" | grep -o '"login"[[:space:]]*:[[:space:]]*"[^"]*"' | head -n1 | cut -d'"' -f4 | tr -d '[:space:]')
        fi

        if [ -n "$ORG_FLAG" ]; then
            if [ "$ORG_FLAG" = "user" ] || [ "$ORG_FLAG" = "$USUARIO_ATUAL" ]; then
                DONO_SELECIONADO="USER"
            else
                DONO_SELECIONADO="$ORG_FLAG"
            fi
        else
            echo "Buscando sua conta e organizações..."
            ORGS=""
            EXIBE_USER="${USUARIO_ATUAL:-Conta Pessoal}"

            if command -v gh &> /dev/null && gh auth status &> /dev/null; then
                ORGS=$(gh api user/orgs --jq '.[].login' 2>/dev/null)
            elif [ -n "$TOKEN" ]; then
                ORGS_JSON=$(curl -sS -H "Authorization: Bearer $TOKEN" -H "Accept: application/vnd.github+json" "${API_BASE}/user/orgs")
                ORGS=$(echo "$ORGS_JSON" | grep -o '"login"[[:space:]]*:[[:space:]]*"[^"]*"' | cut -d'"' -f4 | tr -d '\r')
            fi

            OPCOES=("$EXIBE_USER (Conta Pessoal)")
            DONOS=("USER")
            for ORG in $ORGS; do
                ORG_LIMPO=$(printf '%s' "$ORG" | tr -d '[:space:]')
                [ -z "$ORG_LIMPO" ] && continue
                OPCOES+=("$ORG_LIMPO (Organização)")
                DONOS+=("$ORG_LIMPO")
            done

            echo "Onde deseja criar o repositório?"
            for i in "${!OPCOES[@]}"; do
                echo "  $((i+1))) ${OPCOES[$i]}"
            done

            read -p "Escolha o número [1-${#OPCOES[@]}]: " ESCOLHA
            INDICE=$((ESCOLHA-1))

            if [ -z "${DONOS[$INDICE]}" ]; then
                echo "Opção inválida."
                exit 1
            fi

            DONO_SELECIONADO="${DONOS[$INDICE]}"
        fi

        # Define visibilidade
        if [ "$VIS_FLAG" = "public" ]; then
            PRIVADO="false"
            GH_FLAG="--public"
        elif [ "$VIS_FLAG" = "private" ]; then
            PRIVADO="true"
            GH_FLAG="--private"
        else
            read -p "Visibilidade — (1) Privado ou (2) Público?: " VIS_OPCAO
            if [ "$VIS_OPCAO" = "2" ]; then
                PRIVADO="false"
                GH_FLAG="--public"
            else
                PRIVADO="true"
                GH_FLAG="--private"
            fi
        fi

        # Resolve formato do template
        TEMPLATE_RESOLVIDO=""
        if [ -n "$TEMPLATE_FLAG" ]; then
            if [[ "$TEMPLATE_FLAG" == user/* ]]; then
                TEMPLATE_RESOLVIDO="${USUARIO_ATUAL}/${TEMPLATE_FLAG#user/}"
            elif [[ "$TEMPLATE_FLAG" != */* ]]; then
                if [ "$DONO_SELECIONADO" = "USER" ]; then
                    TEMPLATE_RESOLVIDO="${USUARIO_ATUAL}/${TEMPLATE_FLAG}"
                else
                    TEMPLATE_RESOLVIDO="${DONO_SELECIONADO}/${TEMPLATE_FLAG}"
                fi
            else
                TEMPLATE_RESOLVIDO="$TEMPLATE_FLAG"
            fi
        fi

        if [ "$DONO_SELECIONADO" = "USER" ]; then
            API_URL="${API_BASE}/user/repos"
            GH_REPO_TARGET="$NOME_PASTA"
            DEST_OWNER_NAME="$USUARIO_ATUAL"
        else
            API_URL="${API_BASE}/orgs/${DONO_SELECIONADO}/repos"
            GH_REPO_TARGET="$DONO_SELECIONADO/$NOME_PASTA"
            DEST_OWNER_NAME="$DONO_SELECIONADO"
        fi

        # Caso A: Criação a partir de um TEMPLATE
        if [ -n "$TEMPLATE_RESOLVIDO" ]; then
            CRIADO_DE_TEMPLATE="true"
            if command -v gh &> /dev/null && gh auth status &> /dev/null; then
                echo "-> Criando '$GH_REPO_TARGET' a partir do template '$TEMPLATE_RESOLVIDO' via GitHub CLI..."
                gh repo create "$GH_REPO_TARGET" --template "$TEMPLATE_RESOLVIDO" $GH_FLAG
                REPO_URL=$(gh repo view "$GH_REPO_TARGET" --json url --jq '.url' 2>/dev/null)
                [ -n "$REPO_URL" ] && REPO_URL="${REPO_URL}.git"
                [ -z "$REPO_URL" ] && REPO_URL="https://github.com/${DEST_OWNER_NAME}/${NOME_PASTA}.git"
                git remote add origin "$REPO_URL"
            elif [ -n "$TOKEN" ]; then
                echo "-> Criando '$GH_REPO_TARGET' a partir do template '$TEMPLATE_RESOLVIDO' via API..."
                TPL_API_URL="${API_BASE}/repos/${TEMPLATE_RESOLVIDO}/generate"
                PAYLOAD=$(printf '{"owner":"%s","name":"%s","private":%s,"include_all_branches":false}' "$DEST_OWNER_NAME" "$NOME_PASTA" "$PRIVADO")
                RESPOSTA=$(curl -sS -L -X POST \
                    -H "Accept: application/vnd.github+json" \
                    -H "Authorization: Bearer $TOKEN" \
                    -H "Content-Type: application/json" \
                    -H "X-GitHub-Api-Version: 2022-11-28" \
                    --data-raw "$PAYLOAD" \
                    "$TPL_API_URL" 2>&1)

                REPO_URL=$(echo "$RESPOSTA" | grep -o '"clone_url"[[:space:]]*:[[:space:]]*"[^"]*"' | head -n1 | cut -d'"' -f4 | tr -d '[:space:]')
                if [ -z "$REPO_URL" ]; then
                    MSG_ERRO=$(echo "$RESPOSTA" | grep -o '"message"[[:space:]]*:[[:space:]]*"[^"]*"' | head -n1 | cut -d'"' -f4)
                    echo "ERRO ao gerar repositório pelo template '$TEMPLATE_RESOLVIDO'."
                    [ -n "$MSG_ERRO" ] && echo "Motivo retornado pelo GitHub: $MSG_ERRO"
                    echo "Verifique se o repositório está marcado como 'Template repository' nas configurações do GitHub."
                    exit 1
                fi
                git remote add origin "$REPO_URL"
                echo "-> Repositório criado a partir do template: $REPO_URL"
            else
                echo "ERRO: Faça login no 'gh auth login' ou salve seu token em $TOKEN_FILE."
                exit 1
            fi
            sleep 2

        # Caso B: Criação padrão de repositório vazio
        else
            if command -v gh &> /dev/null && gh auth status &> /dev/null; then
                echo "-> Criando repositório '$GH_REPO_TARGET' via GitHub CLI..."
                gh repo create "$GH_REPO_TARGET" $GH_FLAG --source=. --remote=origin
                REPO_URL=$(git remote get-url origin)

            elif [ -n "$TOKEN" ]; then
                echo "-> Criando repositório '$GH_REPO_TARGET' via API do GitHub..."
                PAYLOAD=$(printf '{"name":"%s","private":%s}' "$NOME_PASTA" "$PRIVADO")
                RESPOSTA=$(curl -sS -L -X POST \
                    -H "Accept: application/vnd.github+json" \
                    -H "Authorization: Bearer $TOKEN" \
                    -H "Content-Type: application/json" \
                    -H "X-GitHub-Api-Version: 2022-11-28" \
                    --data-raw "$PAYLOAD" \
                    "$API_URL" 2>&1)

                REPO_URL=$(echo "$RESPOSTA" | grep -o '"clone_url"[[:space:]]*:[[:space:]]*"[^"]*"' | head -n1 | cut -d'"' -f4 | tr -d '[:space:]')

                if [ -z "$REPO_URL" ]; then
                    MSG_ERRO=$(echo "$RESPOSTA" | grep -o '"message"[[:space:]]*:[[:space:]]*"[^"]*"' | head -n1 | cut -d'"' -f4)
                    echo "ERRO ao criar repositório na API do GitHub."
                    [ -n "$MSG_ERRO" ] && echo "Motivo retornado pelo GitHub: $MSG_ERRO"
                    echo "Resposta completa: $RESPOSTA"
                    exit 1
                fi
                git remote add origin "$REPO_URL"
                echo "-> Repositório criado: $REPO_URL"
            else
                echo "ERRO: Faça login no 'gh auth login' ou salve seu token em $TOKEN_FILE."
                exit 1
            fi
        fi
    else
        read -p "Cole a URL do repositório GitHub existente: " REPO_URL
        git remote add origin "$REPO_URL"
    fi
else
    echo "[2/5] Repositório destino: $REPO_URL"
fi

# 7. Se foi criado de um template, traz os arquivos do template antes de adicionar os locais
if [ "$CRIADO_DE_TEMPLATE" = "true" ]; then
    echo "-> Baixando arquivos base do template para a pasta local..."
    if command -v gh &> /dev/null && gh auth status &> /dev/null; then
        gh auth setup-git
        git pull origin "$BRANCH" --allow-unrelated-histories 2>/dev/null || git pull origin main --allow-unrelated-histories 2>/dev/null || true
    elif [ -n "$TOKEN" ]; then
        AUTH_URL=$(echo "$REPO_URL" | sed -E "s|https://([^@]+@)?|https://x-access-token:${TOKEN}@|")
        git -c credential.helper= pull "$AUTH_URL" "$BRANCH" --allow-unrelated-histories 2>/dev/null || git -c credential.helper= pull "$AUTH_URL" main --allow-unrelated-histories 2>/dev/null || true
    fi
fi

# 8. Adiciona arquivos e faz o commit
echo "[3/5] Adicionando arquivos e pastas..."
git add .

if git diff-index --quiet HEAD -- 2>/dev/null; then
    echo "[4/5] Nenhuma alteração nova para commitar."
else
    echo "[4/5] Criando commit: '$MENSAGEM_COMMIT'"
    git commit -m "$MENSAGEM_COMMIT"
fi

# 9. Sincroniza novidades remotas e envia (push)
PUSH_ARGS=(-u)
if [ "$FORCE_PUSH" = "true" ]; then
    echo "[5/5] Enviando arquivos com --force-with-lease (reescrevendo histórico remoto)..."
    PUSH_ARGS+=(--force-with-lease)
else
    echo "[5/5] Sincronizando e enviando arquivos para o GitHub ($BRANCH)..."
fi

if command -v gh &> /dev/null && gh auth status &> /dev/null; then
    gh auth setup-git
    if [ "$FORCE_PUSH" != "true" ] && [ "$CRIADO_DE_TEMPLATE" != "true" ]; then
        git pull --rebase origin "$BRANCH" 2>/dev/null || true
    fi
    git push "${PUSH_ARGS[@]}" origin "$BRANCH"
elif [ -n "$TOKEN" ]; then
    AUTH_URL=$(echo "$REPO_URL" | sed -E "s|https://([^@]+@)?|https://x-access-token:${TOKEN}@|")
    if [ "$FORCE_PUSH" != "true" ] && [ "$CRIADO_DE_TEMPLATE" != "true" ]; then
        git -c credential.helper= pull --rebase "$AUTH_URL" "$BRANCH" 2>/dev/null || true
    fi
    git -c credential.helper= -c http.postBuffer=524288000 push "${PUSH_ARGS[@]}" "$AUTH_URL" "$BRANCH"
    git branch --set-upstream-to="origin/$BRANCH" "$BRANCH" 2>/dev/null
else
    git config credential.helper store
    if [ "$FORCE_PUSH" != "true" ] && [ "$CRIADO_DE_TEMPLATE" != "true" ]; then
        git pull --rebase origin "$BRANCH" 2>/dev/null || true
    fi
    git push "${PUSH_ARGS[@]}" origin "$BRANCH"
fi

# 10. Abre no navegador se configurado ou passado via -b
if [ "$OPEN_BROWSER" = "true" ]; then
    WEB_URL=$(echo "$REPO_URL" | sed -E 's|https://[^@]+@|https://|; s|\.git$||')
    echo "-> Abrindo $WEB_URL no navegador..."
    if command -v xdg-open &> /dev/null; then
        xdg-open "$WEB_URL" >/dev/null 2>&1 &
    elif command -v open &> /dev/null; then
        open "$WEB_URL" >/dev/null 2>&1 &
    elif command -v wslview &> /dev/null; then
        wslview "$WEB_URL" >/dev/null 2>&1 &
    fi
fi

echo "=== Concluído! ==="
notificar_atualizacao
#linha de teste

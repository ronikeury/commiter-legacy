<div align="center">

# ⚡ Commiter

**Crie repositórios, aplique templates, sincronize alterações e faça push para o GitHub em um único comando.**

[![Shell Script](https://img.shields.io/badge/Shell_Script-Bash_%7C_Zsh-121011?style=for-the-badge&logo=gnu-bash&logoColor=white)](https://github.com/ronikeury/commiter-legacy)
[![Platform](https://img.shields.io/badge/Platform-Linux_%7C_WSL-FCC624?style=for-the-badge&logo=linux&logoColor=black)](https://github.com/ronikeury/commiter-legacy)
[![GitHub API](https://img.shields.io/badge/GitHub-API_v3_%7C_GH_CLI-181717?style=for-the-badge&logo=github&logoColor=white)](https://github.com/ronikeury/commiter-legacy)
[![License](https://img.shields.io/badge/License-MIT-2ea44f?style=for-the-badge)](https://github.com/ronikeury/commiter-legacy)

[Instalação Rápida](#instalação-rápida) •
[Recursos](#recursos) •
[Exemplos de Uso](#exemplos-de-uso) •
[Comandos e Flags](#comandos-e-flags) •
[Configuração](#configuração)

</div>

---

## Por que usar o Commiter?

Chega de repetir `git init`, abrir o navegador para criar repositório, copiar URL, configurar `remote origin`, criar `.gitignore`, `git add .`, `git commit` e `git push` toda vez que começa um projeto novo.

O **Commiter** automatiza todo o ciclo de vida do Git e da API do GitHub diretamente pelo terminal, detectando se a pasta é um projeto novo ou um repositório existente e cuidando de toda a burocracia em segundos.

---

## Recursos

- **Criação Zero-Friction:** Se a pasta ainda não tem repositório no GitHub, ele cria automaticamente (na sua conta pessoal ou em qualquer organização sua), vincula o `origin` e sobe os arquivos.
- **Suporte a Templates (`-t`):** Gere repositórios novos já clonando a estrutura de qualquer *Template Repository* seu ou da sua organização.
- **Branches Personalizadas (`-B`):** Defina sua branch padrão global (`main`, `master`, `dev`) ou alterne de branch na hora do envio.
- **Segurança Integrada:**
  - Bloqueia execuções acidentais na sua pasta `$HOME` ou na raiz `/`.
  - Alerta antes de subir arquivos próximos ao limite de **100 MB** do GitHub.
  - Gera um `.gitignore` automático (`.env`, `node_modules`, `__pycache__`, chaves `.pem`, etc.) caso a pasta ainda não possua um.
  - Suporte a envio forçado seguro com `--force-with-lease` (`-f`).
- **Autocomplete Inteligente (Bash & Zsh):** Pressione `Tab` para completar comandos, flags, branches, suas organizações do GitHub e seus repositórios *template* com cache local automático.
- **Auto-Update (`commiter u`):** Notifica discretamente quando há uma nova versão disponível e atualiza tudo com um único comando.

---

## Instalação Rápida

Instale em qualquer distribuição Linux (Ubuntu, Debian, Arch, Fedora, WSL, etc.) sem precisar de `sudo` rodando apenas uma linha:

```bash
curl -fsSL https://raw.githubusercontent.com/ronikeury/commiter-legacy/main/install.sh | bash
```

Em seguida, recarregue o perfil do seu terminal:

```bash
source ~/.bashrc   # ou source ~/.zshrc
```

> **O que o instalador faz?**
> Baixa o executável para `~/.local/bin/commiter`, instala o autocomplete em `~/.config/commiter/commiter-completion.bash` e configura seu `~/.bashrc` / `~/.zshrc` automaticamente sem deixar arquivos temporários na sua pasta atual.

### Instalação Manual (Clonando o repositório)

```bash
git clone https://github.com/ronikeury/commiter-legacy.git
cd commiter-legacy
bash install.sh
```

---

## Autenticação

O Commiter funciona de duas formas (você só precisa configurar **uma** delas):

1. **GitHub CLI (`gh`):** Se você já usa o `gh auth login`, o Commiter detecta e usa sua sessão automaticamente.
2. **Personal Access Token (PAT) (minha preferencia):** Salve seu token no menu interativo (`commiter config` → opção `10`) ou diretamente em `~/.config/commiter/token`.
   - *Escopos necessários:* `repo` e `read:org` (para listar suas organizações e templates).

---

## Exemplos de Uso

### 1. Subir um projeto novo ou atualizar um existente
```bash
commiter "feat: adiciona sistema de autenticação"
```
*(Se você rodar apenas `commiter` sem mensagem, ele usa uma mensagem padrão automaticamente).*

### 2. Criar repositório direto em uma organização, como privado e abrir no navegador
```bash
commiter -o minha-org -p -b "chore: setup inicial do projeto"
```

### 3. Criar projeto a partir de um repositório Template
```bash
commiter -t user/meu-template-node -B dev "feat: inicia projeto a partir do molde"
```

### 4. Conferir status rápido antes de subir
```bash
commiter status
```
Exibe o repositório vinculado, a branch atual, quantos commits estão à frente/atrás do GitHub e os arquivos modificados.

### 5. Baixar atualizações remotas (`git pull --rebase`)
```bash
commiter pull   # ou commiter sync
```

### 6. Sobrescrever histórico remoto com segurança após `git reset` ou `--amend`
```bash
commiter -f "fix: corrige histórico de commits"
```

---

## Comandos e Flags

### Comandos

| Comando | Atalho | Descrição |
| :--- | :---: | :--- |
| `commiter "msg"` | — | Cria o repositório (se novo) ou sincroniza e envia alterações (`add` + `commit` + `pull/push`) |
| `commiter status` | — | Mostra o repositório vinculado, branch atual, sincronia e arquivos modificados |
| `commiter pull` | `sync` | Baixa atualizações remotas do GitHub para a pasta local (`git pull --rebase`) |
| `commiter config` | — | Abre o menu interativo de configurações e gerenciamento de token |
| `commiter config nano` | `edit` | Abre o arquivo `~/.config/commiter/config` diretamente no editor padrão |
| `commiter update` | `u` | Atualiza o Commiter e o autocomplete para a versão mais recente do GitHub |

### Flags e Opções

| Flag | Longa | Descrição |
| :--- | :--- | :--- |
| `-o <nome>` | `--org` | Define o dono (`user` para conta pessoal ou nome da organização) sem abrir menu |
| `-t <repo>` | `--template` | Cria o repositório novo a partir de um template (`user/molde` ou `org/molde`) |
| `-B <nome>` | `--branch` | Define a branch inicial ou alterna/cria a branch informada antes do envio |
| `-p` | `--private` | Cria o repositório como **privado** sem perguntar |
| `-P` | `--public` | Cria o repositório como **público** sem perguntar |
| `-b` | `--open` | Abre a URL do repositório no navegador padrão logo após o push |
| `-f` | `--force` | Envia usando `--force-with-lease` (pula o `pull` prévio para manter histórico reescrito) |
| — | `--no-gitignore` | Impede a criação automática de `.gitignore` caso a pasta não tenha um |
| `-v` | `--version` | Exibe a versão instalada do Commiter |
| `-h` | `--help` | Exibe a ajuda completa no terminal |

---

## Configuração

Todas as preferências ficam armazenadas de forma limpa em `~/.config/commiter/`:

```text
~/.config/commiter/
├── config                   # Suas preferências padrão (nome, email, org, visibilidade, branch, template)
├── token                    # Seu token do GitHub (permissão 600)
├── gitignore_template       # Modelo de .gitignore aplicado automaticamente em projetos novos
├── commiter-completion.bash # Script de autocomplete para Bash/Zsh
├── orgs_cache               # Cache automático das suas organizações (24h)
├── templates_cache          # Cache automático dos seus templates (24h)
└── latest_version           # Cache da verificação de atualização (6h)
```

Você pode personalizar qualquer comportamento rodando `commiter config` no terminal ou editando o arquivo `gitignore_template` para incluir as regras que você mais usa no seu dia a dia.

---

## Contribuição

Contribuições, issues e sugestões de novos recursos são muito bem-vindas!

1. Faça um Fork do projeto
2. Crie sua branch de feature (`git checkout -b feat/nova-funcionalidade`)
3. Envie suas alterações (`commiter "feat: adiciona nova funcionalidade"`)
4. Abra um Pull Request

---

<div align="center">
Feito com ☕ e Shell Script por <a href="https://github.com/ronikeury">@ronikeury</a>
</div>

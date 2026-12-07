<h1><img src="static/images/favicon.png" alt="" width="48" style="vertical-align: middle; margin-right: 10px;"> TsukiLua (月見)</h1>

[![TsukiLua](image1.png)](image1.png)

Catálogo pessoal local de mídias. Uma instalação, um usuário, dados no próprio computador.

Stack: Lua (LuaJIT), Turbo (servidor HTTP), Etlua (templates), SQLite (`lsqlite3`). Dependências via LuaRocks, declaradas no rockspec. Sem OpenResty, sem Lux.

## Tecnologias

| Tecnologia | Função |
| --- | --- |
| LuaJIT | Linguagem e runtime principal da aplicação |
| Turbo.lua | Servidor HTTP e loop de eventos |
| Etlua | Renderização dos templates HTML |
| SQLite | Banco de dados local |
| `lsqlite3` | Acesso ao SQLite a partir do Lua |
| LuaRocks | Gerenciamento das dependências Lua |
| Bash | Scripts de setup, migrations e inicialização |
| Docker | Empacotamento da aplicação |
| Docker Compose | Execução do container e persistência dos volumes |
| HTML, CSS e JavaScript | Interface web |

## Preparação

Pré-requisitos no Arch/CachyOS:

    sudo pacman -S --needed luajit luarocks sqlite gcc curl

Depois, uma vez:

    ./iniciaTsukiLua.sh --setup

Configurações pessoais podem ficar em `.env`. Copie `.env.example` para `.env` e ajuste os valores. O arquivo `.env` não é enviado ao Git.

`./iniciaTsukiLua.sh --setup` instala as dependências do `tsukilua-0.1.0-1.rockspec` em `./lua_modules` e o `busted` para os testes. Se o Turbo ainda não estiver no sistema, ele mostra o comando para instalar uma vez (veja abaixo).

O Turbo fica fora do `lua_modules` porque o Makefile dele sempre instala em `/usr/local`, ignorando `--tree`. Instale uma vez com:

    ./scripts/install-turbo.sh

O script baixa o fonte 2.1.5 e aplica um alias de compatibilidade com OpenSSL 3.x recente (`ASN1_STRING_data` e `SSL_get_peer_certificate` saíram dos headers). Sem isso, `luarocks install turbo` falha com GCC 14+.

Para o banco, `data/tsukilua.db` é criado no primeiro `./iniciaTsukiLua.sh` (ou em `TSUKILUA_DB_PATH`).

O favicon e o ícone visual do projeto ficam em `static/images/favicon.png`. As capas em `static/covers/` são arquivos locais e não fazem parte da imagem Docker.

## Uso

Subir o servidor (aplica as migrations antes, de forma idempotente):

    ./iniciaTsukiLua.sh

Caminhos podem ser ajustados por `.env` ou variável de ambiente: `LUAJIT_BIN`, `TSUKILUA_PORT`, `TSUKILUA_BIND`, `TSUKILUA_DB_PATH`. Com o servidor no ar, acesse `http://localhost:8080/` (redireciona para `/library`); `/health` responde sem consultar o banco.

## Docker

Copie `.env.example` para `.env` e suba a aplicação:

    cp .env.example .env
    docker compose up --build -d

O container usa `TSUKILUA_HOST_PORT` para a porta externa, persiste `data/` e monta `static/covers/` do host. A imagem publicada não contém as integrações locais de APIs nem as capas do dispositivo.

Para parar o servidor:

    kill "$(cat logs/tsukilua.pid)"

Testes:

    spec/run.sh     unitários e de caracterização (banco temporário, nada do uso real)
                    precisa do busted: luarocks install busted
    spec/e2e.sh    ponta a ponta: sobe o servidor e percorre o fluxo com curl

## Estrutura

Dependências de camada:

```text
web → application → domain
       ↓
      infra
```

O domínio não depende de outras camadas. A infraestrutura implementa os recursos usados pela aplicação.

### Entrada e configuração

| Caminho | Função |
| --- | --- |
| `main.lua` | Ponto de entrada do servidor Turbo |
| `iniciaTsukiLua.sh` | Setup, migrations e inicialização |
| `.env.example` | Modelo de configuração local |
| `tsukilua-0.1.0-1.rockspec` | Dependências LuaRocks |
| `Dockerfile` | Imagem da aplicação |
| `docker-compose.yml` | Execução com Docker |

### Código da aplicação

```text
src/
├── domain/                  regras puras e validações
├── application/             casos de uso da biblioteca
├── infra/
│   ├── db/                  SQLite e repositórios
│   ├── covers.lua           adaptador de capas
│   └── mal_xml.lua          parser de XML do MyAnimeList
└── web/
    ├── controllers/         handlers HTTP
    ├── app.lua              rotas e servidor Turbo
    ├── adapter.lua          adaptação entre Turbo e controllers
    ├── csrf.lua             proteção CSRF
    ├── render.lua           renderização Etlua
    ├── page.lua             contexto comum das páginas
    ├── covers.lua           URLs públicas das capas
    └── html.lua             escape e codificação de URLs
```

### Interface e dados

| Diretório | Conteúdo |
| --- | --- |
| `views/` | Templates Etlua |
| `static/` | CSS, JavaScript, ícones e imagens |
| `database/migrations/` | Migrations SQL numeradas |
| `data/` | Banco SQLite local, ignorado pelo Git |
| `static/covers/` | Capas locais, montadas como volume no Docker |

### Ambiente local e testes

| Caminho | Função |
| --- | --- |
| `local/` | Integrações pessoais ignoradas pelo Git |
| `docker/` | Adaptadores exclusivos do container |
| `spec/` | Testes unitários, regressões e E2E |
| `image1.png` | Imagem de apresentação do projeto |

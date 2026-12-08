# Grana IA 💸✨

Seu assistente financeiro pessoal com IA para iPhone, inspirado no **Pierre: IA financeira pessoal**.
Você conecta seus bancos via **Open Finance**, ele categoriza tudo sozinho e você **conversa** sobre seu dinheiro:

> "Quanto gastei com delivery este mês?" · "Tenho alguma assinatura esquecida?" · "Registre R$ 45 no mercado hoje" · "Vou fechar o mês no azul?"

Feito 100% em **SwiftUI + SwiftData + Swift Charts**, sem bibliotecas de terceiros e sem servidor próprio. Seus dados ficam no iPhone.

---

## O que o app faz

| Tela | Recursos |
|---|---|
| **Início** | Resultado do mês, receitas × gastos, saldo das contas e faturas, gráfico de rosca por categoria (com orçamento), gastos por dia com média, insights automáticos ("você gastou 18% a mais que no mesmo período do mês passado"), projeção do mês, atalhos para perguntar à IA |
| **Transações** | Lista por dia, busca, filtros (mês/todo o período, gasto/receita, categoria), adicionar/editar/apagar, "ignorar nos relatórios", recategorizar e **aplicar a transações parecidas** (o app aprende a regra) |
| **Grana IA** (chat) | Agente com Claude que usa 15 ferramentas (inclui contas fixas, metas e regras) sobre seus dados reais: resumo mensal, busca de transações, assinaturas, saldos, projeção, histórico mês a mês, registrar transação, definir orçamento, recategorizar |
| **Planejar → Orçamentos** | Limite por categoria com barra de progresso, sugestão pela média dos últimos 3 meses (−10%/−20%), alertas em 80% e 100% |
| **Planejar → Contas fixas** | Aluguel, luz, internet… com dia de vencimento; marca como **paga sozinha** ao achar o pagamento no extrato; mostra atrasadas e próximas; lembrete X dias antes; sugere cadastrar as cobranças mensais detectadas |
| **Planejar → Metas** | "Juntar R$ 8.000 até julho": progresso, quanto falta e **quanto guardar por mês**; botão Guardar/Retirar |
| **Ajustes → Regras automáticas** | "Se a descrição contém X (e o valor está entre A e B) → renomear, mudar categoria e/ou ignorar", com prévia e aplicação ao histórico; lista as categorias aprendidas |
| **Assinaturas** | Detecção automática de cobranças recorrentes (mesmo estabelecimento, valor parecido, ~1x/mês) com total mensal e anual |
| **Ajustes** | Chave do Claude e credenciais do Pluggy (no Keychain), sincronização, importar extrato **OFX**, exportar **CSV**, Face ID, notificações, lembrete semanal, dados de exemplo |

Outros detalhes: categorizador com quase 300 palavras-chave de estabelecimentos brasileiros (iFood, 99, Drogasil, Assaí, Enel…), sincronização automática a cada 6 h ao abrir o app, onboarding, ícone próprio.

---

## Como rodar no seu iPhone

**Precisa de:** um Mac com **Xcode 16 ou mais novo** e um iPhone com **iOS 17+**. Uma Apple ID gratuita serve (o app fica 7 dias instalado; com a conta paga de desenvolvedor, 1 ano).

1. Abra `GranaIA.xcodeproj` no Xcode.
2. Clique no projeto **GranaIA** → aba **Signing & Capabilities** → em **Team**, escolha sua Apple ID (Xcode → Settings → Accounts para adicionar).
   Se der erro de "bundle identifier", troque `app.granaia.ios` por algo único, ex.: `com.seunome.granaia`.
3. Conecte o iPhone no cabo (ou use o simulador), selecione-o no topo e aperte **▶︎ Run** (⌘R).
4. No iPhone, na primeira vez: **Ajustes → Geral → VPN e Gerenciamento de Dispositivo** → confie no seu certificado. Em iOS 16+ ative também **Ajustes → Privacidade e Segurança → Modo de Desenvolvedor**.
5. No app, escolha **"Explorar com dados de exemplo"** para ver tudo funcionando na hora.

> Prefere gerar o projeto com XcodeGen? Também tem um `project.yml`: `brew install xcodegen && xcodegen`.

---

## Ligar a IA (Claude)

1. Crie uma chave em <https://console.anthropic.com/settings/keys> (precisa adicionar créditos; o uso é cobrado por consumo, normalmente centavos por conversa).
2. No app: **Ajustes → Inteligência artificial** → cole a chave.
3. O modelo padrão é `claude-sonnet-5-5`. Dá para trocar no mesmo lugar (ex.: `claude-haiku-5-5`, mais barato).

## Ligar o Open Finance (grátis, via Meu Pluggy)

O Pierre usa Open Finance por meio de um agregador. Para uso **pessoal**, o jeito gratuito é o **Meu Pluggy**:

1. Crie conta em <https://meu.pluggy.ai> e conecte seus bancos (autorização oficial do Open Finance, no app do próprio banco).
2. Crie conta no <https://dashboard.pluggy.ai> e uma **aplicação de desenvolvimento**. Copie o **Client ID** e o **Client Secret**.
3. No dashboard, deixe o conector **MeuPluggy** habilitado na aplicação, abra a **Demo** e conecte sua conta Meu Pluggy (repita para cada banco).
4. Copie o **Item ID** de cada conexão (aparece na lista de *Items* do dashboard / na Demo).
5. No app: **Ajustes → Open Finance** → cole Client ID, Secret e os Item IDs → **Sincronizar agora**.

O app puxa os últimos 12 meses de contas, cartões e transações e depois mantém atualizado.

**Sem Open Finance?** Baixe o extrato em **OFX** no app/site do banco (quase todos oferecem) e use **Ajustes → Importar extrato OFX**.

---

## Repositórios do GitHub pesquisados

Não existe um clone open source do Pierre: ele é um produto fechado da CloudWalk (InfinitePay). O Grana IA junta as peças que existem:

| Repositório | O que aproveitei |
|---|---|
| [pluggyai/meu-pluggy](https://github.com/pluggyai/meu-pluggy) | Fluxo gratuito de Open Finance para uso pessoal (usado aqui) |
| [brunopedrazza/pluggy-mcp-server](https://github.com/brunopedrazza/pluggy-mcp-server) e [thunderjr/openfinance-mcp-server](https://github.com/thunderjr/openfinance-mcp-server) | Ideia de expor dados do Open Finance como "ferramentas" para a IA (aqui as ferramentas rodam dentro do app) |
| [securo-finance/securo](https://github.com/securo-finance/securo) | Gestor financeiro open source auto-hospedado (web, não iPhone) |
| [rarfell/dimeApp](https://github.com/rarfell/dimeApp) | Referência de app de gastos nativo em SwiftUI (sem IA nem Open Finance) |

---

Contas fixas, metas e regras foram inspiradas no [Actual Budget](https://github.com/actualbudget/actual) (schedules, goal templates e rules).

## Arquitetura

```
GranaIA/
├── GranaIAApp.swift          App, abas, bloqueio por Face ID
├── Models/                   SwiftData (contas, transações, orçamentos, chat), categorias, formatadores pt-BR
├── Services/
│   ├── PluggyService.swift   Cliente da API do Pluggy (auth, items, accounts, transactions paginadas)
│   ├── SyncService.swift     Upsert no banco local, mantém edições do usuário
│   ├── Categorizer.swift     Regras aprendidas → palavras-chave BR → categoria do Open Finance
│   ├── FinanceAnalytics.swift Totais, projeção, recorrências, insights
│   ├── ClaudeClient.swift    Messages API com tool use
│   ├── FinanceTools.swift    As 9 ferramentas que a IA pode chamar
│   ├── FinanceAssistant.swift Loop do agente (até 8 passos por pergunta)
│   ├── NotificationService.swift, AppLock.swift, DataTransfer.swift (OFX/CSV), SampleData.swift
└── Views/                    Início, Transações, Chat, Orçamentos, Assinaturas, Ajustes, Onboarding
```

## Limitações e próximos passos

- **Uso pessoal:** as chaves de API ficam no seu iPhone. Para publicar na App Store para outras pessoas, coloque um backend no meio (chaves no servidor + Pluggy Connect para o usuário conectar o banco direto no app).
- O Pierre também paga contas e conversa pelo WhatsApp; isso exige backend e integrações pagas, então ficou de fora.
- Ideias fáceis de adicionar: widget na tela inicial, Siri/Atalhos ("quanto gastei hoje?"), sincronização via iCloud (CloudKit), metas de economia.

*Este app não é afiliado ao Pierre, à CloudWalk nem ao Pluggy. Não é consultoria financeira.*

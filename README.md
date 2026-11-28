# Caderno de Cozinha

Aplicativo estático em português para uma pequena produção de comida. O frontend usa HTML, CSS, módulos JavaScript e o cliente oficial supabase-js. O GitHub Pages serve os arquivos. O Supabase autentica o usuário e executa as operações de banco.

## 1. Preparar o Supabase

1. Crie um projeto Supabase vazio e aguarde a inicialização do banco.
2. Em **SQL Editor → New query**, cole o conteúdo completo de **supabase/schema.sql** e execute uma vez. A instalação ocorre em uma transação. O arquivo cria tabelas, chaves estrangeiras, políticas RLS e funções. Os arquivos em **tests/** são exclusivos de um banco descartável de testes.
3. Habilite a Data API e mantenha **public** entre os esquemas expostos. O esquema **cozinha_priv** deve ficar fora da lista de esquemas expostos.
4. Em **Authentication → Sign In / Providers**, habilite e-mail/senha, o cadastro de novos usuários e a confirmação por e-mail. Configure o serviço de envio de e-mails para os usuários da produção. [Envio de e-mail no Supabase](https://supabase.com/docs/guides/auth/auth-smtp)
5. Em **Authentication → URL Configuration**, use como **Site URL** o endereço completo do projeto Pages, por exemplo `https://usuario.github.io/nome-do-repo/`. Em **Redirect URLs**, adicione esse mesmo endereço, com a barra final. Para teste local, adicione também `http://localhost:8000/`. O cadastro usa o endereço da pasta atual como destino de confirmação. Se personalizar o template de confirmação, preserve o link de confirmação do Supabase. [Configuração de redirecionamentos](https://supabase.com/docs/guides/auth/redirect-urls)
6. Na janela **Connect** ou nas configurações de API do projeto, copie a **Project URL** e a **publishable key** (ou a chave legada **anon**). A URL deve ter o formato `https://SEU-PROJETO.supabase.co`. Guarde chaves secretas e service_role fora do repositório, do frontend e das variáveis desta aplicação.

## 2. Publicar no GitHub Pages

1. Extraia o ZIP. Crie um repositório com Pages disponível e coloque o conteúdo da pasta do projeto na raiz da branch **main**. Inclua a pasta oculta **.github/workflows/**. A raiz contém README.md, web/, scripts/, supabase/, tests/ e package.json.
2. Em **Settings → Pages → Build and deployment → Source**, escolha **GitHub Actions**.
3. Em **Settings → Secrets and variables → Actions → Variables**, crie duas **Repository variables**.

   | Nome | Valor |
   | --- | --- |
   | SUPABASE_URL | Project URL do passo 1 |
   | SUPABASE_PUBLIC_KEY | Chave publishable ou anon |

4. Faça push para **main**, ou abra **Actions → Validar e publicar no Pages → Run workflow**. A publicação executa os testes em Node e PostgreSQL, baixa a distribuição do cliente Supabase na versão fixada, monta **dist/** e envia apenas essa pasta ao Pages.
5. Abra o endereço retornado pelo job **deploy**. Crie sua conta, confirme o e-mail e entre. Confira se o endereço do passo 1 corresponde exatamente ao endereço publicado. Após mudar variáveis de configuração, execute o workflow novamente.

O projeto usa URLs relativas para scripts, CSS e SDK. A base é a própria pasta da página, equivalente a `./`. As abas são controladas por estado. Recarregar qualquer aba na URL do repositório abre Receitas. [Workflows de publicação no Pages](https://docs.github.com/en/pages/getting-started-with-github-pages/using-custom-workflows-with-github-pages)

## 3. Primeiro uso

1. Em **Receitas → Gás**, informe o preço do botijão e confirme peso e consumo. O peso inicial é 13 kg. O campo de preço começa vazio. O banco exige um preço configurado para vender receitas que usem fogão ou forno.
2. Em **Custos → Novo insumo**, cadastre a compra. Para caixa, selecione **caixa** na unidade de compra. O preço é o total pago por todas as caixas. Duas caixas de 12 unidades por R$ 48 no total custam R$ 2 por unidade. kg e L são convertidos para g e ml.
3. Em **Ingredientes (receita) → Nova receita**, informe rendimento e ingredientes. 100 ml de leite comprado a R$ 10/L custam R$ 1. Informe minutos de fogão e forno separadamente. Uma receita que usa apenas forno pode ter zero minutos de fogão.
4. O acréscimo padrão de **100% sobre o custo** dobra o preço sugerido. A sugestão é calculada para a receita inteira e para uma porção. O preço fixo opcional é **por porção**. Ingredientes, gás e outros custos são informados ou calculados para o lote inteiro. O valor fixo tem prioridade ao incluir a receita em um pedido.
5. Em **Pedidos agendados**, use **Gerenciar origens** para adicionar ou renomear canais. Cadastre cliente, contatos e itens. Quantidades representam porções vendidas. Ajuste o preço praticado em cada linha para refletir desconto ou negociação. O total é a soma de quantidade × preço.
6. Em **Marcar como vendido**, escolha o status de pagamento. A venda recebe a data da conversão em São Paulo. Em uma venda avulsa, a data comercial pode ser informada. Em ambos os casos o custo é capturado no momento do registro. **Marcar como pago** altera o status.
7. Em **Vendas**, escolha um mês para consultar totais, lucro, origem e a série dos seis meses até o período escolhido. Recebido e pendente representam a situação atual das vendas daquele mês, mesmo que a baixa tenha ocorrido depois.
8. Em **Avisos**, ajuste o limite de variação e marque as notificações como vistas. O limite inicial é de 5% sobre o custo total da receita, tanto para altas quanto para quedas. Os valores anteriores e novos do alerta são por lote. O histórico de preço continua disponível em Custos.

## 4. Como os dados são protegidos

Todas as tabelas têm RLS. O cliente autenticado lê dados próprios, identificados por auth.uid(). As tabelas de negócio só concedem SELECT ao papel authenticated. As gravações passam pela RPC cozinha_salvar, que deriva o proprietário da sessão. As relações compostas incluem o proprietário. Unidades, limites de valores, tipos e referências são verificados no PostgreSQL.

A RPC invoca uma função interna de escrita com search_path fixo, operações enumeradas e filtros de proprietário. As demais funções internas têm execução revogada para clientes. O registro de uma operação, seus itens e o resultado para reenvio são gravados numa única transação. Um bloqueio transacional por usuário serializa alteração de preço e registro de venda. A interface reaproveita o identificador da tentativa ao repetir a mesma operação após uma falha de conexão na sessão aberta. Um pedido só pode originar uma venda.

O snapshot em venda_itens guarda nome, rendimento, custos do lote, custo por porção, quantidade e preço praticado. O custo vendido é a soma de custo por porção do snapshot × quantidade. Renomear receitas ou origens preserva os nomes registrados na venda. O painel lê os itens gravados. Os totais usam numeric no banco e a apresentação monetária é formatada em R$. A prévia do formulário usa JavaScript e não controla o cálculo persistido.

Em uma atualização de insumo, o banco grava o histórico e, para cada receita afetada, usa a quantidade-base e a diferença de custo para reconstruir o custo anterior. O cálculo inclui gás e outros custos. Cada alerta armazena os valores da mudança. A margem real para preço fixo usa a mesma base do acréscimo desejado, (receita de venda − custo) ÷ custo × 100.

A confirmação de e-mail depende da configuração do provedor. O administrador do banco e as credenciais privilegiadas continuam com acesso administrativo. Use uma origem web que você controle para o aplicativo: projetos Pages no mesmo domínio compartilham a origem do navegador. [RLS no Supabase](https://supabase.com/docs/guides/database/postgres/row-level-security)

## 5. Executar localmente no Windows

Instale Node.js 22 com npm e use o PowerShell na raiz do projeto. Adicione antes o endereço local às Redirect URLs. Estes comandos geram o mesmo diretório estático do workflow.

```powershell
New-Item -ItemType Directory -Force vendor-build | Out-Null
npm pack @supabase/supabase-js@2.57.4 --pack-destination vendor-build --silent
tar -xzf vendor-build/supabase-supabase-js-2.57.4.tgz -C vendor-build
$env:SUPABASE_URL = 'https://SEU-PROJETO.supabase.co'
$env:SUPABASE_PUBLIC_KEY = 'SUA_CHAVE_PUBLICA'
npm run build
npm test
```

Para servir os arquivos com Python instalado, execute `py -m http.server 8000 --bind 127.0.0.1 --directory dist` e abra `http://localhost:8000/`. A hospedagem definitiva usa o Pages.

## 6. Organização e testes

| Arquivo | Responsabilidade |
| --- | --- |
| web/index.html, web/style.css | Estrutura, navegação, tema e layout responsivo |
| web/ui.js | Componentes compartilhados, apresentação e prévia de custos |
| web/recipes.js | Insumos, histórico, receitas e gás |
| web/commerce.js | Pedidos, vendas, filtros e indicadores |
| web/app.js | Auth, sessão, comunicação com RPCs e avisos |
| supabase/schema.sql | Modelo, políticas, conversão, snapshots e alertas |
| scripts/build.mjs | Configuração pública e montagem do site estático |
| .github/workflows/pages.yml | Testes, build e deploy |
| tests/ | Testes da prévia e do fluxo transacional |

Os testes SQL do workflow usam PostgreSQL 17 descartável, com papéis e identidade de teste em tests/auth-ci.sql. Verificam conversão de unidade, gás, reenvio, conversão de pedido, venda avulsa, pagamento, histórico, alerta, permanência do snapshot, privilégios e leitura entre contas. O teste local de cálculo roda com `npm test`. A confirmação real por e-mail precisa ser validada no projeto Supabase configurado.

Para evoluir o MVP, o ponto de extensão da leitura é cozinha_ler: hoje ela busca os dados da conta em uma única consulta consistente. Para volumes maiores, introduza paginação e agregados mensais no banco preservando os snapshots.


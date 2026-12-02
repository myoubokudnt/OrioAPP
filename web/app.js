import { $, db, esc, one, money, num, input, number, button, title, form, modal, notice, values, lines, empty } from './ui.js';
import { recipes, recipeAction, recipePreview } from './recipes.js';
import { orders, sales, commerceAction, commercePreview, changeFilter } from './commerce.js';
let api,
  uid = null,
  version = 0,
  ready = false,
  busy = false,
  signup = false,
  request = null;
let page = 'Receitas';
const tabs = {
  'Receitas': recipes,
  'Pedidos agendados': orders,
  'Vendas': sales
};
const startURL = new URL('./', location.href).href;
const close = () => {
  if (!busy) $('#editor').close();
};
$('#close').onclick = close;
$('#editor').addEventListener('cancel', e => {
  if (busy) e.preventDefault();
});
function message(err) {
  const msg = err?.message || String(err);
  if (/invalid login/i.test(msg)) return 'E-mail ou senha incorretos.';
  if (/email not confirmed/i.test(msg)) return 'Confirme seu e-mail antes de entrar.';
  if (/check constraint|invalid input syntax|out of range|not-null|domain .* violates/i.test(msg)) return 'Confira os campos obrigatórios, quantidades, datas e valores.';
  if (/duplicate key/i.test(msg)) return 'Há um item repetido. Use uma linha por ingrediente ou receita e um nome único por origem.';
  if (/strict|no rows|foreign key/i.test(msg)) return 'Um dos registros selecionados está indisponível. Atualize os dados.';
  if (/fetch|network/i.test(msg)) return 'Falha na conexão. Tente novamente com os mesmos dados.';
  if (/at least|password should/i.test(msg)) return 'A senha não atende aos requisitos de segurança configurados.';
  if (/rate limit/i.test(msg)) return 'Muitas tentativas. Aguarde antes de tentar novamente.';
  return msg;
}
function authView() {
  $('#navigation').replaceChildren();
  $('#account').replaceChildren();
  $('#content').innerHTML = `<section class="card login"><h1>${signup ? 'Criar conta' : 'Entrar na cozinha'}</h1>
 <form id="auth">${input('E-mail', 'email', '', 'email', 'required autocomplete="email"')}${input('Senha', 'password', '', 'password', signup ? 'required minlength="8" autocomplete="new-password"' : 'required autocomplete="current-password"')}
 <div class="actions"><button class="primary">${signup ? 'Cadastrar' : 'Entrar'}</button>${button(signup ? 'Já tenho conta' : 'Criar conta', 'auth-mode')}</div></form></section>`;
}
function draw() {
  const unread = db.alertas.filter(a => !a.visto).length;
  $('#account').innerHTML = button('Avisos (' + unread + ')', 'alertas') + button('Sair', 'sair');
  $('#navigation').innerHTML = '<nav aria-label="Seções">' + Object.keys(tabs).map(k => `<button data-act="page" data-id="${k}" aria-current="${page === k ? 'page' : 'false'}" class="${page === k ? 'on' : ''}">${k}</button>`).join('') + '</nav>';
  $('#content').innerHTML = tabs[page]();
}
function alerts() {
  const alerts = db.alertas.filter(a => !a.visto).sort((a, b) => b.criado.localeCompare(a.criado));
  modal('Avisos de preço', form('limite', number('Variação mínima do custo da receita (%)', 'limite', db.config[0].limite), 'Salvar limite') + (alerts.map(a => `<article class="card"><h3>${esc(one('receitas', a.receita)?.nome)}</h3><small>${esc(one('insumos', a.insumo)?.nome)} · ${new Date(a.criado).toLocaleDateString('pt-BR')}</small><p>Custo da receita: ${money(a.anterior)} → ${money(a.novo)} (${num(a.variacao)}%)</p><p>Sugestão para a receita inteira: ${money(a.sugerido_ant)} → ${money(a.sugerido_novo)}</p>${a.real_pct != null && a.real_pct < a.desejada ? `<p class="warn">Preço fixo abaixo da meta. Acréscimo real ${num(a.real_pct)}%, desejado ${num(a.desejada)}%.</p>` : ''}${button('Marcar como visto', 'visto', a.id)} ${button('Apagar', 'apagar-alerta', a.id)}</article>`).join('') || empty('Nenhum aviso pendente.')));
}
async function rpc(name, args) {
  const {
    data,
    error
  } = await api.rpc(name, args);
  if (error) throw error;
  return data;
}
async function refresh(v) {
  const state = await rpc('cozinha_ler', {});
  if (v !== version) return false;
  Object.assign(db, state);
  ready = true;
  draw();
  return true;
}
async function session(user) {
  uid = user?.id ?? null;
  const v = ++version;
  busy = false;
  request = null;
  ready = false;
  for (const k of Object.keys(db)) delete db[k];
  $('#editor').close();
  $('#account').replaceChildren();
  $('#navigation').replaceChildren();
  notice('');
  if (!uid) {
    authView();
    return;
  }
  $('#content').textContent = 'Carregando sua cozinha…';
  try {
    await rpc('cozinha_salvar', {
      acao: 'iniciar',
      d: {},
      token: crypto.randomUUID()
    });
    await refresh(v);
  } catch (e) {
    if (v !== version) return;
    $('#content').innerHTML = '<h1>Falha ao abrir os dados</h1>' + button('Tentar novamente', 'retry') + button('Sair', 'sair');
    notice(message(e));
  }
}
async function save(action, data) {
  if (busy || !ready) return;
  const v = version,
    key = JSON.stringify([uid, action, data]);
  if (!request || request.key !== key) request = {
    key,
    token: crypto.randomUUID()
  };
  busy = true;
  document.body.setAttribute('aria-busy', 'true');
  try {
    const result = await rpc('cozinha_salvar', {
      acao: action,
      d: data,
      token: request.token
    });
    if (v !== version) return;
    if (!(await refresh(v))) return;
    request = null;
    $('#editor').close();
    if (action === 'apagar') {
      notice(data.tipo === 'gas' ? 'Configuração de gás restaurada.' : 'Registro apagado.');
      if (data.tipo === 'origem') commerceAction('origens');
      if (data.tipo === 'alerta') alerts();
      return;
    }
    notice(action === 'insumo' ? `Insumo salvo. ${result.avisos} aviso(s) de preço gerado(s).` : 'Dados salvos.');
    if (action === 'insumo' && result.avisos > 0 || action === 'visto' || action === 'limite') alerts();
    if (action === 'origem') commerceAction('origens');
  } catch (e) {
    if (v === version) {
      if ($('#editor').open) $('#error').textContent = message(e);else notice(message(e));
    }
  } finally {
    if (v === version) busy = false;
    document.body.removeAttribute('aria-busy');
  }
}
document.addEventListener('click', async e => {
  const btn = e.target.closest('button[data-act]');
  if (!btn || busy) return;
  const {
    act,
    id
  } = btn.dataset;
  if (act === 'auth-mode') {
    signup = !signup;
    authView();
    return;
  }
  if (act === 'sair') {
    const {
      error
    } = await api.auth.signOut({
      scope: 'local'
    });
    if (error) notice(message(error));
    return;
  }
  if (act === 'retry') {
    const {
      data
    } = await api.auth.getSession();
    await session(data.session?.user);
    return;
  }
  if (!ready) return;
  if (act.startsWith('apagar-')) {
    const tipo = act.slice(7);
    const perguntas = {
      insumo: () => 'Apagar o insumo “' + one('insumos', id).nome + '”, seu histórico de preços e seus avisos?',
      receita: () => 'Apagar a receita “' + one('receitas', id).nome + '”, sua lista de ingredientes e seus avisos? As vendas anteriores mantêm o custo registrado.',
      origem: () => 'Apagar a origem “' + one('origens', id).nome + '”? As vendas anteriores mantêm o nome da origem.',
      pedido: () => 'Apagar o pedido de ' + one('pedidos', id).cliente + ' e todos os seus itens?',
      venda: () => 'Apagar a venda de ' + one('vendas', id).cliente + ' e seus itens? O valor e o custo sairão dos totais. O pedido não voltará para a agenda.',
      historico: () => 'Apagar esta alteração do histórico? O preço atual do insumo será mantido.',
      alerta: () => 'Apagar este aviso de preço?',
      gas: () => 'Limpar o preço do gás e restaurar o peso e os consumos padrão? As vendas anteriores mantêm o custo registrado.'
    };
    if (perguntas[tipo] && window.confirm(perguntas[tipo]())) {
      await save('apagar', { tipo, id: id || null });
    }
    return;
  }
  if (act === 'page') {
    page = id;
    draw();
    notice('');
    return;
  }
  if (act === 'alertas') {
    alerts();
    return;
  }
  if (act === 'sub') {
    recipeAction(act, id);
    draw();
    return;
  }
  if (['insumo', 'receita', 'ingredient'].includes(act)) {
    recipeAction(act, id);
    return;
  }
  if (['pedido', 'avulsa', 'item', 'confirmar', 'origens', 'editar-origem'].includes(act)) {
    commerceAction(act, id);
    return;
  }
  if (act === 'remover') {
    btn.closest('.line').remove();
    recipePreview();
    commercePreview();
    return;
  }
  if (['visto', 'pagar'].includes(act)) await save(act, {
    id
  });
});
document.addEventListener('input', e => {
  if (e.target.closest('#dialogbody')) {
    recipePreview(e.target);
    commercePreview(e.target);
  }
});
document.addEventListener('change', e => {
  if (e.target.closest('[data-filters]')) {
    changeFilter(e.target.name, e.target.value);
    draw();
  }
});
document.addEventListener('submit', async e => {
  e.preventDefault();
  const f = e.target;
  if (busy) return;
  if (f.id === 'auth') {
    const v = version,
      btn = f.querySelector('button');
    btn.disabled = true;
    const creds = values(f);
    try {
      const {
        data,
        error
      } = signup ? await api.auth.signUp({
        ...creds,
        options: {
          emailRedirectTo: startURL
        }
      }) : await api.auth.signInWithPassword(creds);
      if (error) throw error;
      if (signup && !data.session) {
        signup = false;
        authView();
        notice('Confira seu e-mail para confirmar o cadastro e entrar.');
      }
    } catch (err) {
      if (v === version) notice(message(err));
    } finally {
      btn.disabled = false;
    }
    return;
  }
  const action = f.dataset.save;
  if (!action) return;
  const d = values(f);
  delete d.id;
  if (f.dataset.id) d.id = f.dataset.id;
  if (action === 'pedido' && f.dataset.id) d.revisao = Number(f.dataset.revisao);
  if (action === 'insumo' && d.un !== 'caixa') d.por_caixa = 1;
  if (['receita', 'pedido', 'avulsa'].includes(action)) {
    d.itens = lines(f);
    delete d.qtd;
    delete d.un;
    delete d.preco;
    if (!d.itens.length) {
      $('#error').textContent = 'Inclua pelo menos um item.';
      return;
    }
    if (new Set(d.itens.map(i => i.id)).size !== d.itens.length) {
      $('#error').textContent = 'Agrupe itens repetidos em uma única linha.';
      return;
    }
  }
  if (action === 'receita' && d.fixo === '') d.fixo = null;
  await save(action, d);
});
try {
  if (!window.COZINHA || !window.supabase) throw new Error('Execute o build com a URL e a chave pública do Supabase. Consulte o README.');
  api = window.supabase.createClient(window.COZINHA.url, window.COZINHA.key, {
    auth: {
      storageKey: 'cozinha-' + new URL(startURL).pathname + '-' + new URL(window.COZINHA.url).hostname
    }
  });
  api.auth.onAuthStateChange((event, s) => {
    if (event === 'INITIAL_SESSION' || (s?.user.id ?? null) !== uid) setTimeout(() => session(s?.user), 0);
  });
} catch (e) {
  $('#content').innerHTML = '<h1>Configuração necessária</h1>';
  notice(message(e));
}

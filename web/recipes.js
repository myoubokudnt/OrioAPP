import { $, db, one, esc, money, num, button, input, number, select, fields, form, modal, empty, title, family, base, costs, recipeCost, priceSummary, values, lines, options } from './ui.js';
let tab = 'custos';
const units = ['g', 'kg', 'ml', 'L', 'unidade', 'caixa'];
const asOptions = a => a.map(x => [x, x]);
const positive = (label, key, v) => number(label, key, v, '0.000000001');
export function recipes() {
  const nav = [['custos', 'Custos'], ['receitas', 'Ingredientes (receita)'], ['gas', 'Gás']].map(([key, label]) => `<button data-act="sub" data-id="${key}" class="${tab === key ? 'on' : ''}">${label}</button>`).join('');
  let body;
  if (tab === 'custos') {
    body = `<div class="row section"><h2>Insumos e preços</h2>${button('Novo insumo', 'insumo', '', true)}</div>` + (db.insumos.map(s => `<article class="card row"><div><h3>${esc(s.nome)}</h3><div class="meta">${money(s.preco)} · ${num(s.qtd)} ${esc(s.un)}${s.un === 'caixa' ? ' × ' + s.por_caixa + ' unidades' : ''}</div></div><div><strong>R$ ${num(s.custo, 9)} / ${family(s.un)[0]}</strong> ${button('Editar', 'insumo', s.id)} ${button('Apagar', 'apagar-insumo', s.id)}</div></article>`).join('') || empty('Cadastre o primeiro insumo para montar suas receitas.'));
    if (db.historico.length) body += `<details class="card"><summary>Histórico de preços</summary>${[...db.historico].sort((a, b) => b.criado.localeCompare(a.criado)).map(h => `<p>${esc(one('insumos', h.insumo)?.nome)} · ${new Date(h.criado).toLocaleDateString('pt-BR')} · compra ${money(h.preco_anterior)} → ${money(h.preco_novo)} · base R$ ${num(h.anterior, 9)} → R$ ${num(h.novo, 9)} ${button('Apagar', 'apagar-historico', h.id)}</p>`).join('')}</details>`;
  } else if (tab === 'receitas') {
    body = `<div class="row section"><h2>Minhas receitas</h2>${button('Nova receita', 'receita', '', true)}</div>` + (db.receitas.map(r => `<article class="card"><div class="row"><div><h3>${esc(r.nome)}</h3><p class="meta">${r.rendimento} porções · ${money(recipeCost(r).portion)} de custo por porção</p></div>${button('Editar receita', 'receita', r.id)} ${button('Apagar', 'apagar-receita', r.id)}</div><details><summary>Ingredientes e custos</summary><ul>${db.ingredientes.filter(i => i.receita === r.id).map(i => `<li>${esc(one('insumos', i.insumo)?.nome)} · ${num(i.qtd, 6)} ${esc(i.un)}</li>`).join('')}</ul>${priceSummary(recipeCost(r))}<p>Acréscimo desejado ${num(r.margem)}%${r.fixo != null ? ' · Preço fixo por porção ' + money(r.fixo) : ''}</p></details></article>`).join('') || empty('Suas receitas aparecerão aqui.'));
  } else {
    const c = db.config[0];
    body = `<article class="card"><h2>Consumo de gás</h2><p class="sub">Ajuste as estimativas ao seu fogão. Custo atual por kg: ${money(c.preco / c.peso)}.</p>${form('gas', fields(positive('Preço do botijão (R$)', 'preco', c.preco || ''), positive('Peso do botijão (kg)', 'peso', c.peso)) + fields(positive('1–2 bocas, chama média (kg/h)', 'tipico', c.tipico), positive('4 bocas, fogo alto (kg/h)', 'alto', c.alto), positive('Forno adicional (kg/h)', 'forno', c.forno)) + '<p class="meta">Faixas de referência em kg/h: chama média 0,20–0,25 · fogo alto 0,70–0,80 · forno 0,25–0,35.</p>', 'Salvar configuração')} ${button('Limpar configuração de gás', 'apagar-gas')}</article>`;
  }
  return title('Receitas', 'Organize seus insumos e acompanhe o custo de cada porção.') + `<div class="tabs">${nav}</div>` + body;
}
function ingredient(i = {}) {
  const s = one('insumos', i.insumo) || db.insumos[0];
  return `<div class="line">${select('Insumo', 'id', db.insumos.map(s => [s.id, s.nome]), s.id)}${positive('Quantidade', 'qtd', i.qtd ?? 1)}${select('Unidade', 'un', asOptions(family(s.un)), i.un)}${button('Remover', 'remover')}</div>`;
}
export function recipeAction(act, id) {
  if (act === 'sub') {
    tab = id;
    return;
  }
  if (act === 'insumo') {
    const s = one('insumos', id) || {};
    modal(id ? 'Editar insumo' : 'Novo insumo', form('insumo', input('Nome do insumo', 'nome', s.nome) + fields(select('Unidade de compra', 'un', asOptions(units), s.un), positive('Preço total pago (R$)', 'preco', s.preco)) + fields(positive('Quantidade comprada', 'qtd', s.qtd ?? 1), number('Unidades por caixa', 'por_caixa', s.por_caixa ?? 1, 1, 'required step="1"')) + '<p id="unitcost" class="summary"></p>'));
    $('#dialogbody form').dataset.id = id;
  } else if (act === 'receita') {
    if (!db.insumos.length) {
      modal('Primeiro insumo', `<p class="sub">Cadastre um insumo para montar a lista de ingredientes.</p>${button('Cadastrar insumo', 'insumo')}`);
      return;
    }
    const r = one('receitas', id) || {},
      items = db.ingredientes.filter(i => i.receita === id);
    modal(id ? 'Editar receita' : 'Nova receita', form('receita', input('Nome da receita', 'nome', r.nome) + fields(number('Rendimento (porções)', 'rendimento', r.rendimento ?? 1, 1, 'required step="1"'), number('Outros custos (R$)', 'outros', r.outros ?? 0)) + '<h3>Ingredientes</h3><div id="lines">' + (items.length ? items : [{}]).map(ingredient).join('') + '</div>' + button('Adicionar ingrediente', 'ingredient') + fields(number('Fogão (min)', 'minutos', r.minutos ?? 0), select('Perfil de chama', 'perfil', [['tipico', '1–2 bocas · média'], ['alto', '4 bocas · alta']], r.perfil), number('Forno (min)', 'min_forno', r.min_forno ?? 0)) + fields(number('Acréscimo sobre o custo (%)', 'margem', r.margem ?? 100), number('Preço fixo por porção (R$, opcional)', 'fixo', r.fixo, 0, 'step="any"')) + '<div id="preview"></div>'));
    $('#dialogbody form').dataset.id = id;
  } else if (act === 'ingredient') $('#lines').insertAdjacentHTML('beforeend', ingredient());
  recipePreview();
}
export function recipePreview(target) {
  const f = $('#dialogbody form');
  if (!f) return;
  if (f.dataset.save === 'insumo') {
    const d = values(f),
      box = d.un === 'caixa';
    f.elements.por_caixa.closest('label').hidden = !box;
    f.elements.por_caixa.disabled = !box;
    const total = box ? d.qtd * f.elements.por_caixa.value : base(d.qtd, d.un);
    $('#unitcost').textContent = (box ? 'Use o preço total de todas as caixas. ' : '') + 'Custo por ' + family(d.un)[0] + ': R$ ' + num(total ? d.preco / total : 0, 9);
  }
  if (f.dataset.save === 'receita') {
    if (target?.name === 'id') {
      const row = target.closest('.line');
      row.querySelector('[name=un]').innerHTML = options(asOptions(family(one('insumos', target.value).un)));
    }
    const d = values(f);
    $('#preview').innerHTML = priceSummary(costs(d, lines(f))) + (+d.minutos + +d.min_forno > 0 && !+db.config[0].preco ? '<p class="warn">Configure o botijão na aba Gás para incluir esse custo.</p>' : '');
  }
}

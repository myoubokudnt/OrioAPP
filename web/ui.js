export const $ = (s, root = document) => root.querySelector(s);
export const esc = v => String(v ?? '').replace(/[&<>"']/g, c => ({
  '&': '&amp;',
  '<': '&lt;',
  '>': '&gt;',
  '"': '&quot;',
  "'": '&#39;'
})[c]);
export const money = n => Number(n).toLocaleString('pt-BR', {
  style: 'currency',
  currency: 'BRL'
});
export const num = (n, d = 2) => Number(n).toLocaleString('pt-BR', {
  maximumFractionDigits: d
});
export const day = (date = new Date()) => new Intl.DateTimeFormat('sv-SE', {
  timeZone: 'America/Sao_Paulo',
  year: 'numeric',
  month: '2-digit',
  day: '2-digit'
}).format(date);
export const dateBR = d => d.split('-').reverse().join('/');
export const db = {};
export const one = (table, id) => db[table].find(r => r.id === id);
export const input = (label, name, value = '', type = 'text', attrs = 'required') => `<label>${label}<input type="${type}" name="${name}" value="${esc(value)}" ${attrs}></label>`;
export const number = (label, name, value, min = '0', attrs = 'required step="any"') => input(label, name, value, 'number', `min="${min}" ${attrs}`);
export const options = (entries, selected) => entries.map(([val, label]) => `<option value="${esc(val)}" ${String(val) === String(selected) ? 'selected' : ''}>${esc(label)}</option>`).join('');
export const select = (label, name, entries, selected) => `<label>${label}<select name="${name}" required>${options(entries, selected)}</select></label>`;
export const button = (label, action, id = '', primary = false) => `<button type="button" data-act="${action}" data-id="${esc(id)}" class="${primary ? 'primary' : ''}">${esc(label)}</button>`;
export const empty = text => `<p class="empty">${esc(text)}</p>`;
export const title = (name, desc, act = '') => `<div class="row title"><div><h1>${name}</h1><p class="sub">${desc}</p></div>${act}</div>`;
export const fields = (...els) => `<div class="fields">${els.join('')}</div>`;
export const form = (action, body, submit = 'Salvar') => `<form data-save="${action}">${body}<div class="actions"><button class="primary">${submit}</button></div></form>`;
export function modal(title, body) {
  $('#dialogtitle').textContent = title;
  $('#dialogbody').innerHTML = body;
  $('#error').textContent = '';
  if (!$('#editor').open) $('#editor').showModal();
}
export const notice = text => {
  const p = $('#notice');
  p.textContent = text;
  p.hidden = !text;
};
export const values = f => Object.fromEntries(new FormData(f));
export function family(u) {
  return ['g', 'kg'].includes(u) ? ['g', 'kg'] : ['ml', 'L'].includes(u) ? ['ml', 'L'] : ['unidade'];
}
export const base = (q, u) => Number(q) * (['kg', 'L'].includes(u) ? 1000 : 1);
// Apenas prévia de tela. PostgreSQL calcula os valores persistidos de forma independente.
export function costs(r, items, c = db.config[0]) {
  const ingredients = items.reduce((v, i) => v + base(i.qtd, i.un) * Number(one('insumos', i.insumo ?? i.id)?.custo ?? 0), 0);
  const gas = (Number(r.minutos) * Number(c[r.perfil]) + Number(r.min_forno) * Number(c.forno)) * Number(c.preco) / (60 * Number(c.peso));
  const total = ingredients + gas + Number(r.outros),
    portion = total / Math.max(1, Number(r.rendimento));
  return {
    ingredients,
    gas,
    total,
    portion,
    suggest: total * (1 + Number(r.margem) / 100),
    unit: portion * (1 + Number(r.margem) / 100)
  };
}
export const recipeCost = r => costs(r, db.ingredientes.filter(i => i.receita === r.id));
export function lines(f) {
  return [...f.querySelectorAll('.line')].map(row => Object.fromEntries([...row.querySelectorAll('[name]')].map(el => [el.name, el.value])));
}
export function priceSummary(c) {
  return `<div class="summary">${[['Ingredientes', c.ingredients], ['Gás', c.gas], ['Outros custos', c.total - c.gas - c.ingredients], ['Custo total', c.total], ['Custo por porção', c.portion], ['Venda sugerida · receita', c.suggest], ['Venda sugerida · porção', c.unit]].map(([k, v]) => `<p><span>${k}</span><strong>${money(v)}</strong></p>`).join('')}</div>`;
}

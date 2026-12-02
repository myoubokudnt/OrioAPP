import { $, db, one, esc, money, num, day, dateBR, button, select, number, input, fields, title, empty, modal, form, recipeCost, lines } from './ui.js';
const filter = {
  inicio: '',
  fim: '',
  origem: '',
  mes: day().slice(0, 7)
};
const origins = () => db.origens.map(o => [o.id, o.nome]);
const itemsOf = (table, key, id) => db[table].filter(i => i[key] === id);
const gross = items => items.reduce((n, i) => n + i.preco * i.qtd, 0);
const spent = items => items.reduce((n, i) => n + i.por_porcao * i.qtd, 0);
const itemText = items => items.map(i => `${i.qtd} × ${esc(i.nome ?? one('receitas', i.receita)?.nome)} · ${money(i.preco)}/porção`).join('<br>');
const saleItems = s => itemsOf('venda_itens', 'venda', s.id);
export function changeFilter(key, value) {
  filter[key] = value;
}
export function orders() {
  if (filter.origem && !one('origens', filter.origem)) filter.origem = '';
  const list = db.pedidos.filter(p => !p.vendido && (!filter.inicio || p.dia >= filter.inicio) && (!filter.fim || p.dia <= filter.fim) && (!filter.origem || p.origem === filter.origem)).sort((a, b) => (a.dia + (a.hora || '')).localeCompare(b.dia + (b.hora || '')));
  const today = day();
  return title('Pedidos agendados', 'Entregas organizadas por data.', button('Novo pedido', 'pedido', '', true)) + `<div class="filters" data-filters>${input('De', 'inicio', filter.inicio, 'date', '')}${input('Até', 'fim', filter.fim, 'date', '')}${select('Origem', 'origem', [['', 'Todas as origens'], ...origins()], filter.origem)}</div>${button('Gerenciar origens', 'origens')}<div class="section">` + (list.map(p => {
    const items = itemsOf('pedido_itens', 'pedido', p.id),
      tag = p.dia < today ? 'Atrasado' : p.dia === today ? 'Hoje' : 'Agendado';
    return `<article class="card"><div class="row"><h3>${esc(p.cliente)}</h3><span class="tag ${tag === 'Agendado' ? '' : 'warn'}">${tag}</span></div><p>${dateBR(p.dia)} ${esc(p.hora?.slice(0, 5))} · ${esc(one('origens', p.origem)?.nome)}</p><p class="meta">${itemText(items)}</p>${p.endereco || p.telefone ? `<p>${[p.endereco, p.telefone].filter(Boolean).map(esc).join(' · ')}</p>` : ''}${p.notas?.trim() ? `<p><strong>Observação: ${esc(p.notas)}</strong></p>` : ''}<div class="row"><strong>${money(gross(items))}</strong>${button('Editar pedido', 'pedido', p.id)} ${button('Marcar como vendido', 'confirmar', p.id)} ${button('Apagar pedido', 'apagar-pedido', p.id)}</div></article>`;
  }).join('') || empty('Nenhum pedido agendado para este filtro.')) + '</div>';
}
function monthly(m) {
  return db.vendas.filter(v => v.dia.startsWith(m));
}
function grossMonth(m) {
  return monthly(m).reduce((s, v) => s + gross(saleItems(v)), 0);
}
export function sales() {
  const m = filter.mes || day().slice(0, 7),
    list = monthly(m).sort((a, b) => b.dia.localeCompare(a.dia) || b.registrada.localeCompare(a.registrada));
  const byOrigin = new Map();
  const originNames = new Map();
  let received = 0,
    total = 0,
    cost = 0;
  for (const s of list) {
    const items = saleItems(s),
      amount = gross(items);
    total += amount;
    cost += spent(items);
    if (s.pago) received += amount;
    if (!originNames.has(s.origem)) originNames.set(s.origem, one('origens', s.origem)?.nome ?? s.origem_nome);
    byOrigin.set(s.origem, (byOrigin.get(s.origem) || 0) + amount);
  }
  const [year, month] = m.split('-').map(Number);
  const months = Array.from({
    length: 6
  }, (_, i) => new Date(Date.UTC(year, month - 6 + i, 15)).toISOString().slice(0, 7));
  const totals = months.map(grossMonth),
    prev = totals[4],
    max = Math.max(1, ...totals);
  return title('Vendas', 'Receita, recebimentos e lucro do mês.', button('Venda avulsa', 'avulsa', '', true)) + `<div class="filters" data-filters>${input('Mês de referência', 'mes', m, 'month')}</div><div class="metrics">${[['Total vendido', total], ['Recebido', received], ['Pendente', total - received], ['Lucro', total - cost]].map(([k, v]) => `<div class="metric">${k}<strong>${money(v)}</strong></div>`).join('')}</div>
 <div class="grid"><article class="card"><h3>Vendas nos últimos 6 meses</h3>${months.map((k, i) => `<div class="bar"><span>${k.slice(5)}/${k.slice(2, 4)}</span><progress aria-label="Vendas em ${k}" max="${max}" value="${totals[i]}"></progress><b>${money(totals[i])}</b></div>`).join('')}<small>${prev ? num((total - prev) * 100 / prev) + '% em relação ao mês anterior.' : 'Mês anterior sem vendas para comparação.'}</small></article>
 <article class="card"><h3>Vendas por origem</h3>${[...byOrigin.entries()].sort((a, b) => b[1] - a[1]).map(([id, v]) => `<p class="pair"><span>${esc(originNames.get(id))}</span><b>${money(v)}</b></p>`).join('') || '<p class="meta">Sem vendas no mês.</p>'}</article></div>
 <section class="section"><h2>Vendas registradas</h2>${list.map(s => {
    const items = saleItems(s);
    return `<article class="card"><div class="row"><h3>${esc(s.cliente)}</h3><span class="tag ${s.pago ? '' : 'warn'}">${s.pago ? 'Pago' : 'Pendente'}</span></div><p>${dateBR(s.dia)} · ${esc(s.origem_nome)}</p><p class="meta">${itemText(items)}</p><div class="row"><strong>${money(gross(items))} · custo ${money(spent(items))}</strong>${s.pago ? '' : button('Marcar como pago', 'pagar', s.id)} ${button('Apagar venda', 'apagar-venda', s.id)}</div><details><summary>Custo registrado na venda</summary>${items.map(i => `<p><b>${esc(i.nome)}</b> · lote de ${i.rendimento} porções: ingredientes ${money(i.ingredientes)}, gás ${money(i.gas)}, outros ${money(i.outros)}, total ${money(i.total)}. Por porção: ${money(i.por_porcao)}.</p>`).join('')}</details></article>`;
  }).join('') || empty('Nenhuma venda registrada neste mês.')}</section>`;
}
function item(saved) {
  const r = saved ? one('receitas', saved.receita) : db.receitas[0];
  return `<div class="line">${select('Receita', 'id', db.receitas.map(r => [r.id, r.nome]), r.id)}${number('Porções', 'qtd', saved?.qtd ?? 1, 1, 'required step="1"')}${number('Preço por porção (R$)', 'preco', saved?.preco ?? r.fixo ?? recipeCost(r).unit)}${button('Remover', 'remover')}</div>`;
}
export function commercePreview(target) {
  const f = $('#dialogbody form');
  if (!['avulsa', 'pedido'].includes(f?.dataset.save)) return;
  if (target?.name === 'id') {
    const r = one('receitas', target.value);
    target.closest('.line').querySelector('[name=preco]').value = r.fixo ?? recipeCost(r).unit;
  }
  $('#orderTotal').textContent = 'Valor total: ' + money(gross(lines(f)));
}
export function commerceAction(act, id) {
  if (act === 'origens') {
    modal('Origens de pedidos', form('origem', input('Nova origem', 'nome'), 'Adicionar origem') + db.origens.map(o => `<div class="row card"><span>${esc(o.nome)}</span>${button('Renomear', 'editar-origem', o.id)} ${button('Apagar', 'apagar-origem', o.id)}</div>`).join(''));
    return;
  }
  if (act === 'editar-origem') {
    modal('Renomear origem', form('origem', input('Nome', 'nome', one('origens', id).nome)));
    $('#dialogbody form').dataset.id = id;
    return;
  }
  if (act === 'confirmar') {
    modal('Marcar pedido como vendido', form('vender', '<p>O custo será registrado agora. O preço combinado com o cliente será mantido.</p>' + select('Pagamento', 'pago', [['false', 'Pendente'], ['true', 'Pago']]), 'Registrar venda'));
    $('#dialogbody form').dataset.id = id;
    return;
  }
  if (act === 'pedido' || act === 'avulsa') {
    if (!db.receitas.length) {
      modal('Cadastre uma receita', '<p>Abra Receitas e monte a primeira receita para incluí-la em um pedido ou venda.</p>');
      return;
    }
    if (!db.origens.length) {
      modal('Cadastre uma origem', '<p>Adicione uma origem para registrar pedidos e vendas.</p>' + button('Gerenciar origens', 'origens'));
      return;
    }
    const sale = act === 'avulsa';
    const order = !sale && id ? one('pedidos', id) : null;
    if (id && !sale && (!order || order.vendido)) return;
    const contacts = fields(
      input('Horário (opcional)', 'hora', order?.hora ?? '', 'time', 'step="any"'),
      input('Telefone (opcional)', 'telefone', order?.telefone ?? '', 'tel', 'maxlength="40"'),
      input('Endereço (opcional)', 'endereco', order?.endereco ?? '', 'text', 'maxlength="500"')
    );
    const rows = order ? itemsOf('pedido_itens', 'pedido', order.id).map(item).join('') : item();
    const body = input('Cliente', 'cliente', order?.cliente) +
      fields(input(sale ? 'Data da venda' : 'Data da entrega', 'dia', order?.dia ?? day(), 'date'),
        select('Origem', 'origem', origins(), order?.origem)) +
      (sale ? select('Pagamento', 'pago', [['false', 'Pendente'], ['true', 'Pago']]) : contacts) +
      '<h3>Itens</h3><div id="lines">' + rows + '</div>' + button('Adicionar item', 'item') +
      '<label>Observações<textarea name="notas" maxlength="3000">' + esc(order?.notas) +
      '</textarea></label><p class="summary" id="orderTotal"></p>';
    modal(order ? 'Editar pedido agendado' : sale ? 'Venda avulsa' : 'Novo pedido agendado',
      form(act, body, order ? 'Salvar alterações' : sale ? 'Registrar venda' : 'Agendar pedido'));
    if (order) {
      const formData = $('#dialogbody form').dataset;
      formData.id = order.id;
      formData.revisao = order.revisao;
    }
  } else if (act === 'item') $('#lines').insertAdjacentHTML('beforeend', item());
  commercePreview();
}

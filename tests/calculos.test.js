import test from 'node:test';
import assert from 'node:assert/strict';
import { db, base, costs, family, esc } from '../web/ui.js';
test('100 ml de leite a R$ 10/L custam R$ 1 e gás inclui o forno', () => {
  db.insumos = [{
    id: 'leite',
    custo: 10 / base(1, 'L')
  }];
  const r = {
    minutos: 60,
    min_forno: 30,
    perfil: 'tipico',
    outros: 1,
    rendimento: 2,
    margem: 100
  };
  const c = costs(r, [{
    id: 'leite',
    qtd: 100,
    un: 'ml'
  }], {
    preco: 130,
    peso: 13,
    tipico: .225,
    forno: .30
  });
  assert.equal(c.ingredients, 1);
  assert.equal(c.gas, 3.75);
  assert.equal(c.total, 5.75);
  assert.equal(c.portion, 2.875);
  assert.equal(c.suggest, 11.5);
});
test('unidades permitidas e conversão de massa e contagem', () => {
  assert.deepEqual(family('caixa'), ['unidade']);
  assert.deepEqual(family('L'), ['ml', 'L']);
  assert.deepEqual(family('kg'), ['g', 'kg']);
  assert.equal(base(.2, 'kg'), 200);
  assert.equal(base(3, 'unidade'), 3);
});
test('texto de cadastro é escapado na apresentação', () => assert.equal(esc('<bolo & "pão">'), '&lt;bolo &amp; &quot;pão&quot;&gt;'));
// O painel histórico precisa funcionar mesmo sem consultar as receitas atuais.
test('painel de vendas usa o preço e o custo por porção congelados', async () => {
  const {sales, changeFilter} = await import('../web/commerce.js');
  changeFilter('mes', '2026-03');
  Object.assign(db, {
    origens: [{id: 'o', nome: 'Balcão'}],
    vendas: [{id: 'v', dia: '2026-03-10', origem: 'o', origem_nome: 'Balcão', cliente: 'Ana', pago: true}],
    venda_itens: [{venda: 'v', nome: 'Bolo', preco: 50, por_porcao: 20, qtd: 2, rendimento: 1,
      ingredientes: 18, gas: 1, outros: 1, total: 20}],
    receitas: [], insumos: [], ingredientes: []
  });
  const view = sales().replaceAll('\u00a0', ' ');
  assert.match(view, /Lucro<strong>R\$ 60,00/);
  assert.match(view, /Recebido<strong>R\$ 100,00/);
});

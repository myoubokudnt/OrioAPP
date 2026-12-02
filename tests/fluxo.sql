-- Executar somente após auth-ci.sql e schema.sql no banco descartável.
begin;
set local role authenticated;
set local request.jwt.claim.sub='00000000-0000-4000-8000-000000000001';
do $$
declare s uuid;r uuid;o uuid;p uuid;token uuid:=gen_random_uuid();args jsonb;
begin
 perform public.cozinha_salvar('iniciar','{}',gen_random_uuid());
 select id into strict o from public.origens where nome='iFood';
 perform public.cozinha_salvar('insumo','{"nome":"Leite","un":"L","preco":10,"qtd":1,"por_caixa":1}',gen_random_uuid());
 select id into strict s from public.insumos;
 perform public.cozinha_salvar('gas','{"preco":130,"peso":13,"tipico":0.225,"alto":0.75,"forno":0.30}',gen_random_uuid());
 perform public.cozinha_salvar('receita',jsonb_build_object('nome','Creme','rendimento',2,'minutos',60,'perfil','tipico',
 'min_forno',30,'outros',1,'margem',100,'fixo',4,'itens',jsonb_build_array(jsonb_build_object('id',s,'qtd',100,'un','ml'))),gen_random_uuid());
 select id into strict r from public.receitas;
 args:=jsonb_build_object('cliente','Cliente','dia','2026-03-15','origem',o,
 'itens',jsonb_build_array(jsonb_build_object('id',r,'qtd',3,'preco',4)));
 perform public.cozinha_salvar('pedido',args,token);
 perform public.cozinha_salvar('pedido',args,token);
 select id into strict p from public.pedidos where endereco='' and telefone='';
 perform public.cozinha_salvar('pedido',args || jsonb_build_object('id',p,'revisao',1,'cliente','Cliente editado',
   'endereco','Rua B','telefone','456','notas','Sem açúcar','itens',jsonb_build_array(jsonb_build_object('id',r,'qtd',2,'preco',7))),gen_random_uuid());
 if not exists(select from public.pedidos where id=p and revisao=2 and endereco='Rua B' and telefone='456' and notas='Sem açúcar')
 or not exists(select from public.pedido_itens where pedido=p and qtd=2 and preco=7) then raise exception 'Falha ao editar pedido'; end if;
 begin
   perform public.cozinha_salvar('pedido',args||jsonb_build_object('id',p,'revisao',1),gen_random_uuid());
   raise exception 'Aceitou revisão antiga';
 exception when raise_exception then
   if sqlerrm not like 'O pedido foi alterado%' then raise; end if;
 end;
 perform public.cozinha_salvar('pedido',args||jsonb_build_object('id',p,'revisao',2),gen_random_uuid());
 if not exists(select from public.pedidos where id=p and revisao=3 and endereco='' and telefone='') then raise exception 'Falha ao limpar contatos'; end if;
 perform public.cozinha_salvar('vender',jsonb_build_object('id',p),gen_random_uuid());
 perform public.cozinha_salvar('vender',jsonb_build_object('id',p),gen_random_uuid());
 begin
   perform public.cozinha_salvar('pedido',args||jsonb_build_object('id',p,'revisao',3),gen_random_uuid());
   raise exception 'Aceitou edição após a venda';
 exception when raise_exception then
   if sqlerrm not like 'O pedido foi alterado%' then raise; end if;
 end;
 if not exists(select from public.venda_itens where ingredientes=1 and gas=3.75 and total=5.75 and por_porcao*qtd=8.625 and preco*qtd=12)
 then raise exception 'Falha na conversão ou no snapshot'; end if;
 perform public.cozinha_salvar('insumo',jsonb_build_object('id',s,'nome','Leite','un','L','preco',20,'qtd',1,'por_caixa',1),gen_random_uuid());
 if not exists(select from public.alertas where anterior=5.75 and novo=6.75 and sugerido_novo=13.5 and real_pct<desejada)
 or not exists(select from public.historico where anterior=.01 and novo=.02)
 or not exists(select from public.venda_itens where total=5.75) then raise exception 'Falha no alerta, histórico ou snapshot'; end if;
 perform public.cozinha_salvar('pagar',jsonb_build_object('id',p),gen_random_uuid());
 if not exists(select from public.vendas where pago) then raise exception 'Falha na baixa'; end if;
 perform public.cozinha_salvar('avulsa',args||'{"pago":true}',gen_random_uuid());
 if not exists(select from public.vendas where dia='2026-03-15' and pago) then raise exception 'Falha na venda avulsa'; end if;
 perform public.cozinha_salvar('insumo',jsonb_build_object('id',s,'nome','Leite','un','L','preco',20.01,'qtd',1,'por_caixa',1),gen_random_uuid());
 if (select count(*) from public.alertas)<>1 then raise exception 'Limite de alerta ignorado'; end if;
 perform public.cozinha_salvar('insumo','{"nome":"Ovos","un":"caixa","preco":48,"qtd":2,"por_caixa":12}',gen_random_uuid());
 if not exists(select from public.insumos where nome='Ovos' and custo=2) then raise exception 'Custo de caixa incorreto'; end if;
 perform public.cozinha_salvar('gas','{"preco":260,"peso":13,"tipico":0.225,"alto":0.75,"forno":0.30}',gen_random_uuid());
 perform public.cozinha_salvar('receita',jsonb_build_object('id',r,'nome','Creme novo','rendimento',5,'minutos',5,'perfil','alto',
 'min_forno',0,'outros',4,'margem',75,'itens',jsonb_build_array(jsonb_build_object('id',s,'qtd',500,'un','ml'))),gen_random_uuid());
 if not exists(select from public.venda_itens where venda=p and nome='Creme' and rendimento=2 and gas=3.75 and total=5.75)
 then raise exception 'Edição posterior alterou venda antiga'; end if;

 -- Dados sintéticos dentro da transação revertida ao final do teste.
 perform public.cozinha_salvar('pedido',args,gen_random_uuid());
 begin
   perform public.cozinha_salvar('apagar',jsonb_build_object('tipo','receita','id',r),gen_random_uuid());
   raise exception 'Teste: receita em pedido aberto foi apagada';
 exception when raise_exception then
   if sqlerrm not like 'Esta receita está em um pedido agendado%' then raise; end if;
 end;
 begin
   perform public.cozinha_salvar('apagar',jsonb_build_object('tipo','insumo','id',s),gen_random_uuid());
   raise exception 'Teste: insumo em uso foi apagado';
 exception when raise_exception then
   if sqlerrm not like 'Remova este insumo%' then raise; end if;
 end;
 perform public.cozinha_salvar('apagar',jsonb_build_object('tipo','pedido','id',(select id from public.pedidos where not vendido)),gen_random_uuid());
 perform public.cozinha_salvar('apagar',jsonb_build_object('tipo','alerta','id',(select id from public.alertas limit 1)),gen_random_uuid());
 perform public.cozinha_salvar('apagar',jsonb_build_object('tipo','historico','id',(select id from public.historico limit 1)),gen_random_uuid());
 perform public.cozinha_salvar('apagar',jsonb_build_object('tipo','receita','id',r),gen_random_uuid());
 perform public.cozinha_salvar('apagar',jsonb_build_object('tipo','insumo','id',s),gen_random_uuid());
 perform public.cozinha_salvar('apagar',jsonb_build_object('tipo','origem','id',o),gen_random_uuid());
 perform public.cozinha_salvar('apagar','{"tipo":"gas"}',gen_random_uuid());
 if exists(select from public.config where preco<>0 or peso<>13) or exists(select from public.receitas where id=r)
 or exists(select from public.insumos where id=s) or exists(select from public.origens where id=o)
 or not exists(select from public.vendas where id=p and origem_nome='iFood')
 or not exists(select from public.venda_itens where venda=p and total=5.75) then raise exception 'Falha ao preservar o histórico de vendas'; end if;
 token:=gen_random_uuid();
 perform public.cozinha_salvar('apagar',jsonb_build_object('tipo','venda','id',p),token);
 perform public.cozinha_salvar('apagar',jsonb_build_object('tipo','venda','id',p),token);
 if exists(select from public.vendas where id=p) or exists(select from public.pedidos where id=p)
 or exists(select from public.venda_itens where venda=p) or (select count(*) from public.vendas)<>1 then raise exception 'Falha ao excluir venda'; end if;
 if has_table_privilege('authenticated','public.venda_itens','UPDATE') or has_table_privilege('authenticated','public.venda_itens','INSERT')
 or has_function_privilege('anon','public.cozinha_salvar(text,jsonb,uuid)','EXECUTE') then raise exception 'Permissões incorretas'; end if;
end $$;
set local request.jwt.claim.sub='00000000-0000-4000-8000-000000000002';
do $$ begin
 perform public.cozinha_salvar('iniciar','{}',gen_random_uuid());
 if jsonb_array_length(public.cozinha_ler()->'vendas')<>0 or exists(select from public.insumos) or exists(select from public.venda_itens)
 then raise exception 'Isolamento inválido'; end if;
end $$;
rollback;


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
 args:=jsonb_build_object('cliente','Cliente','dia','2026-03-15','endereco','Rua A','telefone','123','origem',o,
 'itens',jsonb_build_array(jsonb_build_object('id',r,'qtd',3,'preco',4)));
 perform public.cozinha_salvar('pedido',args,token);
 perform public.cozinha_salvar('pedido',args,token);
 select id into strict p from public.pedidos;
 perform public.cozinha_salvar('vender',jsonb_build_object('id',p),gen_random_uuid());
 perform public.cozinha_salvar('vender',jsonb_build_object('id',p),gen_random_uuid());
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


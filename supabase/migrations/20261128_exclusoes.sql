
alter table public.pedidos alter column origem drop not null;
alter table public.pedidos add constraint pedido_aberto_tem_origem check(vendido or origem is not null);
alter table public.pedidos drop constraint pedidos_owner_id_origem_fkey,
  add constraint pedidos_owner_id_origem_fkey foreign key(owner_id,origem) references public.origens(owner_id,id);

-- O chamador verifica a sessão e serializa as escritas da conta.
create function cozinha_priv.apagar(u uuid,tipo text,alvo uuid) returns void
language plpgsql set search_path='' as $$
begin
  case tipo
  when 'insumo' then
    if exists(select from public.ingredientes where owner_id=u and insumo=alvo) then
      raise exception 'Remova este insumo das receitas que o utilizam antes de apagá-lo.';
    end if;
    delete from public.alertas where owner_id=u and insumo=alvo;
    delete from public.insumos where owner_id=u and id=alvo;
  when 'receita' then
    if exists(select from public.pedido_itens i join public.pedidos p on (p.owner_id,p.id)=(i.owner_id,i.pedido)
              where i.owner_id=u and i.receita=alvo and not p.vendido) then
      raise exception 'Esta receita está em um pedido agendado. Finalize ou apague o pedido primeiro.';
    end if;
    -- Itens vendidos já têm nome, quantidade, preço e custo gravados em venda_itens.
    delete from public.pedido_itens where owner_id=u and receita=alvo;
    delete from public.receitas where owner_id=u and id=alvo;
  when 'origem' then
    if exists(select from public.pedidos where owner_id=u and origem=alvo and not vendido) then
      raise exception 'Esta origem está em um pedido agendado. Finalize ou apague o pedido primeiro.';
    end if;
    update public.pedidos set origem=null where owner_id=u and origem=alvo and vendido;
    delete from public.origens where owner_id=u and id=alvo;
  when 'pedido' then delete from public.pedidos where owner_id=u and id=alvo and not vendido;
  when 'venda' then delete from public.pedidos where owner_id=u and id=alvo and vendido;
  when 'historico' then delete from public.historico where owner_id=u and id=alvo;
  when 'alerta' then delete from public.alertas where owner_id=u and id=alvo;
  when 'gas' then
    update public.config set preco=default,peso=default,tipico=default,alto=default,forno=default where owner_id=u;
  else raise exception 'Tipo de registro inválido.';
  end case;
  if not found then raise exception 'Registro indisponível. Atualize a lista e tente novamente.'; end if;
end $$;
revoke all on function cozinha_priv.apagar(uuid,text,uuid) from public,anon,authenticated;
create or replace function cozinha_priv.executar(acao text,d jsonb,token uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); resposta jsonb:='{}'; pid uuid;
begin
 if u is null or token is null then raise exception 'Sessão ou identificador inválido.'; end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,0));
 if acao='iniciar' then
  insert into public.config(owner_id) values(u) on conflict do nothing;
  if found then
   insert into public.origens(owner_id,nome) select u,n from unnest(array['Trabalho Hugo','Escola Yasmin','Trabalho Mila','iFood','99']) n;
  end if;
  return resposta;
 end if;
 select o.resposta into resposta from cozinha_priv.operacoes o where o.owner_id=u and o.token=executar.token;
 if found then return resposta; end if;
 resposta:='{}';
 case acao
 when 'apagar' then perform cozinha_priv.apagar(u,d->>'tipo',(d->>'id')::uuid);
 when 'insumo' then resposta:=jsonb_build_object('avisos',cozinha_priv.insumo_salvar(u,d));
 when 'receita' then perform cozinha_priv.receita_salvar(u,d);
 when 'gas' then
  update public.config set preco=(d->>'preco')::cozinha_priv.positivo,peso=(d->>'peso')::numeric,
  tipico=(d->>'tipico')::numeric,alto=(d->>'alto')::numeric,forno=(d->>'forno')::numeric where owner_id=u;
 when 'limite' then update public.config set limite=(d->>'limite')::numeric where owner_id=u;
 when 'origem' then
  if d->>'id' is null then insert into public.origens(owner_id,nome) values(u,trim(d->>'nome'));
  else update public.origens set nome=trim(d->>'nome') where owner_id=u and id=(d->>'id')::uuid;
   if not found then raise exception 'Origem indisponível.'; end if;
  end if;
 when 'pedido' then pid:=cozinha_priv.pedido_criar(u,d,false);
 when 'avulsa' then pid:=cozinha_priv.pedido_criar(u,d,true); perform cozinha_priv.vender(u,pid,(d->>'pago')::boolean);
 when 'vender' then perform cozinha_priv.vender(u,(d->>'id')::uuid,coalesce((d->>'pago')::boolean,false));
 when 'pagar' then update public.vendas set pago=true where owner_id=u and id=(d->>'id')::uuid;
 when 'visto' then update public.alertas set visto=true where owner_id=u and id=(d->>'id')::uuid;
 else raise exception 'Operação desconhecida.';
 end case;
 insert into cozinha_priv.operacoes values(u,token,resposta);
 return resposta;
end $$;
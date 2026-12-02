-- Execute uma vez, em um projeto Supabase novo. A instalação é atômica.
begin;
create schema cozinha_priv;
revoke all on schema cozinha_priv from public, anon, authenticated;
create domain cozinha_priv.positivo as numeric check(value > 0 and value <= 1000000000);
create domain cozinha_priv.valor as numeric check(value >= 0 and value <= 1000000000);
create domain cozinha_priv.nome as text check(length(trim(value)) between 1 and 160);
create table public.config (
 owner_id uuid primary key references auth.users on delete cascade,
 preco cozinha_priv.valor not null default 0, peso cozinha_priv.positivo not null default 13,
 tipico cozinha_priv.positivo not null default .225, alto cozinha_priv.positivo not null default .75,
 forno cozinha_priv.positivo not null default .30, limite cozinha_priv.valor not null default 5
);
create table public.origens (
 owner_id uuid references public.config on delete cascade, id uuid default gen_random_uuid(),
 nome cozinha_priv.nome not null, primary key(owner_id,id), unique(owner_id,nome)
);
create table public.insumos (
 owner_id uuid references public.config on delete cascade, id uuid default gen_random_uuid(),
 nome cozinha_priv.nome not null, un text not null check(un in ('g','kg','ml','L','unidade','caixa')),
 preco cozinha_priv.positivo not null, qtd cozinha_priv.positivo not null,
 por_caixa integer not null check(por_caixa between 1 and 1000000),
 custo numeric generated always as (preco/(qtd * case when un in ('kg','L') then 1000 when un='caixa' then por_caixa else 1 end)) stored,
 check(un<>'caixa' or qtd=trunc(qtd)), primary key(owner_id,id)
);
create table public.historico (
 owner_id uuid not null,id uuid default gen_random_uuid(),insumo uuid not null,
 anterior numeric not null,novo numeric not null,preco_anterior numeric not null,preco_novo numeric not null,
 criado timestamptz not null default now(),primary key(owner_id,id),
 foreign key(owner_id,insumo) references public.insumos on delete cascade
);
create table public.receitas (
 owner_id uuid references public.config on delete cascade,id uuid default gen_random_uuid(),
 nome cozinha_priv.nome not null,rendimento integer not null check(rendimento between 1 and 1000000),
 minutos cozinha_priv.valor not null,perfil text not null check(perfil in ('tipico','alto')),
 min_forno cozinha_priv.valor not null,outros cozinha_priv.valor not null,
 margem cozinha_priv.valor not null,fixo cozinha_priv.valor,primary key(owner_id,id)
);
create table public.ingredientes (
 owner_id uuid not null,receita uuid not null,insumo uuid not null,qtd cozinha_priv.positivo not null,
 un text not null check(un in ('g','kg','ml','L','unidade')),
 base numeric generated always as (qtd * case when un in ('kg','L') then 1000 else 1 end) stored,
 primary key(owner_id,receita,insumo),foreign key(owner_id,receita) references public.receitas on delete cascade,
 foreign key(owner_id,insumo) references public.insumos
);
create table public.alertas (
 owner_id uuid not null,id uuid default gen_random_uuid(),receita uuid not null,insumo uuid not null,
 anterior numeric not null,novo numeric not null,variacao numeric not null,
 sugerido_ant numeric not null,sugerido_novo numeric not null,real_pct numeric,desejada numeric not null,
 visto boolean not null default false,criado timestamptz not null default now(),primary key(owner_id,id),
 foreign key(owner_id,receita) references public.receitas on delete cascade,
 foreign key(owner_id,insumo) references public.insumos
);
create table public.pedidos (
 owner_id uuid not null,id uuid default gen_random_uuid(),cliente cozinha_priv.nome not null,
 endereco text not null check(length(endereco)<=500),telefone text not null check(length(telefone)<=40),
 dia date not null check(dia between date '0001-01-01' and date '9999-12-31'),hora time,origem uuid not null,notas text not null check(length(notas)<=3000),
 avulsa boolean not null,revisao integer not null default 1,vendido boolean not null default false,primary key(owner_id,id),
 foreign key(owner_id,origem) references public.origens on delete cascade
);
create table public.pedido_itens (
 owner_id uuid not null,pedido uuid not null,receita uuid not null,qtd integer not null check(qtd between 1 and 1000000),
 preco cozinha_priv.valor not null,primary key(owner_id,pedido,receita),
 foreign key(owner_id,pedido) references public.pedidos on delete cascade,
 foreign key(owner_id,receita) references public.receitas
);
create table public.vendas (
 owner_id uuid not null,id uuid not null,cliente text not null,origem_nome text not null,origem uuid not null,
 dia date not null,registrada timestamptz not null default now(),pago boolean not null,
 primary key(owner_id,id),foreign key(owner_id,id) references public.pedidos on delete cascade
);
create table public.venda_itens (
 owner_id uuid not null,venda uuid not null,receita uuid not null,nome text not null,rendimento integer not null,
 ingredientes numeric not null,gas numeric not null,outros numeric not null,total numeric not null,
 por_porcao numeric not null,qtd integer not null,preco numeric not null,
 primary key(owner_id,venda,receita),foreign key(owner_id,venda) references public.vendas on delete cascade
);
-- Registro de idempotência: uma resposta perdida pode ser solicitada novamente.
create table cozinha_priv.operacoes (
 owner_id uuid references public.config on delete cascade, token uuid not null, resposta jsonb not null,
 primary key(owner_id,token)
);
alter table cozinha_priv.operacoes enable row level security;
revoke all on cozinha_priv.operacoes from public, anon, authenticated;
create policy minhas_operacoes on cozinha_priv.operacoes for select to authenticated using(owner_id=(select auth.uid()));
do $$
declare t text;
begin
 foreach t in array array['config','origens','insumos','historico','receitas','ingredientes','alertas','pedidos','pedido_itens','vendas','venda_itens'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('revoke all on public.%I from public, anon, authenticated',t);
  execute format('grant select on public.%I to authenticated',t);
  execute format('create policy meus_dados on public.%I for select to authenticated using(owner_id=(select auth.uid()))',t);
 end loop;
end $$;

create function cozinha_priv.familia(u text) returns text language sql immutable as $$
 select case when u in ('kg','g') then 'massa' when u in ('ml','L') then 'volume' when u in ('unidade','caixa') then 'contagem' end
$$;
-- Fonte única de custo atual. O painel de vendas nunca consulta esta função.
create function cozinha_priv.custos(dono uuid,rid uuid)
returns table(ingred numeric,gas numeric,outros numeric,total numeric,porcao numeric)
language sql stable set search_path='' as $$
 with partes as (
 select (select coalesce(sum(i.base*s.custo),0) from public.ingredientes i
 join public.insumos s on (s.owner_id,s.id)=(i.owner_id,i.insumo)
 where (i.owner_id,i.receita)=(r.owner_id,r.id)) ing,
 (r.minutos * case when r.perfil='alto' then c.alto else c.tipico end + r.min_forno*c.forno)*c.preco/(60*c.peso) g,
 r.outros o,r.rendimento n from public.receitas r join public.config c using(owner_id)
 where (r.owner_id,r.id)=(dono,rid))
 select ing,g,o,ing+g+o,(ing+g+o)/n from partes
$$;

create function cozinha_priv.insumo_salvar(u uuid,d jsonb) returns integer
language plpgsql set search_path='' as $$
declare antes public.insumos; depois public.insumos; avisos integer:=0;
begin
 if d->>'id' is null then
  insert into public.insumos(owner_id,nome,un,preco,qtd,por_caixa)
  values(u,trim(d->>'nome'),d->>'un',(d->>'preco')::numeric,(d->>'qtd')::numeric,(d->>'por_caixa')::integer);
  return 0;
 end if;
 select * into strict antes from public.insumos where owner_id=u and id=(d->>'id')::uuid;
 if cozinha_priv.familia(antes.un) is distinct from cozinha_priv.familia(d->>'un')
 and exists(select from public.ingredientes where owner_id=u and insumo=antes.id) then
  raise exception 'Este insumo está em uso. Cadastre outro para trocar a família de unidades.';
 end if;
 update public.insumos set nome=trim(d->>'nome'),un=d->>'un',preco=(d->>'preco')::numeric,
 qtd=(d->>'qtd')::numeric,por_caixa=(d->>'por_caixa')::int where owner_id=u and id=antes.id returning * into depois;
 if antes.preco<>depois.preco or antes.custo<>depois.custo then
  insert into public.historico(owner_id,insumo,anterior,novo,preco_anterior,preco_novo)
  values(u,antes.id,antes.custo,depois.custo,antes.preco,depois.preco);
 end if;
 if antes.custo<>depois.custo then
  with afetadas as (
   select r.*,k.total novo,k.total+i.base*(antes.custo-depois.custo) antigo
   from public.ingredientes i join public.receitas r on (r.owner_id,r.id)=(i.owner_id,i.receita)
   cross join lateral cozinha_priv.custos(u,r.id) k where i.owner_id=u and i.insumo=antes.id
  ), mudancas as (select *,100*(novo-antigo)/antigo pct from afetadas)
  insert into public.alertas(owner_id,receita,insumo,anterior,novo,variacao,sugerido_ant,sugerido_novo,real_pct,desejada)
  select u,id,antes.id,antigo,novo,pct,antigo*(1+margem/100),novo*(1+margem/100),
  100*(fixo*rendimento-novo)/novo,margem from mudancas
  where abs(pct)>=(select limite from public.config where owner_id=u);
  get diagnostics avisos=row_count;
 end if;
 return avisos;
end $$;

create function cozinha_priv.receita_salvar(u uuid,d jsonb) returns void language plpgsql set search_path='' as $$
declare rid uuid:=coalesce((d->>'id')::uuid,gen_random_uuid()); it jsonb; unidade text;
begin
 if jsonb_array_length(d->'itens') not between 1 and 200 or d->'itens' is null then raise exception 'Informe de 1 a 200 ingredientes.'; end if;
 if d->>'id' is not null and not exists(select from public.receitas where owner_id=u and id=rid) then raise exception 'Receita indisponível.'; end if;
 insert into public.receitas values(u,rid,trim(d->>'nome'),(d->>'rendimento')::int,(d->>'minutos')::numeric,d->>'perfil',
 (d->>'min_forno')::numeric,(d->>'outros')::numeric,(d->>'margem')::numeric,(d->>'fixo')::numeric)
 on conflict(owner_id,id) do update set nome=excluded.nome,rendimento=excluded.rendimento,minutos=excluded.minutos,
 perfil=excluded.perfil,min_forno=excluded.min_forno,outros=excluded.outros,margem=excluded.margem,fixo=excluded.fixo;
 delete from public.ingredientes where owner_id=u and receita=rid;
 for it in select * from jsonb_array_elements(d->'itens') loop
  select un into strict unidade from public.insumos where owner_id=u and id=(it->>'id')::uuid;
  if cozinha_priv.familia(unidade) is distinct from cozinha_priv.familia(it->>'un') then raise exception 'Unidade incompatível com o insumo.'; end if;
  insert into public.ingredientes(owner_id,receita,insumo,qtd,un) values(u,rid,(it->>'id')::uuid,(it->>'qtd')::numeric,it->>'un');
 end loop;
end $$;

create function cozinha_priv.pedido_criar(u uuid,d jsonb,av boolean) returns uuid language plpgsql set search_path='' as $$
declare
 pid uuid := (d->>'id')::uuid;
 cliente_novo text := trim(d->>'cliente');
 endereco_novo text := trim(coalesce(d->>'endereco',''));
 telefone_novo text := trim(coalesce(d->>'telefone',''));
 dia_novo date := (d->>'dia')::date;
 hora_nova time := nullif(d->>'hora','')::time;
 origem_nova uuid := (d->>'origem')::uuid;
 notas_novas text := coalesce(d->>'notas','');
 it jsonb;
begin
 if coalesce(jsonb_array_length(d->'itens'),0) not between 1 and 200 then raise exception 'Informe de 1 a 200 itens.'; end if;
 if pid is null then
   insert into public.pedidos(owner_id,cliente,endereco,telefone,dia,hora,origem,notas,avulsa)
   values(u,cliente_novo,endereco_novo,telefone_novo,dia_novo,hora_nova,origem_nova,notas_novas,av)
   returning id into pid;
 else
   -- A revisão impede que um formulário antigo sobrescreva outra edição.
   update public.pedidos set cliente=cliente_novo,endereco=endereco_novo,telefone=telefone_novo,
     dia=dia_novo,hora=hora_nova,origem=origem_nova,notas=notas_novas,revisao=revisao+1
   where owner_id=u and id=pid and not av and not avulsa and not vendido and revisao=(d->>'revisao')::int;
   if not found then raise exception 'O pedido foi alterado, vendido ou removido. Recarregue a página e abra o pedido novamente.'; end if;
   delete from public.pedido_itens where owner_id=u and pedido=pid;
 end if;
 for it in select * from jsonb_array_elements(d->'itens') loop
   insert into public.pedido_itens values(u,pid,(it->>'id')::uuid,(it->>'qtd')::int,(it->>'preco')::numeric);
 end loop;
 return pid;
end $$;
create function cozinha_priv.vender(u uuid,pid uuid,quitado boolean) returns void language plpgsql set search_path='' as $$
declare p public.pedidos;
begin
 select * into strict p from public.pedidos where owner_id=u and id=pid;
 if p.vendido then return; end if;
 if exists(select from public.pedido_itens i join public.receitas r on (r.owner_id,r.id)=(i.owner_id,i.receita)
 join public.config c on c.owner_id=u where i.owner_id=u and i.pedido=pid and c.preco=0 and r.minutos+r.min_forno>0)
 then raise exception 'Configure o preço do botijão antes de vender uma receita que usa gás.'; end if;
 insert into public.vendas(owner_id,id,cliente,origem,origem_nome,dia,pago)
 select u,pid,p.cliente,o.id,o.nome,case when p.avulsa then p.dia else (now() at time zone 'America/Sao_Paulo')::date end,quitado
 from public.origens o where o.owner_id=u and o.id=p.origem;
 insert into public.venda_itens
 select u,pid,r.id,r.nome,r.rendimento,k.ingred,k.gas,k.outros,k.total,k.porcao,i.qtd,i.preco
 from public.pedido_itens i join public.receitas r on (r.owner_id,r.id)=(i.owner_id,i.receita)
 cross join lateral cozinha_priv.custos(u,r.id) k where i.owner_id=u and i.pedido=pid;
 update public.pedidos set vendido=true where owner_id=u and id=pid;
end $$;
-- O único ponto de escrita verifica a identidade da sessão, nunca aceita owner_id.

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
create function cozinha_priv.executar(acao text,d jsonb,token uuid) returns jsonb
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
revoke all on all functions in schema cozinha_priv from public,anon,authenticated;
grant usage on schema cozinha_priv to authenticated;
grant execute on function cozinha_priv.executar(text,jsonb,uuid) to authenticated;
create function public.cozinha_salvar(acao text,d jsonb,token uuid) returns jsonb
language sql security invoker set search_path='' as $$ select cozinha_priv.executar(acao,d,token) $$;
revoke all on function public.cozinha_salvar(text,jsonb,uuid) from public,anon;
grant execute on function public.cozinha_salvar(text,jsonb,uuid) to authenticated;


-- Uma consulta com MVCC mantém totais e itens consistentes durante gravações concorrentes.
-- Para catálogos maiores, substituir esta leitura por endpoints paginados por período.
create function public.cozinha_ler() returns jsonb language sql stable security invoker set search_path='' as $$
 select jsonb_build_object(
 'config',(select coalesce(jsonb_agg(to_jsonb(x) - 'owner_id'),'[]') from public.config x where owner_id=(select auth.uid())),
 'origens',(select coalesce(jsonb_agg(to_jsonb(x) - 'owner_id' order by x.nome),'[]') from public.origens x where owner_id=(select auth.uid())),
 'insumos',(select coalesce(jsonb_agg(to_jsonb(x) - 'owner_id' order by x.nome),'[]') from public.insumos x where owner_id=(select auth.uid())),
 'historico',(select coalesce(jsonb_agg(to_jsonb(x) - 'owner_id'),'[]') from public.historico x where owner_id=(select auth.uid())),
 'receitas',(select coalesce(jsonb_agg(to_jsonb(x) - 'owner_id' order by x.nome),'[]') from public.receitas x where owner_id=(select auth.uid())),
 'ingredientes',(select coalesce(jsonb_agg(to_jsonb(x) - 'owner_id'),'[]') from public.ingredientes x where owner_id=(select auth.uid())),
 'alertas',(select coalesce(jsonb_agg(to_jsonb(x) - 'owner_id'),'[]') from public.alertas x where owner_id=(select auth.uid())),
 'pedidos',(select coalesce(jsonb_agg(to_jsonb(x) - 'owner_id'),'[]') from public.pedidos x where owner_id=(select auth.uid())),
 'pedido_itens',(select coalesce(jsonb_agg(to_jsonb(x) - 'owner_id'),'[]') from public.pedido_itens x where owner_id=(select auth.uid())),
 'vendas',(select coalesce(jsonb_agg(to_jsonb(x) - 'owner_id'),'[]') from public.vendas x where owner_id=(select auth.uid())),
 'venda_itens',(select coalesce(jsonb_agg(to_jsonb(x) - 'owner_id'),'[]') from public.venda_itens x where owner_id=(select auth.uid())))
$$;
revoke all on function public.cozinha_ler() from public,anon;
grant execute on function public.cozinha_ler() to authenticated;
commit;


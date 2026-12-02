alter table public.pedidos drop constraint pedidos_check,
  add column revisao integer not null default 1;

create or replace function cozinha_priv.pedido_criar(u uuid,d jsonb,av boolean) returns uuid language plpgsql set search_path='' as $$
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
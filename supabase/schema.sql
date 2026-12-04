-- HOST CONVENÇÃO | Acesso público sem autenticação e sem permissão de exclusão.
-- Fuso oficial dos registros: America/Fortaleza.
-- ATENÇÃO: qualquer pessoa com a URL pública pode consultar e alterar os dados.
create extension if not exists pgcrypto;

create table if not exists public.convention_people (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  operation text,
  size_status text not null default 'defined' check (size_status in ('defined','waiting')),
  shirt_size text,
  checked_in_at timestamptz,
  is_on_time boolean,
  shirt_delivered boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint valid_shirt_size check (shirt_size is null or shirt_size in ('PP','P','M','G','GG','XG','XGG','3G','4G')),
  constraint valid_size_state check ((size_status='waiting' and shirt_size is null) or (size_status='defined' and shirt_size is not null))
);
create unique index if not exists convention_people_name_ci on public.convention_people (lower(name));
create index if not exists convention_people_operation_idx on public.convention_people(operation);
create index if not exists convention_people_checkin_idx on public.convention_people(checked_in_at);

create table if not exists public.shirt_inventory (
  id uuid primary key default gen_random_uuid(),
  operation text not null,
  size text not null check (size in ('PP','P','M','G','GG','XG','XGG','3G','4G')),
  quantity integer not null default 0 check (quantity >= 0),
  updated_at timestamptz not null default now(),
  unique(operation,size)
);
create table if not exists public.shirt_deliveries (
  id uuid primary key default gen_random_uuid(),
  person_id uuid not null references public.convention_people(id) on delete restrict,
  operation text not null,
  size text not null,
  delivered_at timestamptz not null default now(),
  reversed_at timestamptz,
  created_by uuid
);
create index if not exists shirt_deliveries_person_idx on public.shirt_deliveries(person_id);

-- Estrutura reservada para módulos futuros de almoço e sorteio.
create table if not exists public.lunch_groups (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  created_at timestamptz not null default now()
);
create table if not exists public.lunch_group_operations (
  id uuid primary key default gen_random_uuid(),
  lunch_group_id uuid not null references public.lunch_groups(id) on delete restrict,
  operation text not null,
  unique(lunch_group_id,operation), unique(operation)
);
create table if not exists public.prizes (
  id uuid primary key default gen_random_uuid(),
  operation text not null,
  name text not null,
  quantity integer not null default 1 check(quantity >= 0),
  created_at timestamptz not null default now()
);
create table if not exists public.prize_draws (
  id uuid primary key default gen_random_uuid(),
  prize_id uuid not null references public.prizes(id) on delete restrict,
  person_id uuid not null references public.convention_people(id) on delete restrict,
  drawn_at timestamptz not null default now(),
  reversed_at timestamptz,
  created_by uuid
);

-- Remove dependência de auth.users em bancos já criados anteriormente.
alter table public.shirt_deliveries drop constraint if exists shirt_deliveries_created_by_fkey;
alter table public.prize_draws drop constraint if exists prize_draws_created_by_fkey;

-- RLS habilitado; acesso anônimo e autenticado apenas para SELECT/INSERT/UPDATE.
alter table public.convention_people enable row level security;
alter table public.shirt_inventory enable row level security;
alter table public.shirt_deliveries enable row level security;
alter table public.lunch_groups enable row level security;
alter table public.lunch_group_operations enable row level security;
alter table public.prizes enable row level security;
alter table public.prize_draws enable row level security;

-- Limpa políticas anteriores dessas tabelas para não deixar permissões antigas ativas.
do $$
declare pol record;
begin
  for pol in
    select schemaname, tablename, policyname
    from pg_policies
    where schemaname='public'
      and tablename = any(array['convention_people','shirt_inventory','shirt_deliveries','lunch_groups','lunch_group_operations','prizes','prize_draws'])
  loop
    execute format('drop policy %I on %I.%I', pol.policyname, pol.schemaname, pol.tablename);
  end loop;
end $$;

do $$
declare t text;
begin
  foreach t in array array['convention_people','shirt_inventory','shirt_deliveries','lunch_groups','lunch_group_operations','prizes','prize_draws'] loop
    execute format('create policy "public select" on public.%I for select to anon, authenticated using (true)', t);
    execute format('create policy "public insert" on public.%I for insert to anon, authenticated with check (true)', t);
    execute format('create policy "public update" on public.%I for update to anon, authenticated using (true) with check (true)', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant select, insert, update on public.%I to anon, authenticated', t);
  end loop;
end $$;
grant usage on schema public to anon, authenticated;

-- Importação: atualiza registros pelo nome sem apagar presença/entregas.
create or replace function public.import_convention_people(people_rows jsonb)
returns integer language plpgsql security definer set search_path=public,pg_temp as $$
declare item jsonb; n text; op text; st text; sz text; changed integer := 0; existing_id uuid;
begin
  if jsonb_typeof(people_rows) <> 'array' then raise exception 'Formato de importação inválido.'; end if;
  for item in select value from jsonb_array_elements(people_rows) loop
    n := trim(coalesce(item->>'name',''));
    if n = '' then continue; end if;
    op := nullif(trim(coalesce(item->>'operation','')),'');
    st := case when coalesce(item->>'size_status','')='waiting' or nullif(item->>'shirt_size','') is null then 'waiting' else 'defined' end;
    sz := case when st='waiting' then null else upper(trim(item->>'shirt_size')) end;
    select id into existing_id from convention_people where lower(name)=lower(n) limit 1;
    if existing_id is null then
      insert into convention_people(name,operation,size_status,shirt_size) values(n,op,st,sz);
    else
      update convention_people set name=n, operation=op, size_status=st, shirt_size=sz, updated_at=now() where id=existing_id;
    end if;
    changed := changed + 1;
  end loop;
  return changed;
end $$;

-- Horário do servidor do banco; 09:05:59 ainda está dentro da tolerância.
create or replace function public.register_checkin(person_id uuid)
returns public.convention_people language plpgsql security definer set search_path=public,pg_temp as $$
declare result public.convention_people; local_time time;
begin
  local_time := (now() at time zone 'America/Fortaleza')::time;
  update convention_people set checked_in_at=now(), is_on_time=(local_time <= time '09:05:59'), updated_at=now() where id=person_id returning * into result;
  if result.id is null then raise exception 'Colaborador não encontrado.'; end if;
  return result;
end $$;

create or replace function public.undo_checkin(person_id uuid)
returns public.convention_people language plpgsql security definer set search_path=public,pg_temp as $$
declare result public.convention_people;
begin
  update convention_people set checked_in_at=null, is_on_time=null, updated_at=now() where id=person_id returning * into result;
  if result.id is null then raise exception 'Colaborador não encontrado.'; end if;
  return result;
end $$;

-- Entrega de camisa em transação, evitando saldo negativo.
create or replace function public.deliver_shirt(person_id uuid)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare p convention_people; inv shirt_inventory; delivery_id uuid;
begin
  select * into p from convention_people where id=person_id for update;
  if p.id is null then raise exception 'Colaborador não encontrado.'; end if;
  if p.size_status <> 'defined' or p.shirt_size is null then raise exception 'Colaborador aguardando camisa.'; end if;
  if p.shirt_delivered then raise exception 'Camisa já registrada como entregue.'; end if;
  select * into inv from shirt_inventory where operation=p.operation and size=p.shirt_size for update;
  if inv.id is null then raise exception 'Não há estoque cadastrado para esta operação e tamanho.'; end if;
  if inv.quantity < 1 then raise exception 'Estoque insuficiente para este tamanho.'; end if;
  update shirt_inventory set quantity=quantity-1,updated_at=now() where id=inv.id;
  insert into shirt_deliveries(person_id,operation,size) values(p.id,p.operation,p.shirt_size) returning id into delivery_id;
  update convention_people set shirt_delivered=true,updated_at=now() where id=p.id;
  return delivery_id;
end $$;

create or replace function public.undo_shirt_delivery(delivery_id uuid)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare d shirt_deliveries;
begin
  select * into d from shirt_deliveries where id=delivery_id for update;
  if d.id is null then raise exception 'Entrega não encontrada.'; end if;
  if d.reversed_at is not null then raise exception 'Esta entrega já foi estornada.'; end if;
  update shirt_inventory set quantity=quantity+1,updated_at=now() where operation=d.operation and size=d.size;
  update shirt_deliveries set reversed_at=now() where id=d.id;
  update convention_people set shirt_delivered=false,updated_at=now() where id=d.person_id;
end $$;

-- SECURITY DEFINER: funções necessárias ao fluxo público, sem função de exclusão.
revoke all on function public.import_convention_people(jsonb) from public, anon, authenticated;
revoke all on function public.register_checkin(uuid) from public, anon, authenticated;
revoke all on function public.undo_checkin(uuid) from public, anon, authenticated;
revoke all on function public.deliver_shirt(uuid) from public, anon, authenticated;
revoke all on function public.undo_shirt_delivery(uuid) from public, anon, authenticated;
grant execute on function public.import_convention_people(jsonb) to anon, authenticated;
grant execute on function public.register_checkin(uuid) to anon, authenticated;
grant execute on function public.undo_checkin(uuid) to anon, authenticated;
grant execute on function public.deliver_shirt(uuid) to anon, authenticated;
grant execute on function public.undo_shirt_delivery(uuid) to anon, authenticated;

-- Realtime para os módulos ativos.
do $$ begin alter publication supabase_realtime add table public.convention_people;
exception when duplicate_object then null; when undefined_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.shirt_inventory;
exception when duplicate_object then null; when undefined_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.shirt_deliveries;
exception when duplicate_object then null; when undefined_object then null; end $$;

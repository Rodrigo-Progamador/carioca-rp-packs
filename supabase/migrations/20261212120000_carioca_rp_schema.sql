-- ============================================================
-- Carioca RP — esquema inicial do banco (Supabase / Postgres)
-- ============================================================
-- Como usar: Supabase > SQL Editor > New query > colar tudo > Run.
-- Pode rodar de novo sem apagar dados (tudo é "if not exists" /
-- "create or replace" / políticas recriadas).
--
-- Segurança:
-- * RLS ligado em TODAS as tabelas públicas.
-- * Cada jogador só lê/edita os PRÓPRIOS dados (auth.uid()).
-- * Nenhuma política para "anon": sem login, não lê nem escreve nada.
-- * Senha NÃO fica nestas tabelas: quem cuida é o Supabase Auth.
-- ============================================================

create extension if not exists pgcrypto;

-- ------------------------------------------------------------
-- 1) profiles: 1 linha por conta (ligada ao auth.users)
-- ------------------------------------------------------------
create table if not exists public.profiles (
    id uuid primary key references auth.users (id) on delete cascade,
    username text unique
        check (username is null or char_length(username) between 3 and 24),
    display_name text
        check (display_name is null or char_length(display_name) <= 40),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

-- ------------------------------------------------------------
-- 2) characters: personagens do jogador (dinheiro/nível/posição)
-- ------------------------------------------------------------
create table if not exists public.characters (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null references public.profiles (id) on delete cascade,
    name text not null check (char_length(name) between 2 and 30),
    skin text not null default 'padrao' check (char_length(skin) <= 40),
    level integer not null default 1 check (level between 1 and 999),
    xp bigint not null default 0 check (xp >= 0),
    money bigint not null default 500 check (money >= 0),
    bank_money bigint not null default 0 check (bank_money >= 0),
    pos_x double precision not null default 0,
    pos_y double precision not null default 0,
    pos_z double precision not null default 0,
    last_area text not null default 'orla' check (char_length(last_area) <= 40),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),
    unique (user_id, name)
);

create index if not exists characters_user_id_idx
    on public.characters (user_id);

-- ------------------------------------------------------------
-- 3) inventory_items: itens de cada personagem
-- ------------------------------------------------------------
create table if not exists public.inventory_items (
    id uuid primary key default gen_random_uuid(),
    character_id uuid not null references public.characters (id) on delete cascade,
    item_id text not null check (char_length(item_id) between 1 and 60),
    quantity integer not null default 1 check (quantity between 1 and 9999),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),
    unique (character_id, item_id)
);

create index if not exists inventory_items_character_id_idx
    on public.inventory_items (character_id);

-- ------------------------------------------------------------
-- 4) vehicles: veículos de cada personagem
-- ------------------------------------------------------------
create table if not exists public.vehicles (
    id uuid primary key default gen_random_uuid(),
    character_id uuid not null references public.characters (id) on delete cascade,
    model text not null check (char_length(model) between 1 and 60),
    color text not null default 'branco' check (char_length(color) <= 30),
    plate text check (plate is null or char_length(plate) <= 10),
    pos_x double precision not null default 0,
    pos_y double precision not null default 0,
    pos_z double precision not null default 0,
    health integer not null default 100 check (health between 0 and 100),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index if not exists vehicles_character_id_idx
    on public.vehicles (character_id);

-- ------------------------------------------------------------
-- 5) transactions: registro de ganhos/gastos (auditoria)
-- ------------------------------------------------------------
create table if not exists public.transactions (
    id uuid primary key default gen_random_uuid(),
    character_id uuid not null references public.characters (id) on delete cascade,
    kind text not null check (kind in ('ganho', 'gasto', 'deposito', 'saque', 'premio')),
    amount bigint not null check (amount > 0),
    reason text check (reason is null or char_length(reason) <= 120),
    created_at timestamptz not null default now()
);

create index if not exists transactions_character_id_idx
    on public.transactions (character_id, created_at desc);

-- ------------------------------------------------------------
-- updated_at automático
-- ------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
    new.updated_at = now();
    return new;
end;
$$;

drop trigger if exists profiles_set_updated_at on public.profiles;
create trigger profiles_set_updated_at
    before update on public.profiles
    for each row execute function public.set_updated_at();

drop trigger if exists characters_set_updated_at on public.characters;
create trigger characters_set_updated_at
    before update on public.characters
    for each row execute function public.set_updated_at();

drop trigger if exists inventory_items_set_updated_at on public.inventory_items;
create trigger inventory_items_set_updated_at
    before update on public.inventory_items
    for each row execute function public.set_updated_at();

drop trigger if exists vehicles_set_updated_at on public.vehicles;
create trigger vehicles_set_updated_at
    before update on public.vehicles
    for each row execute function public.set_updated_at();

-- ------------------------------------------------------------
-- Criar profile automaticamente ao cadastrar no Supabase Auth
-- (apelido vem do metadata "username"/"display_name", se enviado)
-- ------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    insert into public.profiles (id, username, display_name)
    values (
        new.id,
        nullif(left(new.raw_user_meta_data ->> 'username', 24), ''),
        nullif(left(new.raw_user_meta_data ->> 'display_name', 40), '')
    )
    on conflict (id) do nothing;
    return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
    after insert on auth.users
    for each row execute function public.handle_new_user();

-- ============================================================
-- RLS: ligado em tudo + políticas só do dono (authenticated)
-- ============================================================
alter table public.profiles enable row level security;
alter table public.characters enable row level security;
alter table public.inventory_items enable row level security;
alter table public.vehicles enable row level security;
alter table public.transactions enable row level security;

-- profiles: só o próprio
drop policy if exists "profiles_select_own" on public.profiles;
create policy "profiles_select_own" on public.profiles
    for select to authenticated
    using (auth.uid() = id);

drop policy if exists "profiles_insert_own" on public.profiles;
create policy "profiles_insert_own" on public.profiles
    for insert to authenticated
    with check (auth.uid() = id);

drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own" on public.profiles
    for update to authenticated
    using (auth.uid() = id)
    with check (auth.uid() = id);
-- Sem policy de delete: apagar conta é pelo Supabase Auth (cascade limpa).

-- characters: só os próprios
drop policy if exists "characters_select_own" on public.characters;
create policy "characters_select_own" on public.characters
    for select to authenticated
    using (auth.uid() = user_id);

drop policy if exists "characters_insert_own" on public.characters;
create policy "characters_insert_own" on public.characters
    for insert to authenticated
    with check (auth.uid() = user_id);

drop policy if exists "characters_update_own" on public.characters;
create policy "characters_update_own" on public.characters
    for update to authenticated
    using (auth.uid() = user_id)
    with check (auth.uid() = user_id);

drop policy if exists "characters_delete_own" on public.characters;
create policy "characters_delete_own" on public.characters
    for delete to authenticated
    using (auth.uid() = user_id);

-- inventory_items: só dos próprios personagens
drop policy if exists "inventory_select_own" on public.inventory_items;
create policy "inventory_select_own" on public.inventory_items
    for select to authenticated
    using (exists (
        select 1 from public.characters c
        where c.id = inventory_items.character_id
          and c.user_id = auth.uid()
    ));

drop policy if exists "inventory_insert_own" on public.inventory_items;
create policy "inventory_insert_own" on public.inventory_items
    for insert to authenticated
    with check (exists (
        select 1 from public.characters c
        where c.id = inventory_items.character_id
          and c.user_id = auth.uid()
    ));

drop policy if exists "inventory_update_own" on public.inventory_items;
create policy "inventory_update_own" on public.inventory_items
    for update to authenticated
    using (exists (
        select 1 from public.characters c
        where c.id = inventory_items.character_id
          and c.user_id = auth.uid()
    ))
    with check (exists (
        select 1 from public.characters c
        where c.id = inventory_items.character_id
          and c.user_id = auth.uid()
    ));

drop policy if exists "inventory_delete_own" on public.inventory_items;
create policy "inventory_delete_own" on public.inventory_items
    for delete to authenticated
    using (exists (
        select 1 from public.characters c
        where c.id = inventory_items.character_id
          and c.user_id = auth.uid()
    ));

-- vehicles: só dos próprios personagens
drop policy if exists "vehicles_select_own" on public.vehicles;
create policy "vehicles_select_own" on public.vehicles
    for select to authenticated
    using (exists (
        select 1 from public.characters c
        where c.id = vehicles.character_id
          and c.user_id = auth.uid()
    ));

drop policy if exists "vehicles_insert_own" on public.vehicles;
create policy "vehicles_insert_own" on public.vehicles
    for insert to authenticated
    with check (exists (
        select 1 from public.characters c
        where c.id = vehicles.character_id
          and c.user_id = auth.uid()
    ));

drop policy if exists "vehicles_update_own" on public.vehicles;
create policy "vehicles_update_own" on public.vehicles
    for update to authenticated
    using (exists (
        select 1 from public.characters c
        where c.id = vehicles.character_id
          and c.user_id = auth.uid()
    ))
    with check (exists (
        select 1 from public.characters c
        where c.id = vehicles.character_id
          and c.user_id = auth.uid()
    ));

drop policy if exists "vehicles_delete_own" on public.vehicles;
create policy "vehicles_delete_own" on public.vehicles
    for delete to authenticated
    using (exists (
        select 1 from public.characters c
        where c.id = vehicles.character_id
          and c.user_id = auth.uid()
    ));

-- transactions: jogador lê e registra as próprias; NÃO edita nem apaga
drop policy if exists "transactions_select_own" on public.transactions;
create policy "transactions_select_own" on public.transactions
    for select to authenticated
    using (exists (
        select 1 from public.characters c
        where c.id = transactions.character_id
          and c.user_id = auth.uid()
    ));

drop policy if exists "transactions_insert_own" on public.transactions;
create policy "transactions_insert_own" on public.transactions
    for insert to authenticated
    with check (exists (
        select 1 from public.characters c
        where c.id = transactions.character_id
          and c.user_id = auth.uid()
    ));
-- Sem update/delete em transactions de propósito (histórico não se apaga).

-- Conferência rápida (aparece no resultado do Run):
select c.relname as tabela, c.relrowsecurity as rls_ligado
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relkind = 'r'
  and c.relname in ('profiles', 'characters', 'inventory_items', 'vehicles', 'transactions')
order by c.relname;

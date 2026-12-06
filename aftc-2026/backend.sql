-- AFTC 2026 / Supabase. Execute no SQL Editor do projeto.
-- Não insira a senha real neste arquivo público.
begin;
create schema if not exists aftc_private;
revoke all on schema aftc_private from public, anon, authenticated;
create extension if not exists pgcrypto with schema extensions;
create table if not exists aftc_private.ballots (
  device_id uuid primary key,
  answers jsonb not null,
  created_at timestamptz not null default now()
);
create table if not exists aftc_private.settings (
  id boolean primary key default true check (id),
  password_hash text not null,
  voting_open boolean not null default false
);
alter table aftc_private.ballots enable row level security;
alter table aftc_private.settings enable row level security;
revoke all on all tables in schema aftc_private from public, anon, authenticated;
create or replace function public.aftc_2026_vote(p_device uuid, p_answers jsonb)
returns text language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from aftc_private.settings where id and voting_open) then
    raise exception 'Votação encerrada ou ainda não aberta.';
  end if;
  if p_device is null or p_answers is null or jsonb_typeof(p_answers) <> 'object' then
    raise exception 'Cédula inválida.';
  end if;
  if (select count(*) from jsonb_object_keys(p_answers)) <> 5
    or not coalesce(p_answers->>'melhor_jogador' in ('Duda','Daniel','Gabriel','Gessé','Caçapava'),false)
    or not coalesce(p_answers->>'melhor_goleiro' in ('João','Pastel','Dudu','Michel','Dionata'),false)
    or not coalesce(p_answers->>'bola_murcha' in ('Ávila','Admar','Edu','Rodrigo','Nando'),false)
    or not coalesce(p_answers->>'maior_chorao' in ('Daniel','Adriano','Gessé','Odacir','Portinho'),false)
    or not coalesce(p_answers->>'churrasco' in ('Gessé','Pablo'),false) then
    raise exception 'Cédula inválida.';
  end if;
  insert into aftc_private.ballots(device_id,answers) values(p_device,p_answers)
  on conflict(device_id) do nothing;
  if found then return 'accepted'; end if;
  return 'already_recorded';
end;
$$;
create or replace function public.aftc_2026_results(p_password text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare result jsonb;
begin
  if p_password is null or length(p_password)>100 or not exists (
    select 1 from aftc_private.settings where id
    and password_hash=extensions.crypt(p_password,password_hash)
  ) then raise exception 'Senha incorreta.'; end if;
  select jsonb_build_object(
    'total',(select count(*) from aftc_private.ballots),
    'counts',coalesce((
      select jsonb_object_agg(category, totals) from (
        select category,jsonb_object_agg(candidate, n) as totals from (
          select a.key as category,a.value as candidate,count(*) as n
          from aftc_private.ballots b cross join lateral jsonb_each_text(b.answers) a
          group by a.key,a.value
        ) c group by category
      ) t
    ),'{}'::jsonb)
  ) into result;
  return result;
end;
$$;
revoke all on function public.aftc_2026_vote(uuid,jsonb) from public, anon, authenticated;
revoke all on function public.aftc_2026_results(text) from public, anon, authenticated;
grant execute on function public.aftc_2026_vote(uuid,jsonb) to anon, authenticated;
grant execute on function public.aftc_2026_results(text) to anon, authenticated;
commit;
-- Após instalar, execute separadamente no SQL Editor com uma senha forte privada:
-- insert into aftc_private.settings(id,password_hash,voting_open)
-- values(true,extensions.crypt('SUBSTITUA_POR_SENHA_PRIVADA',extensions.gen_salt('bf',12)),true)
-- on conflict(id) do update set password_hash=excluded.password_hash,voting_open=excluded.voting_open;
-- Para encerrar: update aftc_private.settings set voting_open=false where id;
-- Não publique chaves secretas, senha ou service_role no GitHub.

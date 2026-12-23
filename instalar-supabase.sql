-- Maurício & Cia. Instalação inicial no SQL Editor de um projeto novo.
-- Substitua COLE_O_UUID_DO_ADMIN pelo valor User UID em Authentication > Users.
-- Execute este arquivo inteiro uma vez. Qualquer erro cancela a instalação.
begin;

create schema mauricio_privado;
revoke all on schema mauricio_privado from public, anon, authenticated;
grant usage on schema mauricio_privado to authenticated;
create extension if not exists btree_gist with schema extensions;
set local search_path = public, extensions, pg_catalog;

-- Somente o dono do banco gerencia esta lista. Metadados do perfil não dão acesso.
create table mauricio_privado.administradores (
  usuario_id uuid primary key references auth.users(id) on delete cascade
);
alter table mauricio_privado.administradores enable row level security;
revoke all on mauricio_privado.administradores from public, anon, authenticated;
do $$
declare
  uid_administrador text := 'COLE_O_UUID_DO_ADMIN';
  conta uuid;
begin
  if uid_administrador = 'COLE_O_UUID_DO_ADMIN' then
    raise exception 'Substitua o valor de uid_administrador pelo User UID da conta em Authentication.';
  end if;
  conta := uid_administrador::uuid;
  if not exists (select 1 from auth.users where id = conta and email_confirmed_at is not null) then
    raise exception 'Confira o User UID e confirme o e-mail da conta na seção Authentication.';
  end if;
  insert into mauricio_privado.administradores (usuario_id) values (conta);
end;
$$;

create function mauricio_privado.eh_administrador()
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from auth.users u
    join mauricio_privado.administradores a on a.usuario_id = u.id
    where u.id = auth.uid() and u.email_confirmed_at is not null
  );
$$;

create function public.eh_administrador()
returns boolean language sql stable security invoker set search_path = ''
as $$ select mauricio_privado.eh_administrador(); $$;

create table public.perfis (
  id uuid primary key references auth.users(id) on delete cascade,
  nome text not null check (btrim(nome) <> ''),
  telefone text,
  data_nascimento date
);
create table public.profissionais (
  id uuid primary key default gen_random_uuid(),
  nome text not null check (btrim(nome) <> ''),
  especialidade text,
  ativo boolean not null default true
);
create table public.servicos (
  id uuid primary key default gen_random_uuid(),
  nome text not null check (btrim(nome) <> ''),
  categoria text not null check (btrim(categoria) <> ''),
  descricao text,
  preco_centavos integer not null check (preco_centavos >= 0),
  duracao_minutos integer not null check (duracao_minutos between 1 and 600),
  ativo boolean not null default true
);
create unique index servicos_nome on public.servicos (lower(btrim(nome)));

create type public.situacao_agendamento as enum ('pendente','confirmado','concluido','cancelado');
create table public.agendamentos (
  id uuid primary key default gen_random_uuid(),
  cliente_id uuid references auth.users(id) on delete set null,
  nome_cliente text not null check (btrim(nome_cliente) <> ''),
  profissional_id uuid not null references public.profissionais(id),
  inicio timestamptz not null,
  fim timestamptz not null check (fim > inicio),
  total_centavos bigint not null check (total_centavos between 0 and 9007199254740991),
  observacoes text check (length(observacoes) <= 1000),
  situacao public.situacao_agendamento not null,
  motivo_cancelamento text,
  cancelado_em timestamptz,
  cancelado_por_tipo text check (cancelado_por_tipo in ('cliente','administrador')),
  criado_em timestamptz not null default now(),
  -- A restrição vale também para transações simultâneas e permite horários consecutivos.
  constraint sem_sobreposicao exclude using gist
    (profissional_id with =, tstzrange(inicio, fim, '[)') with &&)
    where (situacao <> 'cancelado')
);
create index reservas_cliente on public.agendamentos (cliente_id, inicio);
create index reservas_profissional on public.agendamentos (profissional_id, inicio);
create table public.agendamento_servicos (
  agendamento_id uuid not null references public.agendamentos(id) on delete cascade,
  numero_item smallint not null,
  servico_id uuid references public.servicos(id) on delete set null,
  nome_servico text not null,
  preco_centavos integer not null,
  duracao_minutos integer not null,
  primary key (agendamento_id, numero_item)
);
create index itens_servico on public.agendamento_servicos (servico_id);

create table public.albuns (
  id uuid primary key default gen_random_uuid(),
  nome text not null check (btrim(nome) <> '')
);
create table public.album_de_fotos (
  id uuid primary key default gen_random_uuid(),
  caminho_arquivo text not null unique,
  id_do_album uuid not null references public.albuns(id) on delete cascade,
  capa boolean not null default false,
  criado_em timestamptz not null default now()
);
create index fotos_do_album on public.album_de_fotos (id_do_album);
create unique index capa_unica on public.album_de_fotos (id_do_album) where capa;

-- O navegador pode consultar a vitrine. Reservas e itens são gravados só pelas funções.
alter table public.perfis enable row level security;
alter table public.profissionais enable row level security;
alter table public.servicos enable row level security;
alter table public.agendamentos enable row level security;
alter table public.agendamento_servicos enable row level security;
alter table public.albuns enable row level security;
alter table public.album_de_fotos enable row level security;
revoke all on public.perfis, public.profissionais, public.servicos, public.agendamentos,
  public.agendamento_servicos, public.albuns, public.album_de_fotos from public, anon, authenticated;
grant usage on schema public to anon, authenticated;
grant select on public.profissionais, public.servicos, public.albuns, public.album_de_fotos to anon, authenticated;
grant select, insert, update on public.perfis to authenticated;
grant insert, update on public.profissionais, public.servicos, public.albuns to authenticated;
grant delete on public.servicos, public.albuns to authenticated;
grant select on public.agendamentos, public.agendamento_servicos to authenticated;

create policy meu_perfil on public.perfis for all to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy profissionais_ativos on public.profissionais for select to anon, authenticated using (ativo);
create policy servicos_ativos on public.servicos for select to anon, authenticated using (ativo);
create policy albuns_publicos on public.albuns for select to anon, authenticated using (true);
create policy fotos_publicas on public.album_de_fotos for select to anon, authenticated using (true);
create policy equipe_admin on public.profissionais for all to authenticated
  using ((select public.eh_administrador())) with check ((select public.eh_administrador()));
create policy catalogo_admin on public.servicos for all to authenticated
  using ((select public.eh_administrador())) with check ((select public.eh_administrador()));
create policy albuns_admin on public.albuns for all to authenticated
  using ((select public.eh_administrador())) with check ((select public.eh_administrador()));
create policy reservas_visiveis on public.agendamentos for select to authenticated
  using (cliente_id = (select auth.uid()) or (select public.eh_administrador()));
create policy itens_visiveis on public.agendamento_servicos for select to authenticated
  using (exists (select 1 from public.agendamentos a where a.id = agendamento_id));

-- Leitura das fotos públicas por URL. Só a administração envia, lista ou exclui arquivos.
insert into storage.buckets (id, name, public, allowed_mime_types)
values ('galeria-estudio', 'galeria-estudio', true, array['image/webp', 'image/png', 'image/jpeg']);
create policy mauricio_ler_arquivos on storage.objects for select to authenticated
  using (bucket_id = 'galeria-estudio' and (select public.eh_administrador()));
create policy mauricio_enviar_arquivos on storage.objects for insert to authenticated
  with check (bucket_id = 'galeria-estudio' and (select public.eh_administrador())
    and name ~ '^[0-9a-f-]+/[0-9a-f-]+[.](webp|png|jpg)$'
    and exists (select 1 from public.albuns a where a.id::text = split_part(name, '/', 1)));
create policy mauricio_excluir_arquivos on storage.objects for delete to authenticated
  using (bucket_id = 'galeria-estudio' and (select public.eh_administrador()));

-- 0..6 = domingo a sábado, pausas = pausas diárias, AAAA-MM-DD = exceção.
-- Cada período é [início, fim) em minutos após a meia-noite de São Paulo.
create table public.horarios_estudio (
  id smallint primary key default 1 check (id = 1),
  revisao integer not null default 0 check (revisao >= 0),
  regras jsonb not null default '{}'::jsonb check (jsonb_typeof(regras) = 'object')
);
insert into public.horarios_estudio default values;

alter table public.horarios_estudio enable row level security;
revoke all on public.horarios_estudio from public, anon, authenticated;
grant select on public.horarios_estudio to anon, authenticated;
grant update (regras, revisao) on public.horarios_estudio to authenticated;
create policy ler_horarios on public.horarios_estudio
  for select to anon, authenticated using (true);
create policy editar_horarios on public.horarios_estudio
  for update to authenticated
  using ((select public.eh_administrador()))
  with check ((select public.eh_administrador()));

create function mauricio_privado.validar_horarios()
returns trigger language plpgsql set search_path = ''
as $$
declare
  chave text;
  periodos jsonb;
  par jsonb;
  primeiro_minuto integer;
  ultimo_minuto integer;
begin
  if new.revisao is distinct from old.revisao + 1 then
    raise exception 'A agenda mudou. Atualize a página e tente novamente.';
  end if;
  for chave, periodos in select * from jsonb_each(new.regras) loop
    if chave ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
      perform chave::date; -- recusa também datas inexistentes
    elsif chave <> 'pausas' and chave !~ '^[0-6]$' then
      raise exception 'Identificador de horário inválido.';
    end if;
    if jsonb_typeof(periodos) <> 'array' then
      raise exception 'Informe uma lista de períodos.';
    end if;
    ultimo_minuto := 0;
    for par in select value from jsonb_array_elements(periodos) loop
      if jsonb_typeof(par) <> 'array' or jsonb_array_length(par) <> 2
        or jsonb_typeof(par -> 0) <> 'number' or jsonb_typeof(par -> 1) <> 'number' then
        raise exception 'Cada período precisa de início e fim em minutos.';
      end if;
      primeiro_minuto := (par ->> 0)::integer;
      if primeiro_minuto < ultimo_minuto or primeiro_minuto % 15 <> 0 then
        raise exception 'Confira a ordem dos períodos e os inícios a cada 15 minutos.';
      end if;
      ultimo_minuto := (par ->> 1)::integer;
      if ultimo_minuto <= primeiro_minuto or ultimo_minuto > 1439 then
        raise exception 'Confira o horário de término do período.';
      end if;
    end loop;
  end loop;
  return new;
end;
$$;

create trigger validar_horarios before update on public.horarios_estudio
  for each row execute function mauricio_privado.validar_horarios();

-- Feriados nacionais, estaduais e municipais da cidade de São Paulo.
-- A Páscoa gregoriana (Meeus/Jones/Butcher) determina os dois feriados móveis.
create function mauricio_privado.feriado(dia date)
returns boolean language plpgsql immutable strict set search_path = ''
as $$
declare
  y integer := extract(year from dia)::integer;
  a integer := y % 19;
  b integer := y / 100;
  c integer := y % 100;
  f integer := (b + 8) / 25;
  g integer := (b - f + 1) / 3;
  h integer := (19 * a + b - b / 4 - g + 15) % 30;
  l integer := (32 + 2 * (b % 4) + 2 * (c / 4) - h - c % 4) % 7;
  m integer := (a + 11 * h + 22 * l) / 451;
  n integer := h + l - 7 * m + 114;
  pascoa date := make_date(y, n / 31, n % 31 + 1);
begin
  return dia in (pascoa - 2, pascoa + 60)
    or extract(month from dia) * 100 + extract(day from dia)
       in (101, 125, 421, 501, 709, 907, 1012, 1102, 1115, 1120, 1225);
end;
$$;

-- range_agg une períodos contíguos. A lista vazia representa um dia fechado.
create function mauricio_privado.periodos(periodos jsonb)
returns int4multirange language sql immutable strict set search_path = ''
as $$
  select coalesce(range_agg(int4range((value ->> 0)::integer, (value ->> 1)::integer)),
                  '{}'::int4multirange)
  from jsonb_array_elements(periodos)
$$;

create function mauricio_privado.validar_reserva()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  regras_salvas jsonb;
  inicio_local timestamp := new.inicio at time zone 'America/Sao_Paulo';
  fim_local timestamp := new.fim at time zone 'America/Sao_Paulo';
  chave_data text := to_char(inicio_local, 'YYYY-MM-DD');
  dia_semana integer := extract(dow from inicio_local)::integer;
  livres int4multirange;
  intervalo int4range;
begin
  -- Mudanças na agenda não cancelam ou impedem concluir reservas existentes.
  if new.situacao = 'cancelado' then return new; end if;
  if tg_op = 'UPDATE' and old.situacao <> 'cancelado'
    and (old.inicio, old.fim, old.profissional_id)
      is not distinct from (new.inicio, new.fim, new.profissional_id) then
    return new;
  end if;
  if inicio_local is null or fim_local is null or inicio_local >= fim_local
    or inicio_local::date <> fim_local::date
    or extract(minute from inicio_local)::integer % 15 <> 0
    or extract(second from inicio_local) <> 0 or extract(second from fim_local) <> 0 then
    raise exception 'Confira os horários de início e término do atendimento.';
  end if;
  intervalo := int4range((extract(epoch from inicio_local::time) / 60)::integer,
                    (extract(epoch from fim_local::time) / 60)::integer);

  -- Serializa com edições da agenda até o fim da transação da reserva.
  select regras into strict regras_salvas from public.horarios_estudio where id = 1 for share;
  if regras_salvas ? chave_data then
    livres := mauricio_privado.periodos(regras_salvas -> chave_data);
  elsif mauricio_privado.feriado(inicio_local::date) then
    livres := '{}'::int4multirange;
  else
    livres := mauricio_privado.periodos(coalesce(regras_salvas -> dia_semana::text,
      case
        when dia_semana = 6 then '[[480,1080]]'::jsonb when dia_semana between 2 and 5 then '[[600,1140]]'::jsonb
        else '[]'::jsonb
      end))
      - mauricio_privado.periodos(coalesce(regras_salvas -> 'pausas', '[]'::jsonb));
  end if;
  if not (livres @> intervalo) then
    raise exception 'Este horário não está disponível na agenda do salão.';
  end if;
  return new;
end;
$$;

revoke execute on function mauricio_privado.validar_reserva(), mauricio_privado.validar_horarios(),
  mauricio_privado.periodos(jsonb), mauricio_privado.feriado(date) from public, anon, authenticated;

-- AFTER considera o horário de término já calculado pelas regras da reserva.
create trigger validar_reserva after insert or update on public.agendamentos
  for each row execute function mauricio_privado.validar_reserva();

-- O banco calcula duração, preço e cópias dos serviços no momento da reserva.
create function mauricio_privado.gravar_agendamento(
  p_id uuid, p_profissional_id uuid, p_inicio timestamptz, p_nome_cliente text,
  p_cliente_id uuid, p_observacoes text, p_servicos uuid[]
) returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  administrador boolean := mauricio_privado.eh_administrador();
  anterior public.agendamentos%rowtype;
  reserva uuid;
  total bigint;
  termino timestamptz;
  quantidade integer;
  mudou_horario boolean;
begin
  if auth.uid() is null then raise insufficient_privilege; end if;
  if p_id is not null then
    if not administrador then raise insufficient_privilege; end if;
    select * into anterior from public.agendamentos
      where id = p_id and situacao in ('pendente','confirmado') for update;
    if not found then raise exception 'Este agendamento não pode mais ser editado.'; end if;
  end if;

  if not administrador then
    if p_cliente_id is not null or p_nome_cliente is not null then raise insufficient_privilege; end if;
    p_cliente_id := auth.uid();
    select nome into p_nome_cliente from public.perfis where id = p_cliente_id;
    if (p_inicio at time zone 'America/Sao_Paulo')::date >
       (now() at time zone 'America/Sao_Paulo')::date + 30 then
      raise exception 'Escolha uma data nos próximos 30 dias.';
    end if;
  elsif p_cliente_id is not null and not exists (
    select 1 from public.perfis where id = p_cliente_id
  ) then
    raise exception 'Perfil de cliente não encontrado.';
  end if;
  if nullif(btrim(p_nome_cliente), '') is null then raise exception 'Informe o nome do cliente.'; end if;

  if p_servicos is null and p_id is not null then
    total := anterior.total_centavos;
    termino := p_inicio + (anterior.fim - anterior.inicio);
  else
    if coalesce(cardinality(p_servicos), 0) = 0 then raise exception 'Escolha pelo menos um serviço.'; end if;
    select count(*), sum(s.preco_centavos), p_inicio + sum(s.duracao_minutos) * interval '1 minute'
      into quantidade, total, termino
      from (select preco_centavos, duracao_minutos from public.servicos
            where id = any(p_servicos) and ativo order by id for share) s;
    if quantidade <> cardinality(p_servicos) then raise exception 'Serviço indisponível ou repetido.'; end if;
  end if;

  mudou_horario := p_id is null or (p_profissional_id, p_inicio, termino)
    is distinct from (anterior.profissional_id, anterior.inicio, anterior.fim);
  if mudou_horario then
    if p_inicio is null or not isfinite(p_inicio) or p_inicio <= now() then
      raise exception 'Escolha um horário futuro.';
    end if;
    perform 1 from public.profissionais where id = p_profissional_id and ativo for share;
    if not found then raise exception 'Profissional indisponível.'; end if;
  end if;

  if p_id is null then
    insert into public.agendamentos (profissional_id, inicio, fim, cliente_id, nome_cliente,
      observacoes, total_centavos, situacao)
    values (p_profissional_id, p_inicio, termino, p_cliente_id, btrim(p_nome_cliente),
      nullif(btrim(p_observacoes), ''), total,
      (case when administrador then 'confirmado' else 'pendente' end)::public.situacao_agendamento)
    returning id into reserva;
  else
    update public.agendamentos set profissional_id = p_profissional_id, inicio = p_inicio,
      fim = termino, cliente_id = p_cliente_id, nome_cliente = btrim(p_nome_cliente),
      observacoes = nullif(btrim(p_observacoes), ''), total_centavos = total
    where id = p_id returning id into reserva;
    if p_servicos is not null then
      delete from public.agendamento_servicos where agendamento_id = reserva;
    end if;
  end if;
  if p_servicos is not null then
    insert into public.agendamento_servicos (agendamento_id, numero_item, servico_id,
      nome_servico, preco_centavos, duracao_minutos)
    select reserva, item.ordem, s.id, s.nome, s.preco_centavos, s.duracao_minutos
    from unnest(p_servicos) with ordinality as item(id, ordem)
    join public.servicos s on s.id = item.id;
  end if;
  return reserva;
end;
$$;

create function public.criar_agendamento(
  p_profissional_id uuid, p_inicio timestamptz, p_servicos uuid[], p_observacoes text default '',
  p_cliente_id uuid default null, p_nome_cliente text default null
) returns uuid language sql security invoker set search_path = ''
as $$
  select mauricio_privado.gravar_agendamento(null, p_profissional_id, p_inicio, p_nome_cliente,
    p_cliente_id, p_observacoes, p_servicos);
$$;

create function public.editar_agendamento(
  p_id uuid, p_profissional_id uuid, p_inicio timestamptz, p_nome_cliente text,
  p_cliente_id uuid, p_observacoes text, p_servicos uuid[]
) returns uuid language plpgsql security invoker set search_path = ''
as $$
begin
  if p_id is null or not public.eh_administrador() then raise insufficient_privilege; end if;
  return mauricio_privado.gravar_agendamento(p_id, p_profissional_id, p_inicio, p_nome_cliente,
    p_cliente_id, p_observacoes, p_servicos);
end;
$$;

-- A consulta de disponibilidade nunca retorna nomes, serviços ou dados de contato.
create function mauricio_privado.horarios_ocupados(p_profissional_id uuid, p_data date)
returns table (inicio timestamptz, fim timestamptz)
language sql stable security definer set search_path = ''
as $$
  select a.inicio, a.fim from public.agendamentos a
  where auth.uid() is not null and a.profissional_id = p_profissional_id and a.situacao <> 'cancelado'
    and p_data - (now() at time zone 'America/Sao_Paulo')::date between 0 and 30
    and a.inicio >= (p_data::timestamp at time zone 'America/Sao_Paulo')
    and a.inicio < ((p_data + 1)::timestamp at time zone 'America/Sao_Paulo')
  order by a.inicio;
$$;

create function mauricio_privado.buscar_cliente_por_email(p_email text)
returns uuid language plpgsql stable security definer set search_path = ''
as $$
begin
  if not mauricio_privado.eh_administrador() then raise insufficient_privilege; end if;
  return (select p.id from public.perfis p join auth.users u on u.id = p.id
    where lower(u.email) = lower(btrim(p_email)) and u.email_confirmed_at is not null);
end;
$$;

create function mauricio_privado.cancelar_agendamento(p_id uuid, p_motivo text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  administrador boolean := mauricio_privado.eh_administrador();
begin
  if nullif(btrim(p_motivo), '') is null then raise exception 'Informe o motivo do cancelamento.'; end if;
  update public.agendamentos set situacao = 'cancelado', motivo_cancelamento = btrim(p_motivo),
    cancelado_em = now(), cancelado_por_tipo = case when administrador then 'administrador' else 'cliente' end
  where id = p_id and situacao in ('pendente','confirmado')
    and (administrador or (cliente_id = auth.uid() and inicio > now()));
  if not found then raise exception 'Não foi possível cancelar este agendamento.'; end if;
end;
$$;

create function mauricio_privado.alterar_situacao_agendamento(p_id uuid, p_situacao public.situacao_agendamento)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if not mauricio_privado.eh_administrador() then raise insufficient_privilege; end if;
  update public.agendamentos set situacao = p_situacao where id = p_id and (
    (p_situacao = 'confirmado' and situacao = 'pendente' and inicio > now()) or
    (p_situacao = 'concluido' and situacao in ('pendente','confirmado') and inicio <= now())
  );
  if not found then raise exception 'Confira o horário e a situação atual do agendamento.'; end if;
end;
$$;

create function mauricio_privado.atualizar_fotos_album(p_album uuid, p_anteriores text[], p_fotos text[], p_capa text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  anteriores text[];
begin
  if not mauricio_privado.eh_administrador() then raise insufficient_privilege; end if;
  perform 1 from public.albuns where id = p_album for update;
  if not found then raise exception 'Álbum não encontrado.'; end if;
  select coalesce(array_agg(caminho_arquivo order by capa desc, criado_em, caminho_arquivo), '{}')
    into anteriores from public.album_de_fotos where id_do_album = p_album;
  if anteriores is distinct from p_anteriores then
    raise exception 'Este álbum mudou. Atualize a página e tente novamente.';
  end if;
  if p_fotos is null or cardinality(p_fotos) <> (
    select count(distinct o.name) from storage.objects o where o.bucket_id = 'galeria-estudio'
    and split_part(o.name, '/', 1) = p_album::text and o.name = any(p_fotos)
  ) or (cardinality(p_fotos) > 0 and (p_capa is null or not (p_capa = any(p_fotos))))
    or (cardinality(p_fotos) = 0 and p_capa is not null) then
    raise exception 'Confira as fotos e a capa do álbum.';
  end if;
  delete from public.album_de_fotos where id_do_album = p_album and not (caminho_arquivo = any(p_fotos));
  insert into public.album_de_fotos (id_do_album, caminho_arquivo)
    select p_album, caminho from unnest(p_fotos) as caminho
    on conflict (caminho_arquivo) do nothing;
  update public.album_de_fotos set capa = false where id_do_album = p_album and capa;
  update public.album_de_fotos set capa = true where id_do_album = p_album and caminho_arquivo = p_capa;
end;
$$;

create function public.horarios_ocupados(p_profissional_id uuid, p_data date)
returns table (inicio timestamptz, fim timestamptz) language sql stable security invoker set search_path = ''
as $$ select * from mauricio_privado.horarios_ocupados(p_profissional_id, p_data); $$;

create function public.buscar_cliente_por_email(p_email text)
returns uuid language sql stable security invoker set search_path = ''
as $$ select mauricio_privado.buscar_cliente_por_email(p_email); $$;

create function public.cancelar_agendamento(p_id uuid, p_motivo text)
returns void language sql security invoker set search_path = ''
as $$ select mauricio_privado.cancelar_agendamento(p_id, p_motivo); $$;

create function public.alterar_situacao_agendamento(p_id uuid, p_situacao public.situacao_agendamento)
returns void language sql security invoker set search_path = ''
as $$ select mauricio_privado.alterar_situacao_agendamento(p_id, p_situacao); $$;

create function public.atualizar_fotos_album(p_album uuid, p_anteriores text[], p_fotos text[], p_capa text)
returns void language sql security invoker set search_path = ''
as $$ select mauricio_privado.atualizar_fotos_album(p_album, p_anteriores, p_fotos, p_capa); $$;

-- Apenas sessões autenticadas podem chamar as funções do site.
revoke execute on function
  mauricio_privado.eh_administrador(),
  mauricio_privado.horarios_ocupados(uuid, date),
  mauricio_privado.buscar_cliente_por_email(text),
  mauricio_privado.cancelar_agendamento(uuid, text),
  mauricio_privado.alterar_situacao_agendamento(uuid, public.situacao_agendamento),
  mauricio_privado.atualizar_fotos_album(uuid, text[], text[], text),
  mauricio_privado.gravar_agendamento(uuid, uuid, timestamptz, text, uuid, text, uuid[]),
  public.eh_administrador(),
  public.horarios_ocupados(uuid, date),
  public.buscar_cliente_por_email(text),
  public.cancelar_agendamento(uuid, text),
  public.alterar_situacao_agendamento(uuid, public.situacao_agendamento),
  public.atualizar_fotos_album(uuid, text[], text[], text),
  public.criar_agendamento(uuid, timestamptz, uuid[], text, uuid, text),
  public.editar_agendamento(uuid, uuid, timestamptz, text, uuid, text, uuid[])
from public, anon, authenticated;
grant execute on function
  mauricio_privado.eh_administrador(),
  mauricio_privado.horarios_ocupados(uuid, date),
  mauricio_privado.buscar_cliente_por_email(text),
  mauricio_privado.cancelar_agendamento(uuid, text),
  mauricio_privado.alterar_situacao_agendamento(uuid, public.situacao_agendamento),
  mauricio_privado.atualizar_fotos_album(uuid, text[], text[], text),
  mauricio_privado.gravar_agendamento(uuid, uuid, timestamptz, text, uuid, text, uuid[]),
  public.eh_administrador(),
  public.horarios_ocupados(uuid, date),
  public.buscar_cliente_por_email(text),
  public.cancelar_agendamento(uuid, text),
  public.alterar_situacao_agendamento(uuid, public.situacao_agendamento),
  public.atualizar_fotos_album(uuid, text[], text[], text),
  public.criar_agendamento(uuid, timestamptz, uuid[], text, uuid, text),
  public.editar_agendamento(uuid, uuid, timestamptz, text, uuid, text, uuid[])
to authenticated;

alter table public.profissionais
  add column if not exists servicos_habilitados uuid[] not null default '{}';
alter table public.agendamentos
  add column if not exists visita_id uuid,
  add column if not exists visita_ordem smallint;
create unique index if not exists agendamentos_visita_ordem
  on public.agendamentos(visita_id, visita_ordem) where visita_id is not null;

-- Preserva a lógica atual de totais, horários, permissões e histórico.
do $$
begin
  if to_regprocedure('mauricio_privado.gravar_agendamento_base(uuid,uuid,timestamptz,text,uuid,text,uuid[])') is null then
    alter function mauricio_privado.gravar_agendamento(uuid,uuid,timestamptz,text,uuid,text,uuid[])
      rename to gravar_agendamento_base;
  end if;
end;
$$;
revoke execute on function mauricio_privado.gravar_agendamento_base(uuid,uuid,timestamptz,text,uuid,text,uuid[])
  from public, anon, authenticated;

create or replace function mauricio_privado.gravar_agendamento(
  p_id uuid, p_profissional_id uuid, p_inicio timestamptz, p_nome_cliente text,
  p_cliente_id uuid, p_observacoes text, p_servicos uuid[]
) returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  anterior public.agendamentos%rowtype;
  reserva public.agendamentos%rowtype;
  atual uuid;
  habilitados uuid[];
  mudou_profissional boolean;
begin
  if auth.uid() is null or (p_id is not null and not mauricio_privado.eh_administrador()) then
    raise insufficient_privilege;
  end if;
  if p_id is not null then
    select * into anterior from public.agendamentos where id = p_id;
    if anterior.visita_id is not null then
      perform pg_advisory_xact_lock(hashtextextended(anterior.visita_id::text, 0));
    end if;
    select * into anterior from public.agendamentos where id = p_id for update;
  end if;

  mudou_profissional := p_id is null or p_profissional_id is distinct from anterior.profissional_id;
  if mudou_profissional or p_servicos is not null then
    select servicos_habilitados into habilitados from public.profissionais
      where id = p_profissional_id and ativo for share;
    if not found then raise exception 'Profissional indisponível.'; end if;
    if p_servicos is not null and not (p_servicos <@ habilitados) then
      raise exception 'Este profissional não está habilitado para todos os serviços escolhidos.';
    end if;
    if p_servicos is null and exists (
      select 1 from public.agendamento_servicos s where s.agendamento_id = p_id
        and (s.servico_id is null or not (s.servico_id = any(habilitados)))
    ) then
      raise exception 'Este profissional não está habilitado para todos os serviços escolhidos.';
    end if;
  end if;

  atual := mauricio_privado.gravar_agendamento_base(p_id, p_profissional_id, p_inicio,
    p_nome_cliente, p_cliente_id, p_observacoes, p_servicos);
  if anterior.visita_id is not null then
    select * into reserva from public.agendamentos where id = atual;
    if (reserva.inicio, reserva.fim) is distinct from (anterior.inicio, anterior.fim) and exists (
      select 1 from public.agendamentos a where a.visita_id = anterior.visita_id
        and a.id <> atual and a.situacao <> 'cancelado' and reserva.inicio < a.fim and reserva.fim > a.inicio
    ) then
      raise exception 'O novo horário coincide com outro atendimento desta visita.';
    end if;
  end if;
  return atual;
end;
$$;
revoke execute on function mauricio_privado.gravar_agendamento(uuid,uuid,timestamptz,text,uuid,text,uuid[])
  from public, anon;
grant execute on function mauricio_privado.gravar_agendamento(uuid,uuid,timestamptz,text,uuid,text,uuid[])
  to authenticated;

-- Recompila os pontos de entrada para usarem a checagem de habilitações.
create or replace function public.criar_agendamento(
  p_profissional_id uuid, p_inicio timestamptz, p_servicos uuid[], p_observacoes text default '',
  p_cliente_id uuid default null, p_nome_cliente text default null
) returns uuid language sql security invoker set search_path = ''
as $$
  select mauricio_privado.gravar_agendamento(null, p_profissional_id, p_inicio, p_nome_cliente,
    p_cliente_id, p_observacoes, p_servicos);
$$;

create or replace function public.editar_agendamento(
  p_id uuid, p_profissional_id uuid, p_inicio timestamptz, p_nome_cliente text,
  p_cliente_id uuid, p_observacoes text, p_servicos uuid[]
) returns uuid language plpgsql security invoker set search_path = ''
as $$
begin
  if p_id is null or not public.eh_administrador() then raise insufficient_privilege; end if;
  return mauricio_privado.gravar_agendamento(p_id, p_profissional_id, p_inicio, p_nome_cliente,
    p_cliente_id, p_observacoes, p_servicos);
end;
$$;

create or replace function mauricio_privado.criar_visita(
  p_visita_id uuid, p_inicio timestamptz, p_etapas jsonb, p_observacoes text
) returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  cliente uuid := auth.uid();
  cursor_horario timestamptz := p_inicio;
  termino timestamptz;
  primeira_data date := (p_inicio at time zone 'America/Sao_Paulo')::date;
  etapa jsonb;
  numero integer := 0;
  profissional uuid;
  servicos uuid[];
  todos_servicos uuid[] := '{}';
  reserva uuid;
  salvo public.agendamentos%rowtype;
  regras jsonb;
  expediente int4multirange;
  dia_semana integer := extract(dow from primeira_data);
begin
  if cliente is null or mauricio_privado.eh_administrador() then raise insufficient_privilege; end if;
  if p_visita_id is null or p_inicio is null or jsonb_typeof(p_etapas) is distinct from 'array' then
    raise exception 'Confira os dados da visita.';
  end if;
  if jsonb_array_length(p_etapas) not between 1 and 10 then
    raise exception 'Escolha até dez serviços por visita.';
  end if;
  -- A mesma solicitação pode ser repetida se a resposta se perder.
  perform pg_advisory_xact_lock(hashtextextended(p_visita_id::text, 0));
  if exists(select 1 from public.agendamentos where visita_id = p_visita_id and cliente_id = cliente) then
    return p_visita_id;
  end if;
  for etapa in select value from jsonb_array_elements(p_etapas) loop
    numero := numero + 1;
    profissional := (etapa->>'profissional_id')::uuid;
    servicos := array(select value::uuid from jsonb_array_elements_text(etapa->'servicos'));
    if cardinality(servicos) = 0 or todos_servicos && servicos or cardinality(todos_servicos || servicos) > 10 then
      raise exception 'Escolha até dez serviços distintos por visita.';
    end if;
    todos_servicos := todos_servicos || servicos;
    reserva := mauricio_privado.gravar_agendamento(null, profissional, cursor_horario, null, null, p_observacoes, servicos);
    select * into strict salvo from public.agendamentos where id = reserva;
    if salvo.total_centavos is distinct from (etapa->>'preco_centavos')::bigint or
      extract(epoch from salvo.fim - salvo.inicio) / 60 is distinct from (etapa->>'duracao')::int then
      raise exception using errcode = 'P0001', message = 'O catálogo mudou. Confira o resumo atualizado.';
    end if;
    update public.agendamentos set visita_id = p_visita_id, visita_ordem = numero where id = reserva;
    termino := salvo.fim;
    -- Horários de início seguem os múltiplos de quinze minutos da agenda.
    cursor_horario := to_timestamp(ceil(extract(epoch from termino) / 900) * 900);
  end loop;
  -- Inclui a troca de profissional ao verificar o expediente da visita.
  select h.regras into strict regras from public.horarios_estudio h where h.id = 1 for share;
  if regras ? primeira_data::text then
    expediente := mauricio_privado.periodos(regras -> primeira_data::text);
  elsif mauricio_privado.feriado(primeira_data) then
    expediente := '{}'::int4multirange;
  else
    expediente := mauricio_privado.periodos(coalesce(regras -> dia_semana::text,
      case when dia_semana = 6 then '[[480,1080]]'::jsonb when dia_semana between 2 and 5 then '[[600,1140]]'::jsonb else '[]'::jsonb end))
      - mauricio_privado.periodos(coalesce(regras -> 'pausas', '[]'::jsonb));
  end if;
  if primeira_data is distinct from (termino at time zone 'America/Sao_Paulo')::date or not (
    expediente @> int4range(
      (extract(epoch from (p_inicio at time zone 'America/Sao_Paulo')::time) / 60)::int,
      (extract(epoch from (termino at time zone 'America/Sao_Paulo')::time) / 60)::int
    )
  ) then
    raise exception 'A visita precisa caber inteira no expediente.';
  end if;
  return p_visita_id;
end;
$$;

create or replace function public.criar_visita(
  p_visita_id uuid, p_inicio timestamptz, p_etapas jsonb, p_observacoes text default ''
) returns uuid language sql security invoker set search_path = ''
as $$
  select mauricio_privado.criar_visita(p_visita_id, p_inicio, p_etapas, p_observacoes);
$$;

revoke execute on function public.criar_visita(uuid,timestamptz,jsonb,text),
  mauricio_privado.criar_visita(uuid,timestamptz,jsonb,text) from public, anon;
grant execute on function public.criar_visita(uuid,timestamptz,jsonb,text),
  mauricio_privado.criar_visita(uuid,timestamptz,jsonb,text) to authenticated;


set local search_path = public, extensions, pg_catalog;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.agendamentos'::regclass and conname = 'sem_sobreposicao_cliente'
  ) then
    if exists (
      select 1 from public.agendamentos a
      join public.agendamentos b on b.cliente_id = a.cliente_id and a.id < b.id
      where a.situacao <> 'cancelado' and b.situacao <> 'cancelado'
        and a.inicio < b.fim and b.inicio < a.fim
    ) then
      raise exception 'Já há reservas simultâneas na mesma conta. Confira a agenda antes de aplicar. Nenhum dado foi alterado.';
    end if;
    alter table public.agendamentos add constraint sem_sobreposicao_cliente
      exclude using gist (cliente_id with =, tstzrange(inicio, fim, '[)') with &&)
      where (cliente_id is not null and situacao <> 'cancelado');
  end if;
end;
$$;

notify pgrst, 'reload schema';
commit;

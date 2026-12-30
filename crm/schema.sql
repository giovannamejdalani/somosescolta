-- CRM escolta* — esquema
create extension if not exists pgcrypto;

-- ÁREAS (quadros da agência)
create table if not exists public.areas (
  id text primary key,
  nome text not null,
  cor text default '#0000ff',
  ordem int default 0
);
insert into public.areas(id,nome,cor,ordem) values
 ('social','Social media','#0000ff',1),
 ('trafego','Tráfego pago','#00b341',2),
 ('video','Edição de vídeo','#7a3cff',3),
 ('eventos','Eventos','#ff6a00',4),
 ('design','Design','#e5007e',5),
 ('sites','Sites','#0a0a0a',6)
on conflict (id) do nothing;

-- PERFIS
create table if not exists public.perfis (
  id uuid primary key references auth.users(id) on delete cascade,
  nome text not null default '',
  email text not null,
  papel text not null default 'pendente' check (papel in ('dona','colaborador','pendente')),
  areas text[] not null default '{}',
  cor text default '#0000ff',
  criado_em timestamptz default now()
);

-- CONVITES
create table if not exists public.convites (
  email text primary key,
  nome text default '',
  areas text[] not null default '{}',
  criado_em timestamptz default now()
);

-- helpers
create or replace function public.e_dona() returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from perfis where id=auth.uid() and papel='dona') $$;
create or replace function public.e_membro() returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from perfis where id=auth.uid() and papel in ('dona','colaborador')) $$;
create or replace function public.minhas_areas() returns text[] language sql stable security definer set search_path=public as $$
  select coalesce((select areas from perfis where id=auth.uid()),'{}') $$;

-- novo usuário -> perfil
create or replace function public.novo_usuario() returns trigger language plpgsql security definer set search_path=public as $$
declare c convites; begin
  select * into c from convites where lower(email)=lower(new.email);
  if not exists(select 1 from perfis where papel='dona') then
    insert into perfis(id,nome,email,papel,areas,cor) values(new.id,coalesce(new.raw_user_meta_data->>'nome','Gio'),new.email,'dona',array(select id from areas),'#0000ff') on conflict (id) do nothing;
  elsif c.email is not null then
    insert into perfis(id,nome,email,papel,areas,cor) values(new.id,coalesce(nullif(c.nome,''),new.raw_user_meta_data->>'nome',''),new.email,'colaborador',c.areas,
      (array['#0000ff','#00b341','#7a3cff','#ff6a00','#e5007e','#0a0a0a'])[1+floor(random()*6)::int]) on conflict (id) do nothing;
  else
    insert into perfis(id,nome,email,papel) values(new.id,coalesce(new.raw_user_meta_data->>'nome',''),new.email,'pendente') on conflict (id) do nothing;
  end if;
  return new; end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.novo_usuario();

-- CLIENTES
create table if not exists public.clientes (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  contato text default '', telefone text default '', email text default '', instagram text default '',
  areas text[] not null default '{}',
  status text default 'ativo' check (status in ('ativo','pausado','encerrado')),
  notas text default '',
  criado_em timestamptz default now()
);

-- TAREFAS / AGENDA
create table if not exists public.tarefas (
  id uuid primary key default gen_random_uuid(),
  titulo text not null,
  descricao text default '',
  area text references public.areas(id) on delete set null,
  cliente_id uuid references public.clientes(id) on delete cascade,
  responsavel uuid references public.perfis(id) on delete set null,
  data date,
  tipo text default 'tarefa',
  status text default 'a_fazer' check (status in ('a_fazer','fazendo','revisao','feito')),
  privada boolean default false,
  criado_por uuid default auth.uid() references public.perfis(id) on delete set null,
  criado_em timestamptz default now()
);

-- COMENTÁRIOS EM TAREFAS
create table if not exists public.comentarios (
  id uuid primary key default gen_random_uuid(),
  tarefa_id uuid references public.tarefas(id) on delete cascade,
  autor uuid default auth.uid() references public.perfis(id) on delete set null,
  texto text not null,
  criado_em timestamptz default now()
);

-- LEADS
create table if not exists public.leads (
  id uuid primary key default gen_random_uuid(),
  nome text not null, empresa text default '', cidade text default '', email text default '', telefone text default '', instagram text default '',
  origem text default '', servico text default '', valor numeric,
  etapa text default 'novo' check (etapa in ('novo','contato','reuniao','proposta','fechado','perdido')),
  motivo text default '', notas text default '',
  criado_em timestamptz default now(), atualizado_em timestamptz default now()
);

-- CONTRATOS
create table if not exists public.contratos (
  id uuid primary key default gen_random_uuid(),
  cliente_id uuid references public.clientes(id) on delete set null,
  titulo text not null, servicos text default '', valor_mensal numeric, inicio date, fim date,
  status text default 'ativo' check (status in ('rascunho','ativo','encerrado')),
  arquivo text default '', notas text default '',
  criado_em timestamptz default now()
);

-- RESULTADOS / MARCOS
create table if not exists public.resultados (
  id uuid primary key default gen_random_uuid(),
  cliente_id uuid references public.clientes(id) on delete set null,
  empresa text default '', titulo text not null, numero text default '', descricao text default '', data date,
  midias jsonb not null default '[]',
  criado_em timestamptz default now()
);

-- CHAT
create table if not exists public.mensagens (
  id uuid primary key default gen_random_uuid(),
  canal text not null default 'geral',
  autor uuid default auth.uid() references public.perfis(id) on delete set null,
  texto text not null,
  mencoes uuid[] not null default '{}',
  tarefa_id uuid references public.tarefas(id) on delete set null,
  criado_em timestamptz default now()
);

-- NOTAS DA DONA
create table if not exists public.notas (
  id uuid primary key default gen_random_uuid(),
  titulo text default '', texto text default '',
  dono uuid default auth.uid() references public.perfis(id) on delete cascade,
  atualizado_em timestamptz default now()
);

-- RLS
alter table public.areas enable row level security;
alter table public.perfis enable row level security;
alter table public.convites enable row level security;
alter table public.clientes enable row level security;
alter table public.tarefas enable row level security;
alter table public.comentarios enable row level security;
alter table public.leads enable row level security;
alter table public.contratos enable row level security;
alter table public.resultados enable row level security;
alter table public.mensagens enable row level security;
alter table public.notas enable row level security;

grant usage on schema public to authenticated;
grant select,insert,update,delete on all tables in schema public to authenticated;
revoke all on all tables in schema public from anon;

-- políticas
drop policy if exists a_sel on public.areas; create policy a_sel on public.areas for select to authenticated using (e_membro());
drop policy if exists a_all on public.areas; create policy a_all on public.areas for all to authenticated using (e_dona()) with check (e_dona());

drop policy if exists p_sel on public.perfis; create policy p_sel on public.perfis for select to authenticated using (e_membro() or id=auth.uid());
drop policy if exists p_upd_dona on public.perfis; create policy p_upd_dona on public.perfis for update to authenticated using (e_dona()) with check (e_dona());
drop policy if exists p_del_dona on public.perfis; create policy p_del_dona on public.perfis for delete to authenticated using (e_dona() and id<>auth.uid());

drop policy if exists cv_all on public.convites; create policy cv_all on public.convites for all to authenticated using (e_dona()) with check (e_dona());

drop policy if exists c_sel on public.clientes; create policy c_sel on public.clientes for select to authenticated using (e_dona() or (e_membro() and areas && minhas_areas()));
drop policy if exists c_all on public.clientes; create policy c_all on public.clientes for all to authenticated using (e_dona()) with check (e_dona());

drop policy if exists t_sel on public.tarefas; create policy t_sel on public.tarefas for select to authenticated using (
  e_dona() or (e_membro() and not privada and (responsavel=auth.uid() or criado_por=auth.uid() or area = any(minhas_areas()))));
drop policy if exists t_ins on public.tarefas; create policy t_ins on public.tarefas for insert to authenticated with check (
  e_dona() or (e_membro() and not privada and (area = any(minhas_areas()) or responsavel=auth.uid() or area is null)));
drop policy if exists t_upd on public.tarefas; create policy t_upd on public.tarefas for update to authenticated using (
  e_dona() or (e_membro() and not privada and (responsavel=auth.uid() or criado_por=auth.uid() or area = any(minhas_areas())))) with check (e_dona() or not privada);
drop policy if exists t_del on public.tarefas; create policy t_del on public.tarefas for delete to authenticated using (e_dona() or criado_por=auth.uid());

drop policy if exists cm_sel on public.comentarios; create policy cm_sel on public.comentarios for select to authenticated using (exists(select 1 from tarefas t where t.id=tarefa_id));
drop policy if exists cm_ins on public.comentarios; create policy cm_ins on public.comentarios for insert to authenticated with check (e_membro() and autor=auth.uid() and exists(select 1 from tarefas t where t.id=tarefa_id));
drop policy if exists cm_del on public.comentarios; create policy cm_del on public.comentarios for delete to authenticated using (e_dona() or autor=auth.uid());

drop policy if exists l_all on public.leads; create policy l_all on public.leads for all to authenticated using (e_dona()) with check (e_dona());
drop policy if exists k_all on public.contratos; create policy k_all on public.contratos for all to authenticated using (e_dona()) with check (e_dona());
drop policy if exists r_all on public.resultados; create policy r_all on public.resultados for all to authenticated using (e_dona()) with check (e_dona());
drop policy if exists n_all on public.notas; create policy n_all on public.notas for all to authenticated using (dono=auth.uid()) with check (dono=auth.uid());

drop policy if exists m_sel on public.mensagens; create policy m_sel on public.mensagens for select to authenticated using (
  e_membro() and (canal='geral' or canal like '%'||auth.uid()::text||'%' or e_dona()));
drop policy if exists m_ins on public.mensagens; create policy m_ins on public.mensagens for insert to authenticated with check (
  e_membro() and autor=auth.uid() and (canal='geral' or canal like '%'||auth.uid()::text||'%'));
drop policy if exists m_del on public.mensagens; create policy m_del on public.mensagens for delete to authenticated using (e_dona() or autor=auth.uid());

-- realtime do chat
do $$ begin
  begin alter publication supabase_realtime add table public.mensagens; exception when others then null; end;
end $$;

-- STORAGE (mídias)
insert into storage.buckets(id,name,public) values ('midia','midia',false) on conflict (id) do nothing;
drop policy if exists midia_sel on storage.objects; create policy midia_sel on storage.objects for select to authenticated using (bucket_id='midia' and public.e_membro());
drop policy if exists midia_ins on storage.objects; create policy midia_ins on storage.objects for insert to authenticated with check (bucket_id='midia' and public.e_membro());
drop policy if exists midia_del on storage.objects; create policy midia_del on storage.objects for delete to authenticated using (bucket_id='midia' and public.e_dona());
-- GASTOS (ferramentas, assinaturas, anuidades)
create table if not exists public.gastos (
  id uuid primary key default gen_random_uuid(),
  nome text not null, categoria text default '', valor numeric not null default 0,
  frequencia text default 'mensal' check (frequencia in ('mensal','anual','unico')),
  data date, ativo boolean default true, notas text default '',
  criado_em timestamptz default now()
);
alter table public.gastos enable row level security;
drop policy if exists g_all on public.gastos; create policy g_all on public.gastos for all to authenticated using (public.e_dona()) with check (public.e_dona());
-- REUNIÕES
create table if not exists public.reunioes (
  id uuid primary key default gen_random_uuid(),
  titulo text not null, data date not null, hora time, duracao int default 60,
  cliente_id uuid references public.clientes(id) on delete set null,
  com text default '', participantes uuid[] not null default '{}',
  local text default '', pauta text default '', ata text default '',
  status text default 'agendada' check (status in ('agendada','feita','cancelada')),
  criado_por uuid default auth.uid(), criado_em timestamptz default now()
);
alter table public.reunioes enable row level security;
drop policy if exists r_sel on public.reunioes; create policy r_sel on public.reunioes for select to authenticated using (public.e_dona() or (public.e_membro() and (auth.uid() = any(participantes) or criado_por=auth.uid())));
drop policy if exists r_ins on public.reunioes; create policy r_ins on public.reunioes for insert to authenticated with check (public.e_membro());
drop policy if exists r_upd on public.reunioes; create policy r_upd on public.reunioes for update to authenticated using (public.e_dona() or auth.uid() = any(participantes) or criado_por=auth.uid());
drop policy if exists r_del on public.reunioes; create policy r_del on public.reunioes for delete to authenticated using (public.e_dona() or criado_por=auth.uid());

grant select, insert, update, delete on public.gastos to authenticated;
grant select, insert, update, delete on public.reunioes to authenticated;

-- ANIVERSÁRIO DOS CLIENTES
alter table public.clientes add column if not exists aniversario date;

-- FREELAS (trabalhos pontuais, só a dona vê)
create table if not exists public.freelas (
  id uuid primary key default gen_random_uuid(),
  titulo text not null, tipo text default '', descricao text default '',
  cliente text default '', cliente_id uuid references public.clientes(id) on delete set null,
  contato_nome text default '', contato_tel text default '', contato_email text default '', origem text default '',
  valor numeric, valor_pago numeric, pagamento text default 'pendente' check (pagamento in ('pendente','parcial','pago')),
  forma_pagamento text default '', pago_em date,
  inicio date, prazo date, entregue_em date,
  status text default 'orcamento' check (status in ('orcamento','andamento','entregue','cancelado')),
  responsavel uuid references public.perfis(id) on delete set null,
  link text default '', notas text default '',
  criado_por uuid default auth.uid(), criado_em timestamptz default now()
);
alter table public.freelas enable row level security;
drop policy if exists f_all on public.freelas; create policy f_all on public.freelas for all to authenticated using (public.e_dona()) with check (public.e_dona());
grant select, insert, update, delete on public.freelas to authenticated;

-- motivo principal (categoria) dos leads
alter table public.leads add column if not exists motivo_cat text;
alter table public.freelas add column if not exists entregue_em date;
alter table public.leads add column if not exists condicao text default '';
alter table public.leads add column if not exists followups int default 0;
alter table public.leads add column if not exists ultimo_followup timestamptz;

-- TERCEIRIZADOS (estrategistas e outros contratados por serviço, só a dona vê)
create table if not exists public.terceirizados (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  funcao text not null default 'Estrategista',
  telefone text default '',
  valor numeric,
  cobranca text not null default 'projeto' check (cobranca in ('projeto','mensal','hora','diaria')),
  observacao text default '',
  criado_em timestamptz default now()
);
alter table public.terceirizados enable row level security;
drop policy if exists tc_all on public.terceirizados; create policy tc_all on public.terceirizados for all to authenticated using (public.e_dona()) with check (public.e_dona());
revoke all on public.terceirizados from anon;
grant select, insert, update, delete on public.terceirizados to authenticated;

-- custo de cada freela
alter table public.freelas add column if not exists custo numeric;
alter table public.freelas add column if not exists custo_desc text default '';

-- mensagem pronta e descarte (aba Não quero) dos leads
alter table public.leads add column if not exists mensagem text default '';
alter table public.leads add column if not exists descartado boolean not null default false;

-- PESSOAS (equipe, terceirizados, parceiros e banco de talentos, só a dona vê)
create table if not exists public.pessoas (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  vinculo text not null default 'terceirizado' check (vinculo in ('funcionario','terceirizado','parceiro','talento')),
  funcao text default '', pode_ser text[] not null default '{}', nivel text default '',
  status text not null default 'ativo' check (status in ('ativo','disponivel','conversa','teste','pausado','nao')),
  telefone text default '', email text default '', instagram text default '', cidade text default '', aniversario date, portfolio text default '',
  habilidades text default '', ferramentas text default '', modalidade text default '', disponibilidade text default '',
  valor numeric, cobranca text not null default 'projeto' check (cobranca in ('projeto','mensal','hora','diaria')),
  inicio date, origem text default '', avaliacao int check (avaliacao between 1 and 5),
  pontos_fortes text default '', pontos_atencao text default '', potencial text default '',
  clientes uuid[] not null default '{}', quadros text[] not null default '{}', observacao text default '',
  criado_em timestamptz default now()
);
alter table public.pessoas add column if not exists quadros text[] not null default '{}';
alter table public.pessoas enable row level security;
drop policy if exists ps_all on public.pessoas; create policy ps_all on public.pessoas for all to authenticated using (public.e_dona()) with check (public.e_dona());
revoke all on public.pessoas from anon;
grant select, insert, update, delete on public.pessoas to authenticated;
-- currículos e contratos das pessoas: só a dona abre
drop policy if exists midia_pessoas on storage.objects; create policy midia_pessoas on storage.objects as restrictive for all to authenticated
  using (bucket_id <> 'midia' or name not like 'pessoas/%' or public.e_dona()) with check (bucket_id <> 'midia' or name not like 'pessoas/%' or public.e_dona());

-- Ajustes de segurança e performance (dez/2026, aplicados direto no Supabase)
revoke execute on function public.e_dona() from public, anon;
revoke execute on function public.e_membro() from public, anon;
revoke execute on function public.minhas_areas() from public, anon;
revoke execute on function public.novo_usuario() from public, anon, authenticated;
-- + índices nas chaves estrangeiras, auth.uid() via (select auth.uid()) nas políticas
-- e políticas separadas por ação em areas e clientes (migração "ajustes_seguranca_performance")

-- ESCRITÓRIO (avatares, decoração, fichas das marcas e entregas da equipe de IA; só a dona vê)
create table if not exists public.escritorio (
  id text primary key,
  tipo text not null check (tipo in ('agente','marca','cfg','entrega')),
  dados jsonb not null default '{}',
  criado_em timestamptz not null default now()
);
create index if not exists escritorio_tipo_idx on public.escritorio (tipo, criado_em desc);
alter table public.escritorio enable row level security;
create policy esc_all on public.escritorio for all to authenticated using ((select public.e_dona())) with check ((select public.e_dona()));
revoke all on public.escritorio from anon;
grant select, insert, update, delete on public.escritorio to authenticated;
-- a IA passa pela Edge Function "escritorio", que lê a chave ANTHROPIC_API_KEY dos segredos do Supabase

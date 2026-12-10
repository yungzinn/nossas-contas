-- Nossas Contas: pagar fatura do cartão (rode uma vez no SQL Editor do Supabase)
-- Cria a tabela de pagamentos de fatura e liga o cartão a uma conta do mês.
-- Não apaga nem muda nenhum dado que vocês já têm.
do $$
declare
  t_cart text; t_casal text; t_desp text; r record; roles text;
begin
  select format_type(atttypid, atttypmod) into t_cart  from pg_attribute where attrelid = 'public.fin_cartoes'::regclass and attname = 'id';
  select format_type(atttypid, atttypmod) into t_casal from pg_attribute where attrelid = 'public.fin_cartoes'::regclass and attname = 'casal_id';
  select format_type(atttypid, atttypmod) into t_desp  from pg_attribute where attrelid = 'public.fin_despesas'::regclass and attname = 'id';

  execute format('create table if not exists public.fin_cartoes_pagamentos (
    id uuid primary key default gen_random_uuid(),
    cartao_id %s not null references public.fin_cartoes(id) on delete cascade,
    casal_id %s not null,
    user_id uuid not null default auth.uid(),
    mes text not null,
    valor numeric(12,2) not null check (valor > 0),
    criado_em timestamptz not null default now())', t_cart, t_casal);
  create index if not exists fin_cartoes_pagamentos_cartao_mes on public.fin_cartoes_pagamentos (cartao_id, mes);

  execute format('alter table public.fin_cartoes add column if not exists despesa_id %s references public.fin_despesas(id) on delete set null', t_desp);

  -- Mesmas regras de acesso das compras do cartão (só o casal vê e mexe).
  alter table public.fin_cartoes_pagamentos enable row level security;
  for r in select * from pg_policies where schemaname = 'public' and tablename = 'fin_cartoes_compras' loop
    select string_agg(case when x = 'public' then 'public' else quote_ident(x) end, ', ') into roles from unnest(r.roles) x;
    execute format('drop policy if exists %I on public.fin_cartoes_pagamentos', r.policyname);
    execute format('create policy %I on public.fin_cartoes_pagamentos as %s for %s to %s %s %s',
      r.policyname, r.permissive, r.cmd, roles,
      case when r.qual is not null then 'using (' || r.qual || ')' else '' end,
      case when r.with_check is not null then 'with check (' || r.with_check || ')' else '' end);
  end loop;

  -- Atualiza na hora no celular do outro.
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'fin_cartoes_pagamentos') then
    alter publication supabase_realtime add table public.fin_cartoes_pagamentos;
  end if;
end $$;

-- Permissão para o app ler e gravar os pagamentos.
grant select, insert, update, delete on public.fin_cartoes_pagamentos to authenticated;
notify pgrst, 'reload schema';

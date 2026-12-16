begin;
alter table public.finances_goals enable row level security;
create policy personal_owner_only on public.finances_goals
as restrictive for all to authenticated
using (
  family_id = public.get_auth_family_id() and public.is_family_adult()
  and (
    coalesce(data->>'scope','family') = 'family'
    or exists (
      select 1 from public.profiles p where p.id = auth.uid()
      and p.family_id = finances_goals.family_id
      and p.relationship::text = coalesce(nullif(finances_goals.data->>'ownerId',''),finances_goals.data->>'responsibleId',finances_goals.responsible_id)
    )
  )
);
alter table public.finances_budgets enable row level security;
create policy personal_owner_only on public.finances_budgets
as restrictive for all to authenticated
using (
  family_id = public.get_auth_family_id() and public.is_family_adult()
  and (
    coalesce(data->>'scope','family') = 'family'
    or exists (
      select 1 from public.profiles p where p.id = auth.uid()
      and p.family_id = finances_budgets.family_id
      and p.relationship::text = coalesce(nullif(finances_budgets.data->>'ownerId',''),finances_budgets.data->>'responsibleId',finances_budgets.responsible_id)
    )
  )
);
commit;

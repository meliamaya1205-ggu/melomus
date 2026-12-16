begin;
create table if not exists public.family_reminders (
  family_id uuid not null references public.families(id),
  id text not null,
  created_by_user_id uuid not null references auth.users(id),
  is_private boolean not null default false,
  data jsonb not null,
  primary key(family_id,id)
);
alter table public.family_reminders enable row level security;
revoke all on public.family_reminders from anon;
grant select,insert,update,delete on public.family_reminders to authenticated;
create policy reminders_by_family on public.family_reminders for all to authenticated
  using (family_id = public.get_auth_family_id() and public.is_family_adult()
    and (not is_private or created_by_user_id = auth.uid()))
  with check (family_id = public.get_auth_family_id() and public.is_family_adult()
    and created_by_user_id = auth.uid() and is_private = coalesce((data->>'isPrivate')::boolean,false));
do $$ begin
  if exists(select from pg_publication where pubname='supabase_realtime') and
    not exists(select from pg_publication_tables where pubname='supabase_realtime' and tablename='family_reminders') then
    alter publication supabase_realtime add table public.family_reminders;
  end if;
end $$;
commit;

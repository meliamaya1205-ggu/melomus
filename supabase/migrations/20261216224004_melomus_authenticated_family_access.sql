set local lock_timeout='3s';
create policy adult_health_privacy on public.health_records as restrictive for all to authenticated
using (member_id not in ('mama','papa') or member_id = public.get_auth_relationship())
with check (member_id not in ('mama','papa') or member_id = public.get_auth_relationship());
grant select,update(name) on public.families to authenticated;
grant select,insert,update,delete on public.app_customizations,public.calendar_events,public.couple_records,public.family_members,public.finances_bills,public.finances_budgets,public.finances_debts,public.finances_expenses,public.finances_goals,public.finances_incomes,public.habits,public.health_records,public.home_records,public.notifications,public.rewards,public.tasks,public.push_subscriptions to authenticated;
grant select,insert,update on public.points_history to authenticated;
grant select on public.kid_redemption_requests to authenticated;
notify pgrst,'reload schema';

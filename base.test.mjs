import {PGlite} from '@electric-sql/pglite'
import {pgcrypto} from '@electric-sql/pglite/contrib/pgcrypto'
import {readFileSync} from 'node:fs'
import assert from 'node:assert/strict'
const db=new PGlite({extensions:{pgcrypto}})
try{
 await db.exec(`create schema auth;create schema extensions;create extension pgcrypto schema extensions;
 create role anon;create role authenticated; grant usage on schema auth to authenticated;
 create table auth.users(id uuid primary key);create table families(id uuid primary key,name text);
 create function auth.uid() returns uuid language sql as $$ select current_setting('test.user_id')::uuid $$;
 create function get_auth_family_id() returns uuid language sql as $$ select current_setting('test.home')::uuid $$;
 create function is_family_adult() returns boolean language sql as $$select true$$;
 create table kid_devices(id uuid primary key,device_token_hash text,status text,child_member_id text,family_id uuid,pin_hash text,locked_until timestamptz,failed_pin_attempts int default 0,last_active_at timestamptz);
 create table family_members(id text,name text,family_id uuid,points int,avatar_color text,avatar_emoji text);
 insert into kid_devices(id,device_token_hash,status,child_member_id,family_id,pin_hash)
 values ('00000000-0000-0000-0000-000000000001','device','active','kid','00000000-0000-0000-0000-000000000002',
 encode(extensions.digest('4196:kid:00000000-0000-0000-0000-000000000002','sha256'),'hex'));
 insert into family_members values ('kid','Sofia','00000000-0000-0000-0000-000000000002',1,'blue','star');`)
 await db.exec(`
 create table profiles(id uuid, family_id uuid, relationship text);
 create table finances_goals(family_id uuid,responsible_id text,data jsonb);
 create table finances_budgets(like finances_goals);
 grant select on profiles,finances_goals,finances_budgets to authenticated;
 create policy baseline on finances_goals for all to authenticated using(true);
 create policy baseline on finances_budgets for all to authenticated using(true);
 insert into profiles values('00000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000002','mama'),('00000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000002','papa');
 insert into finances_goals select family_id,relationship,'{"scope":"personal"}' from profiles where relationship='mama';
 insert into finances_budgets select * from finances_goals;
 create table tasks(id text,family_id uuid,title text,description text,priority text,status text,points_reward int,due_date text,category_key text,assigned_to text,data jsonb);
 create table habits(id text,family_id uuid,title text,data jsonb,frequency text,points int,completed_dates jsonb,active boolean,created_at timestamptz,is_private boolean,child_id text,member_id text);
 create table points_history(id text,family_id uuid,child_id text,points int,reason text,date text,created_at timestamptz);
 create table rewards(id text,family_id uuid,title text,description text,points_cost int,category text,icon text,active boolean);
 create table kid_redemption_requests(id text,family_id uuid,child_member_id text,reward_id text,reward_title text,points_cost int,status text,requested_at timestamptz);
 create table calendar_events(description text,id text,family_id uuid,title text,date text,time text,category_key text,data jsonb,responsible_id text);
 insert into tasks(id,family_id,title,assigned_to,data) select 'A',family_id,'Leer','kid','{}' from kid_devices;
 insert into tasks(id,family_id,title,assigned_to,data) select 'B',family_id,'Privada','family','{"isPrivate":true}' from kid_devices;
 `)
 for(const name of ['family_reminders','kids_pin','finance_privacy'])await db.exec(readFileSync('supabase/migrations/'+{family_reminders:'20261216223754',finance_privacy:'20261216223759',kids_pin:'20261216223805'}[name]+'_melomus_'+name+'.sql','utf8'))
 const result=async sql=>(await db.query('select '+sql+' as result')).rows[0].result
 const verify=pin=>result("verify_kid_pin('00000000-0000-0000-0000-000000000001','device',"+pin+")")
 const dashboard=()=>result("get_kid_dashboard_data('00000000-0000-0000-0000-000000000001','device')")
 await assert.rejects(dashboard,/Dispositivo no autorizado/)
 assert.equal((await verify('null')).success,false)
 assert.equal((await verify("'0000'")).success,false)
 assert.equal((await verify("'4196'")).success,true)
 assert.deepEqual((await dashboard()).tasks.map(t=>t.id),['A'])
 await db.exec("update kid_devices set pin_valid_until=now()-interval '1 second'")
 await assert.rejects(dashboard,/Dispositivo no autorizado/)
 for(let i=0;i<5;i++)await verify("'0000'")
 assert.equal((await verify("'4196'")).is_locked,true)
 console.log('OK PIN, caducidad de sesión, bloqueo por intentos')
 await db.exec(`set test.home='00000000-0000-0000-0000-000000000002';set test.user_id='00000000-0000-0000-0000-000000000003';
 insert into families values(get_auth_family_id());insert into auth.users values(auth.uid());
 set role authenticated;
 insert into family_reminders values(get_auth_family_id(),'1',auth.uid(),true,'{"isPrivate":true}'),(get_auth_family_id(),'2',auth.uid(),false,'{}');`)
 const count=()=>result('(select count(*)::int from family_reminders)')
 const finances=()=>result('(select count(*)::int from (select * from finances_goals union all select * from finances_budgets) f)')
 assert.equal(await finances(),2)
 assert.equal(await count(),2)
 await db.exec("set test.user_id='00000000-0000-0000-0000-000000000004'")
 assert.equal(await count(),1)
 assert.equal(await finances(),0)
 console.log('OK presupuestos y metas privadas')
 await db.exec("set test.home='00000000-0000-0000-0000-000000000005'")
 assert.equal(await count(),0)
 console.log('OK permisos de recordatorios entre usuarios y familias')
} catch(e){console.error(e.message,e.position,e.where);process.exitCode=1}finally{await db.close()}

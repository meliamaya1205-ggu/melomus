import {createServer} from 'vite'
import {chromium} from 'playwright-core'
import assert from 'node:assert/strict'
const server=await createServer({server:{host:'127.0.0.1',port:4292,strictPort:true,hmr:false}})
await server.listen()
const browser=await chromium.launch({channel:'chrome'})
const tasks=new Map()
const writes=[]
const members=['mama','papa'].map(id=>({id,name:id,role:'adult',relationship:id,points:0}))
async function device(id) {
 const page=await browser.newPage({serviceWorkers:'block'})
 page.setDefaultTimeout(8000)
 const profile={id,relationship:id,name:id,email:id+'@example.org',family_id:'home',role:'FAMILY_ADULT',member_id:id,user_metadata:{}}
 await page.routeWebSocket('**/*',ws=>ws.close())
 await page.route('**/*',route=>{
   const req=route.request()
   if(req.url().startsWith('http://127.0.0.1:4292/')) return route.continue()
   const url=new URL(req.url()),table=url.pathname.split('/').at(-1)
   let json=[]
   if(table==='token') json={user:profile,access_token:'fake',refresh_token:'fake',expires_in:3600,token_type:'bearer'}
   if(table==='user') json=profile
   if(table==='profiles') json=url.searchParams.has('id')?profile:[profile]
   if(table==='families') json={id:'home',name:'Prueba'}
   if(table==='family_members') json=members
   if(table==='finances_expenses') json=[{id:'secret',scope:'personal',created_by_user_id:'mama',data:{id:'secret',scope:'personal',amount:1}}]
   if(table==='tasks'){
     if(req.method()==='POST') for(const row of req.postDataJSON()){tasks.set(row.id,row);writes.push([id,row.id])}
     if(req.method()==='DELETE') for(const key of tasks.keys()) if(url.searchParams.get('id')==='in.('+key+')')tasks.delete(key)
     json=[...tasks.values()]
   }
   return route.fulfill({json})
 })
 await page.goto('http://127.0.0.1:4292/favicon.svg')
 await page.evaluate(async(id)=>{
   const {authService}=await import('/src/services/authService.ts')
   const {supabaseDataService:service}=await import('/src/services/supabaseDataService.ts')
   const result=await authService.signIn(id+'@example.org','password123')
   if(!result.success) throw Error(result.error)
   await service.initCloudSession(result.data.user,result.data.family)
   window.service=service
 },id)
 return page
}
try {
 const mom=await device('mama'),dad=await device('papa')
 const count=p=>p.evaluate(()=>window.service.loadFullState().expenses.length)
 assert.equal(await count(mom),1)
 assert.equal(await count(dad),0)
 const add=(p,id)=>p.evaluate(id=>window.service.saveStateKey('tasks',[{id,title:id}]),id)
 const sync=async p=>{await p.waitForFunction(()=>window.service.loadFullState().members.length===2);await p.evaluate(()=>window.service.reconcile());return p.evaluate(()=>window.service.loadFullState().tasks.map(t=>t.id).sort())}
 await add(mom,'A')
 await add(dad,'B')
 await mom.waitForFunction(async()=> (await import('/src/services/outboxService.ts')).outboxService.getPendingCount()===0)
 await dad.waitForFunction(async()=> (await import('/src/services/outboxService.ts')).outboxService.getPendingCount()===0)
 assert.deepEqual(await sync(mom),['A','B'])
 assert.deepEqual(await sync(dad),['A','B'])
 await mom.evaluate(()=>window.service.saveStateKey('tasks',window.service.loadFullState().tasks.filter(t=>t.id!=='A')))
 await mom.waitForFunction(async()=> (await import('/src/services/outboxService.ts')).outboxService.getPendingCount()===0)
 await sync(mom)
 assert.deepEqual(await sync(dad),['B'])
 assert.equal(writes.length,2)
 console.log('OK dos sesiones, privacidad, altas simultáneas y borrado selectivo')
} finally {await browser.close();await server.close()}

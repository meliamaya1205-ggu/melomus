import {chromium} from 'playwright-core'
import {preview} from 'vite'
import assert from 'node:assert/strict'
import {changes, visible} from './src/services/familySync.ts'
const a={id:'a'},b={id:'b'},c={id:'c'}
assert.deepEqual(changes([a,b],[a,c]),{changed:[c],removed:['b']})
assert.deepEqual(changes([a],[]),{changed:[],removed:['a']})
assert(!visible({scope:'personal',created_by_user_id:'b'},'a','mama'))
assert(!visible({is_private:true},'a','mama'))
assert(visible({scope:'family'},'a','mama'))
console.log('OK cambios y privacidad')
const server=await preview({preview:{host:'127.0.0.1',port:4291,strictPort:true}})
const url='http://127.0.0.1:4291'
const browser=await chromium.launch({channel:'chrome',headless:true})
try {
 const page=await browser.newPage({viewport:{width:390,height:844},serviceWorkers:'block'})
 page.setDefaultTimeout(4500)
 const errors=[]
 page.on('pageerror',e=>errors.push(e.message))
 let linked=false
 await page.route('**/*',route=>{
   const req=route.request()
   if(req.url().startsWith(url+'/')) return route.continue()
   const path=new URL(req.url()).pathname
   let json
   if(path.endsWith('/signup')) json={id:'user1',email:'test@example.org',identities:[{}]}
   if(path.endsWith('/get_kid_invite_details')){
     assert.equal(req.postDataJSON().p_token,'abc123')
     json={success:true,child_id:'child',child_name:'Sofia',family_name:'Prueba'}
   }
   if(path.endsWith('/register_kid_device_request')){
     const data=req.postDataJSON()
     assert.equal(data.p_pin,'4196')
     assert.equal(data.p_device_token_hash.length,64)
     linked=true
     json={success:true,device_id:'device'}
   }
   if(path.endsWith('/check_kid_device_activation')) json={status:'pending_approval'}
   return json?route.fulfill({json}):route.abort()
 })
 await page.goto(url)
 await page.getByText('Crear mi familia',{exact:true}).click()
 for (const [i,value] of ['Caro','Familia Prueba','test@example.org','password123'].entries()) await page.locator('input').nth(i).fill(value)
 await page.locator('button[type=submit]').click()
 await page.getByText(/Confirma tu correo/).first().waitFor()
 console.log('OK registro pendiente de confirmación')
 await page.goto(url+'/kids#/?token=abc123')
 await page.locator('input[placeholder="••••"]').first().waitFor()
 for (const input of await page.locator('input[placeholder="••••"]').all()) await input.fill('4196')
 await page.locator('button[type=submit]').click()
 await page.waitForFunction(()=>localStorage.getItem('melomus_kid_device_auth_v1'))
 assert(linked)
 assert(!(await page.evaluate(()=>JSON.stringify(localStorage))).includes('"4196"'))
 assert.deepEqual(errors,[])
 console.log('OK enlace, solicitud de PIN y secreto local')
 const pwa=await browser.newPage()
 pwa.setDefaultTimeout(6000)
 await pwa.goto(url)
 await pwa.evaluate(()=>navigator.serviceWorker.ready.then(()=>true))
 await pwa.waitForFunction(()=>!!navigator.serviceWorker.controller)
 await pwa.context().setOffline(true)
 await pwa.reload()
 await pwa.getByText('Iniciar sesión',{exact:true}).waitFor()
 console.log('OK inicio sin conexión')
} finally {await browser.close(); server.httpServer.close()}

import {chromium} from 'playwright'
import {preview} from 'vite'
import assert from 'node:assert/strict'
const server=await preview({preview:{port:4189}})
const browser=await chromium.launch({channel:'chrome',args:['--use-fake-device-for-media-stream','--use-fake-ui-for-media-stream']})
try{
const p=await browser.newPage({viewport:{width:1366,height:800}})
p.setDefaultTimeout(10000)
const errors=[]
p.on('pageerror',e=>errors.push(e.message))
// Expose the gesture handler in the test page. Run real inference until synthetic input starts.
await p.route('**/assets/index-*.js',async route=>{
 const response=await route.fetch()
 const body=(await response.text()).replace(/(\w+)\((\w+\.detectForVideo\(\w+,\w+\)\.landmarks,\w+)\)/,'(window.runHands=$1,window.synthetic||$1($2))')
 await route.fulfill({response,body})
})
await p.goto(server.resolvedUrls.local[0])
await p.waitForSelector('h3 button')
await p.screenshot({path:'/tmp/pinch.png'})
await p.click('.slider button:last-child')
assert.equal(await p.textContent('.slider span'),'2 / 3')
await p.click('#notes h3 button')
await p.click('nav button:last-child')
assert.deepEqual(await p.locator('section:visible').evaluateAll(ws=>ws.map(w=>w.id)),['notes'])
await p.click('#camera')
await p.waitForFunction(()=>document.querySelector('#camera').disabled===false)
await p.waitForTimeout(800)
console.log(await p.textContent('output'),errors)
assert.equal(await p.isVisible('video'),true)
await p.waitForFunction(()=>window.runHands)
await p.evaluate(()=>{
 window.synthetic=true;window.time=0
 window.hand=(x,y,pinch)=>{
 const h=Array.from({length:21},()=>({x:.91-.82*x/innerWidth,y:.09+.82*y/innerHeight}))
 h[5].y+=.2;h[6].y+=.1;h[17].y+=.2;h[17].x+=.15

 if(!pinch)h[4].x+=.14
 return h
 }
})
async function pose(points,delay=180){
 await p.evaluate(([args,ms])=>{
 for(let t=0;t<ms;t+=33)window.runHands(args.map(a=>window.hand(...a)),window.time+=33)
 },[points,delay])
}
const box=await p.locator('#notes').boundingBox()
const x=box.x+80,y=box.y+70
await pose([[x,y,false]])
await pose([[x,y,true],[x+100,y,true]])
await pose([[x,y,true],[x+160,y,true]])
await pose([[x,y,false]])
assert.ok((await p.locator('#notes').boundingBox()).width>box.width*1.3)
const afterResize=await p.locator('#notes').boundingBox()
await pose([[x,y,true]],420)
await pose([[x-200,y,true]],350)
assert.equal((await p.locator('#notes').boundingBox()).x,afterResize.x)
await pose([[x,y,false]],500)
await pose([[x,y+30,false],[x+300,y,false]],200)
await pose([[x-200,y+30,false],[x+300,y,false]],350)
await pose([[x-200,y,false]])
assert.ok((await p.locator('#notes').boundingBox()).x<box.x-120)
const button=await p.locator('#notes h3 button').boundingBox()
const at=flag=>[[button.x+button.width/2,button.y+button.height/2,flag]]
await pose(at(false),650)
await pose(at(true))
await pose(at(false))
assert.equal(await p.isVisible('#notes'),false)
await p.click('#camera')
assert.equal(await p.isVisible('video'),false)
assert.deepEqual(errors,[])
}finally{await browser.close();server.httpServer.close()}

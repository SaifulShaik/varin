const {tabs,windows,system}=chrome
let notify,last=0
export function setup(toast){
 notify=toast
 const toggle=document.createElement('button'),panel=document.createElement('div')
 toggle.textContent='Chrome tabs';panel.id='panel';panel.hidden=true
 document.querySelector('aside').prepend(toggle);document.body.append(panel)
 async function refresh(){
 if(panel.hidden)return
 const list=await tabs.query({windowType:'normal'})
 panel.replaceChildren()
 const info=document.createElement('p')
 info.textContent='Tap a title to focus it. Stretch to resize its window. Use ↗ to move the tab to the next monitor.'
 panel.append(info)
 for(const tab of list){
 const row=document.createElement('div'),name=document.createElement('button'),send=document.createElement('button')
 row.dataset.window=tab.windowId
 name.textContent=tab.title;send.textContent='↗';send.title='Move to next monitor'
 name.onclick=async()=>{await tabs.update(tab.id,{active:true});await windows.update(tab.windowId,{focused:true})}
 send.onclick=async()=>{
 try{
 const displays=await system.display.getInfo()
 if(displays.length<2)return toast('Connect a second extended display to move Chrome tabs.')
 const w=await windows.get(tab.windowId)
 const i=displays.findIndex(({bounds:b})=>w.left+w.width/2>=b.left&&w.left+w.width/2<b.left+b.width&&w.top+w.height/2>=b.top&&w.top+w.height/2<b.top+b.height)
 const {left,top,width,height}=displays[(i+1)%displays.length].workArea
 await windows.create({tabId:tab.id,left,top,width:Math.min(width,w.width),height:Math.min(height,w.height),focused:false})
 toast('Tab moved')
 }catch(e){toast(e.message)}
 }
 row.append(name,send);panel.append(row)
 }
 }
 toggle.onclick=()=>{panel.hidden=!panel.hidden;refresh()}
 window.addEventListener('focus',refresh)
 for(const event of [tabs.onCreated,tabs.onRemoved,tabs.onAttached,tabs.onUpdated])event.addListener(refresh)
}
export async function resize(target,factor,action){
 const id=Number(target?.closest('[data-window]')?.dataset.window)
 if(!id||performance.now()-last<100)return
 last=performance.now()
 try{
 action.original??=windows.get(id)
 const w=await action.original
 if(w.state!=='normal'&&!action.restored){await windows.update(id,{state:'normal'});action.restored=true}
 await windows.update(id,{width:Math.max(360,Math.round(w.width*factor)),height:Math.max(200,Math.round(w.height*factor))})
 }catch(e){notify(e.message)}
}

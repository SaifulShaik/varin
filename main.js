import {createIcons, HandMetal, Monitor, CircleHelp, Video, Images, NotebookPen, AudioLines, Play, Pause, Pointer, Move, Scaling, ArrowRightLeft, MonitorUp} from 'lucide'
import {FilesetResolver,HandLandmarker} from '@mediapipe/tasks-vision'
const icons={HandMetal,Monitor,CircleHelp,Video,Images,NotebookPen,AudioLines,Play,Pause,Pointer,Move,Scaling,ArrowRightLeft,MonitorUp}
const $=s=>document.querySelector(s), all=s=>[...document.querySelectorAll(s)]
const main=$('main'), screens=all('nav button'), guide=$('dialog'), video=$('video'),cursor=$('#cursor'),camera=$('#camera')
let screen=0,z=3,timer
function toast(msg){
 const out=$('output')
 out.hidden=false;out.textContent=msg;clearTimeout(timer);timer=setTimeout(()=>out.hidden=true,3500)
}
function show(n){
 screen=n
 screens.forEach((b,i)=>b.classList.toggle('active',i===n))
 all('section').forEach(w=>w.hidden=Number(w.dataset.screen)!==n)
 $('#empty').hidden=!!$('section:not([hidden])')
 $('#empty button').textContent='Return to Screen '+(2-n)
}
$('#empty button').onclick=()=>show(1-screen)
screens.forEach((b,i)=>b.onclick=()=>show(i))
function send(w,n=1-screen){
 if(n===screen)return
 w.dataset.screen=n
 show(screen);toast('Moved to Screen '+(n+1))
}
const clamp=(v,min,max)=>Math.max(min,Math.min(max,v))
function bounds(w,x,y,width,height){
 width=clamp(width,190,main.clientWidth);height=clamp(height,115,main.clientHeight-65)
 Object.assign(w.style,{width:width+'px',height:height+'px',left:clamp(x,0,main.clientWidth-width)+'px',top:clamp(y,0,main.clientHeight-height-62)+'px'})
}
function start(w,x,y){
 if(!w)return null
 w.style.zIndex=++z
 return {w,x,y,left:w.offsetLeft,top:w.offsetTop,width:w.offsetWidth,height:w.offsetHeight}
}
function change(a,x,y,mode){
 const {w,left,top,width,height}=a,dx=x-a.x,dy=y-a.y
 if(mode==='resize')bounds(w,left,top,width+dx,height+dy)
 else bounds(w,left+dx,top+dy,width,height)
}
function drop(w,x,y){
 const n=screens.findIndex(b=>{const r=b.getBoundingClientRect();return x>=r.left&&x<=r.right&&y>=r.top&&y<=r.bottom})
 if(n>=0)send(w,n)
}
all('section').forEach(w=>{
 w.dataset.screen=0
 const h=w.querySelector('h3')
 h.insertAdjacentHTML('beforeend','<button title="Send to other screen"><i data-lucide="monitor-up"></i></button>')
 h.querySelector('button').onclick=()=>send(w)
 w.insertAdjacentHTML('beforeend','<div class="grip"></div>')
 w.onpointerdown=e=>{
   w.style.zIndex=++z
   if(e.target.closest('button')||!e.target.closest('h3,.grip'))return
   const a=start(w,e.clientX,e.clientY),mode=e.target.closest('.grip')?'resize':'move'
   w.setPointerCapture(e.pointerId)
   w.onpointermove=p=>change(a,p.clientX,p.clientY,mode)
   w.onlostpointercapture=()=>w.onpointermove=null
   w.onpointerup=p=>{w.onpointerup=null;if(mode==='move')drop(w,p.clientX,p.clientY)}
 }
})
show(0)
window.onresize=()=>all('section:not([hidden])').forEach(w=>bounds(w,w.offsetLeft,w.offsetTop,w.offsetWidth,w.offsetHeight))
all('footer button,#help').forEach(b=>b.onclick=()=>guide.open?guide.close():guide.show())
$('#close').onclick=()=>guide.close()
document.onkeydown=e=>{if(e.key==='Escape')guide.close()}
let photo=0
all('.slider button').forEach((b,i)=>b.onclick=()=>{
 photo=(photo+(i?1:2))%3;$('.photo img').src='/'+photo+'.jpg';$('.slider span').textContent=(photo+1)+' / 3'
})
let audio,beat,index=0
$('#play').onclick=async()=>{
 if(beat){clearInterval(beat);beat=null;await audio.suspend()}
 else{
 audio??=new AudioContext();await audio.resume()
 function note(){
 const osc=audio.createOscillator(),gain=audio.createGain(),t=audio.currentTime
 osc.frequency.value=[220,329.63,440,493.88,392,329.63,293.66,196][index++%8]
 gain.gain.setValueAtTime(0,t);gain.gain.linearRampToValueAtTime(.07,t+.12);gain.gain.exponentialRampToValueAtTime(.0001,t+3)
 osc.connect(gain).connect(audio.destination);osc.start();osc.stop(t+3)
 }
 note();beat=setInterval(note,620)
 }
 $('#play').innerHTML='<i data-lucide="'+(beat?'pause':'play')+'"></i>';createIcons({icons})
}
createIcons({icons})
let native
if(globalThis.chrome?.system?.display){
 import('./tabs.js').then(module=>{native=module;native.setup(toast)})
}
let model,stream,last=-1,action,point,locked=false,missing=0
const distance=(a,b)=>Math.hypot((a.x-b.x)*video.videoWidth,(a.y-b.y)*video.videoHeight)
function hands(data,now){
 if(!data.length){
 if(++missing>4){cursor.hidden=true;action=point=null;locked=false}
 return
 }
 missing=0
 const positions=data.map(h=>({x:clamp((.91-h[8].x)/.82,0,1)*(innerWidth-1),y:clamp((h[8].y-.09)/.82,0,1)*(innerHeight-1),pointing:h[8].y<h[6].y&&distance(h[8],h[5])>1.38*distance(h[6],h[5]),ratio:distance(h[4],h[8])/distance(h[5],h[17])}))
 const gap=(a,b)=>Math.hypot(a.x-b.x,a.y-b.y)
 if(point)positions.sort((a,b)=>gap(a,point)-gap(b,point))
 const [p,q]=positions
 const down=p.ratio<((action||locked) ? .53 : .32)
 const grab=q&&positions.every(v=>v.pointing&&v.ratio>.48)
 const aim=point||p
 point=grab||action?.drag||down ? aim : {x:aim.x*.17+p.x*.83,y:aim.y*.17+p.y*.83}
 const {x,y}=point
 cursor.hidden=false;Object.assign(cursor.style,{left:x+'px',top:y+'px',background:down?'#19af79':'#3466ff'})
 if(locked){if(positions.every(v=>v.ratio>.53))locked=false;return}
 if(!action&&(down||grab)){
 const target=document.elementFromPoint(aim.x,aim.y)
 action={target,a:start(target?.closest('section'),aim.x,aim.y),time:now,x:aim.x,y:aim.y}
 }
 if(!action)return
 const {a,target}=action
 if(!action.size&&grab){
 if(!action.drag){
 action.drag=true
 action.base=p
 action.ready=now+100
 }
 if(now<action.ready){action.base=p;return}
 point={x:action.x+p.x-action.base.x,y:action.y+p.y-action.base.y}
 cursor.style.left=point.x+'px';cursor.style.top=point.y+'px'
 if(a)change(a,point.x,point.y,'move')
 }else if(action.drag){
 if(a)drop(a.w,x,y)
 action=null;locked=true
 }else if(down&&q&&q.ratio<(action.size ? .53 : .32)){
 const d=Math.max(40,gap(p,q))
 action.size??=d
 const factor=d/action.size
 if(a)bounds(a.w,a.left+a.width*(1-factor)/2,a.top+a.height*(1-factor)/2,a.width*factor,a.height*factor)
 else native?.resize(target,factor,action)
 }else if(action.size){action=null;locked=true}
 else if(!down){
 if(now-action.time<500){
 const control=target?.closest('button,input,[contenteditable]')
 control?.focus();control?.click()
 }
 action=null

 }
}
function frame(){
 if(!stream)return
 if(video.readyState>=2&&last!==video.currentTime){
 last=video.currentTime
 const now=performance.now()
 hands(model.detectForVideo(video,now).landmarks,now)
 }
 requestAnimationFrame(frame)
}
function stop(){
 stream?.getTracks().forEach(t=>t.stop());stream=null;video.srcObject=null
 video.hidden=cursor.hidden=true;action=point=null;locked=false
 $('#camera span').textContent='Start camera'
}
camera.onclick=async()=>{
 if(stream)return stop()
 camera.disabled=true;$('#camera span').textContent='Starting…'
 try{
 stream=await navigator.mediaDevices.getUserMedia({video:{width:640,height:480},audio:false})
 video.srcObject=stream;await video.play()
 model??=await HandLandmarker.createFromOptions(await FilesetResolver.forVisionTasks('/wasm'),{baseOptions:{modelAssetPath:'/hand.task'},runningMode:'VIDEO',numHands:2})
 video.hidden=false;$('#camera span').textContent='Stop camera';frame()
 stream.getVideoTracks()[0].onended=stop
 }catch(e){stop();toast(e.name==='NotAllowedError'?'Allow camera access and try again.':'Camera unavailable. '+e.message)}
 finally{camera.disabled=false}
}
window.addEventListener('pagehide',stop)

// Shared synthetic music, icons and screen renderers for both offline design comparisons.
const paths={
home:'M3 10 12 3l9 7v11h-6v-7H9v7H3z',search:'M18 10a8 8 0 1 1-16 0 8 8 0 1 1 16 0M16 16l6 6',library:'M3 3v18M9 3v18M14 4l7 16',user:'M16 8a4 4 0 1 1-8 0 4 4 0 1 1 8 0M4 21v-2a8 6 0 1 1 16 0v2Z',
play:'M6 3 21 12 6 21Z',pause:'M6 4h4v16H6zM15 4h4v16h-4z',next:'M4 4 16 12 4 20zM18 4h2v16h-2z',prev:'M20 4 8 12 20 20zM4 4h2v16H4z',
plus:'M4 12h16M12 4v16',check:'m4 12 5 5L20 6',close:'M5 5l14 14M19 5 5 19',back:'M15 4 7 12l8 8',down:'M4 8l8 8 8-8',more:'M4 12h.1M12 12h.1M20 12h.1',
heart:'M12 21 3 12C-3 3 8 0 12 7c4-7 15-4 9 5Z',download:'M12 5v13m-5-5 5 5 5-5',time:'M12 5v7l5 3',grid:'M3 3h7v7H3zM14 3h7v7h-7zM3 14h7v7H3zM14 14h7v7h-7z',queue:'M3 5h18M3 12h11M3 19h9M17 14l5 3-5 3z',
shuffle:'M3 6h2C11 6 13 18 19 18h2m-3-3 3 3-3 3M3 18h2c2 0 3-2 4-3m6-6c1-2 2-3 4-3h2m-3-3 3 3-3 3',repeat:'M4 12V8c0-2 1-3 3-3h13l-3-3m0 6 3-3M20 12v4c0 2-1 3-3 3H4l3 3m0-6-3 3',
sleep:'M20 16A9 9 0 0 1 8 4a9 9 0 1 0 12 12Z',output:'M6 17H3V4h18v13h-3M6 22l6-8 6 8z',share:'M12 15V2m-5 5 5-5 5 5M7 10H4v12h16V10h-3',sort:'M6 21V3L2 7m4-4 4 4M18 3v18l4-4m-4 4-4-4',
list:'M3 5h18M3 12h18M3 19h18',save:'M5 3h14v18l-7-5-7 5z',stats:'M4 20V10m8 10V4m8 16v-6',radio:'M12 12h.1M8 8q-4 4 0 8m8-8q4 4 0 8M5 5q-7 7 0 14M19 5q7 7 0 14',hide:'M4 12h16',up:'M12 21V3m-7 7 7-7 7 7',lyrics:'M3 3h18v14H9l-6 5zM7 8h10M7 12h6'};
function ic(key,n=22,solid=false){
 const k=key.replace('@',''),fill=solid||['play','pause','next','prev'].includes(k);
 return '<svg aria-hidden="true" width="'+n+'" height="'+n+'" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="'+(k=='more'?4:1.8)+'" stroke-linecap="round" stroke-linejoin="round">'+(key.includes('@')?'<circle cx="12" cy="12" r="10.5"/>':'')+'<path fill="'+(fill?'currentColor':'none')+'" d="'+paths[k]+'"/></svg>'
}
const data=[['Blue Hour','Sora Vale','3:42'],['Afterglow','Atlas June','4:03'],['Soft Landing','Mira Lane','3:12'],['Folded Light','Ada Day','2:59'],['Blue in Motion','The Intervals','4:28'],['City Limits','Rio Ames','3:18'],['Northbound','Sora Vale','3:04'],['First Train','Kellan Bay','3:51'],['Golden Gate','Arlo & June','4:06'],['The Night Bus','Lake Violet','2:39'],['Blue Hour (Live)','Sora Vale','5:20'],['Paper Sea','Loop Theory','3:02']];
const lists=['Liked Songs','Night drive','On the move','Slow mornings','Deep focus','Blue room','Friday edits','Evening run'],tints=['#19485a','#813833','#3d593e','#674646','#39365d','#78531c','#394762','#724649','#644934','#684073','#285261','#354865'];
const savedFiles=[0,1,2,3,6,8,9],numbers=data.map((_,i)=>i),past=[9,3,6,5,8],listSongs=[0,1,2,3,4,5,6,7,8,9];
const pal=[['#85ced5','#ffe8ac','#0d4959','#0b2938'],['#f45f43','#ffd68f','#771937','#221529'],['#bbcd91','#f9f6c8','#177269','#0f392f'],['#e9a79e','#ab3921','#fbe6d4','#4a273b'],['#b69af4','#e8fdaf','#5a4eef','#1c174f'],['#ffbf3c','#402128','#ef6737','#311634'],['#b1cad1','#e65532','#315065','#112637'],['#f48998','#672344','#fbe3d3','#45142c'],['#eca16c','#ffe9d1','#995537','#421d28'],['#e8b5de','#3a2462','#923869','#390d35'],['#71c2c4','#edf0cc','#0d697a','#0d273a'],['#adc4dd','#102336','#3a6da3','#dce0ce']];
function art(i,n=48,c=''){
 const svg=s=>'<svg aria-hidden="true" class="cover '+c+'" width="'+n+'" height="'+n+'" viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">'+s+'</svg>';
 if(i<0)return svg('<rect width="200" height="200" fill="#6345cc"/><path fill="#fff" transform="translate(40 43) scale(5)" d="'+paths.heart+'"/>');
 const [a,b,d,e]=pal[i],many=(n,fn)=>Array.from({length:n},(_,j)=>fn(j)).join('');
 let s='<rect width="200" height="200" fill="'+a+'"/>';
 if([0,2,6,8].includes(i)){
 s+='<circle cx="'+(i?60:127)+'" cy="76" r="39" fill="'+b+'"/>';
 s+=many(4,j=>'<path d="M0 190 '+many(51,k=>'L'+4*k+' '+Math.round(94+j*13+14*Math.sin(k*.1+2*j+i)+4*Math.sin(k*.54+j+i)+2*Math.sin(k*5.2)))+' V200H0Z" fill="'+(j==3?e:d)+'" opacity="'+(.35+.2*j)+'"/>');
 s+='<path fill="'+e+'" d="M0 159h200v41H0Z"/>'+many(21,j=>'<path stroke="'+a+'" opacity=".5" d="M'+(j*71%180)+' '+(161+j*1.8)+'h'+(j*11%53)+'"/>');
 }else if(i%3==1){
 s+='<g transform="rotate('+(i*17-45)+' 100 100)">'+many(14,j=>'<ellipse cx="'+(25+12*j)+'" cy="100" rx="40" ry="83" stroke="'+e+'" stroke-width="1.9" fill="'+(j<6?b:d)+'"/>')+'</g>';
 }else if(i%3==0){
 s+=many(16,j=>'<circle cx="'+(j%4*52+21)+'" cy="'+(Math.floor(j/4)*52+22)+'" r="27" fill="'+[d,b,e][(j+j%3)%3]+'"/>');
 }else{s+='<path d="M0 0H200L0 200Z" fill="'+b+'"/>'+many(10,j=>'<path d="M'+j*22+' 0l-60 200h12L'+(j*22+12)+' 0Z" fill="'+d+'"/>')+'<circle cx="98" cy="100" r="59" fill="'+e+'"/>'}
 s+='<text x="12" y="24" font-family="Arial" font-size="'+(i?11:15)+'" letter-spacing="1" fill="'+e+'" font-weight="900">'+data[i][0].toUpperCase()+'</text>';
 if(i===0)s+='<text x="13" y="37" font-family="Arial" font-size="6" letter-spacing="3" fill="'+e+'">SORA VALE</text>';
 return svg(s)
}
let p=0,tab=0,options=Array(9).fill(0),green=false,full=false,offline=false,old=false,filter='',grid=false,historyOpen=false,partial=false,lyrics=false,current=0,target=0,origin=0,returnPage=4,paused=false,q=[1,2],query='blue',source='Night drive',toast='',members={},draft=[],mood=0;
const v=()=>options[p],esc=t=>String(t).replaceAll('&','&amp;').replaceAll('"','&quot;').replaceAll('<','&lt;').replaceAll('>','&gt;');
const btn=(a,x,c='',label='')=>'<button class="'+c+'" data-do="'+a+'" '+(label?'aria-label="'+esc(label)+'" title="'+esc(label)+'"':'')+'>'+x+'</button>';
const hit=(k,a,label,n=22,c='')=>btn(a,ic(k,n),'hit '+c,label),txt=(t,s='')=>'<span class="txt"><b>'+t+'</b>'+(s?'<small>'+s+'</small>':'')+'</span>';
const pill=(x,a,on=false)=>btn(a,x,'pill'+(on?' on':'')), chips=(names,sel,pre='')=>'<div class="chips">'+pre+names.map((s,i)=>pill(s,'filter'+i,i===sel)).join('')+'</div>';
const title=t=>'<h2>'+t+'</h2>',group=t=>'<h3>'+t+'</h3>',profile=()=>btn('Settings',ic('user',20,true),'profile','Settings'),head=(t,end='')=>'<div class="bar">'+profile()+'<strong>'+t+'</strong>'+end+'</div>';
const back=(t,a='back',end='')=>'<div class="between">'+hit('back',a,'Back',21,'start')+'<b>'+t+'</b>'+(end||'<span style="width:32px"></span>')+'</div>';
const track=(x=35)=>'<div class="track"><i style="width:'+x+'%"></i></div>';
const has=i=>savedFiles.includes(i), likes=i=>(members[i]||[]).includes(0),saved=i=>(members[i]||[]).length>0;
function row(i,kind='',end='',action='play'+i){
 const [t,s,d]=data[i],unavailable=offline&&!has(i);
 return '<div class="item" style="opacity:'+(unavailable?.48:1)+'">'+btn(action,art(i,46)+txt(t,(has(i)?'<span class="accent">'+ic('@download',14)+'</span> ':'')+s+' · '+d+(unavailable?' · Online only':'')),'item fill '+kind)+(end||hit('more','menu'+i,'More for '+t,20,'end'))+'</div>'
}
const rows=arr=>arr.map(i=>row(i)).join('');
function entry(i,t,s,act,end=''){
 return btn(act,(typeof i=='string'?'<span class="big" style="background:#292929;color:var(--accent);width:50px;height:50px;border-radius:5px">'+ic(i,25)+'</span>':art(i,50))+txt(t,s)+end,'item')
}
const card=(i,t,s,a,mix=false)=>btn(a,art(i,148)+'<b style="--band:'+pal[i][0]+'">'+t+'</b><small>'+s+'</small>','card'+(mix?' mix':''),'Open '+t);
const strip=html=>'<div class="strip">'+html+'</div>';
function dock(){
 return '<div class="dock"><div class="mini">'+btn('page4',art(current,old?32:42)+txt(...data[current].slice(0,2)),'line fill','Open player')+hit(paused?'play':'pause','pause',paused?'Play':'Pause')+hit('next','next','Next song')+track()+'</div><div class="tabs">'+['Home','Search',old?'Library':'Your Library'].map((t,i)=>btn('page'+i,ic(['home','search','library'][i],23,i===tab&&i===0)+t,i===tab?'active':'')).join('')+'</div></div>'
}
function home(){
 const top=offline?'<div class="chips">'+profile()+pill('All','page0',true)+'</div>'+title('Your downloads')+strip(savedFiles.map(i=>card(i,...data[i].slice(0,2),'play'+i)).join('')):chips(['All','Relax','Energize','Workout','Focus'],old?0:mood,profile());
 const tiles='<div class="duo">'+lists.map((t,i)=>btn('list'+i,art(i-1,old?56:50)+'<strong>'+t+'</strong>','tile')).join('')+'</div>';
 const mixes=title('Made for you')+strip(['On repeat','Discover','Your mix','New finds'].map((t,i)=>card([4,8,1,2][i],t,['Your most played songs','New picks for this week','Sora Vale and more','Just added to your rotation'][i],'mix'+i,true)).join(''));
 const speed=title('Speed dial')+'<div class="grid">'+numbers.slice(0,9).map(i=>btn('play'+i,art(i,106)+'<b>'+data[i][0]+'</b><small>'+data[i][1]+'</small>','card')).join('')+'</div>';
 const shelf=(t,a)=>title(t)+strip(a.map(i=>card(i,...data[i].slice(0,2),'play'+i)).join(''));
 const more=title('Pick of the day')+row(3)+shelf('Listen later',[7,3,2])+shelf('Recently played',[9,3,6,5,8])+
 ['Your week','Your month'].map((t,i)=>'<div class="box line">'+ic('stats',24)+txt(t,i?'1,438 min · 117 artists':'326 min · 93 songs')+'</div>').join('');
 if(mood&&!old&&!offline)return top+shelf(['','Relax','Energize','Workout','Focus'][mood]+' mixes',[mood,6,8])+shelf('Recommended songs',[4,1,0]);
 return top+tiles+(old||v()?speed+more+mixes:mixes+speed+more)+shelf('New from artists you follow',[11,0,1])+shelf('Quick picks',[5,6,7])+title('Your playlists')+strip(lists.slice(1).map((t,i)=>card(i,t,'Playlist','list'+(i+1))).join(''))
}
function search(){
 const field='<label class="field white">'+ic('search')+'<input aria-label="Search music" placeholder="What do you want to listen to?" value="'+esc(query)+'" '+(old?'readonly':'')+'>'+(query?hit('@close','clear','Clear search',18,'end'):'')+'</label>';
 const top=head('Search')+field;
 if(!query.trim())return top+title('Recent searches')+['Blue','Sora Vale','First Train'].map((t,i)=>btn('query'+i,ic('@time',19)+t,'action')).join('')+title('Browse all')+'<div class="duo">'+['Focus','Indie','Workout','Chill','Electronic','Jazz'].map((t,i)=>btn('browse'+i,t+'<span style="transform:rotate(18deg)">'+art(i,58)+'</span>','tile')).join('')+'</div>';
 let f=Number(filter)||0;
 const line=chips(['All','Songs','Artists','Albums','Playlists','Videos'],old?0:f);
 const match=s=>s.toLowerCase().includes(query.toLowerCase().trim()), found=numbers.filter(i=>match(data[i].join(' '))), local=found.filter(has);
 const list=lists.map((t,i)=>match(t)?entry(i-1,t,'Your playlist','list'+i):'').join('');
 const here=(list||local.length)?group('In your library')+list+rows(local):'';
 const topHit=found.length?group('Top result')+'<div class="box">'+row(found[0])+'<div class="line">'+pill('Play','play'+found[0],true)+pill('Radio','Radio')+'</div></div>':'';
 const artists=[...new Set(found.map(i=>data[i][1]))].map(t=>entry('user',t,'Artist','Artist')).join('');
 if(offline)return top+(old?line+'<div class="box">Search did not work. No internet connection.<br><br>Try again</div>':here+'<div class="msg">'+(here?'Only matches on this phone are shown.':'No local matches. Try another title or artist.')+' '+btn('page8','Browse downloads','accent')+'</div>');
 if(!old&&f)return top+line+([null,rows(found),artists,found.map(i=>entry(i,data[i][0],data[i][1]+' · Album','Album')).join(''),list,rows(found.filter(i=>i===10))][f]||'<p class="sub">No matches in this category.</p>');
 return top+line+(!old&&v()?topHit+here:here+(old||!local.includes(found[0])?topHit:''))+
 (found.length?group('Songs')+rows(old?found:found.filter(i=>!local.includes(i)))+group('Albums')+strip(found.map(i=>card(i,data[i][0],data[i][1],'Album')).join(''))+group('Artists')+artists+group('Videos')+row(found[0]):here?'':'<div class="box">No matches in this sample.</div>')
}
function library(){
 const f=old?1:Number(filter==='tools'?0:filter||options[2]||0), top=head('Your Library',hit('search','page1','Search',22)+hit('plus','Create','Create',25,'end'));
 const tools=entry('stats','Your stats','326 minutes this week','Stats')+entry('@time','Listen later','7 items','Listen later')+entry('save','Bookmarks','3 moments','Bookmarks');
 const extra=entry('@hide','Hidden','2 songs','Hidden')+entry('time','Recently deleted','1 playlist','Recently deleted');
 const downloads=entry('@download','Downloads',old?'7 songs · 3 downloading':'7 songs ready · '+(offline?'3 waiting':'3 downloading'),'page8');
 const liked=entry(-1,'Liked Songs','Playlist · 126 songs','list0');
 const mine=lists.slice(1).map((t,i)=>[i,t,i===2?'Playlist · 4 downloaded':i===0?'Playlist · 7 of 10 downloaded':'Playlist · '+(i+3)*4+' songs','list'+(i+1)]);
 const albums=[[7,'First Train','Album · Kellan Bay','Album'],[8,'Golden Gate','Album · Arlo & June','Album']],artists=[[0,'Sora Vale','Artist','Artist'],[1,'Atlas June','Artist','Artist']];
 if(old)return top+'<div class="line"><div class="fill">'+chips(['Playlists','Songs','Albums','Artists'],0)+'</div>'+ic('grid')+'</div>'+strip(mine.slice(0,2).map(([i,t])=>'<div class="center" style="padding-bottom:12px">'+art(i,96)+'<small>'+t+'</small></div>').join(''))+liked+downloads+tools+'<div class="between">'+group('Your playlists')+'<small>↕ Your order</small></div>'+mine.map(a=>entry(...a)).join('')+extra;
 mine[0][2]='Pinned · 7 of 10 downloaded';mine[1][2]='Pinned · Playlist'; const items=[ [mine[0],mine[1],albums[0],mine[2],artists[0],...mine.slice(3),albums[1],artists[1]],mine,[mine[0]],albums,artists,[] ][f];
 const headRow=chips(['All','Playlists','Downloaded','Albums','Artists','Songs'],f)+'<div class="between">'+btn('Sort',ic('sort',16)+' &nbsp;'+(f?'Your order':'Recents'),'sub')+btn('tools','Library tools','sub')+hit(grid?'list':'grid','grid','Switch layout',20,'end')+'</div>';
 if(filter==='tools')return top+back('Library tools','filter0')+downloads+tools+extra;const content=grid?'<div class="grid">'+items.map(([i,t,s,a])=>btn(a,art(i,105)+'<b>'+t+'</b><small>'+s+'</small>','card')).join('')+'</div>':items.map(a=>entry(...a)).join('');
 return top+headRow+((f===2)?downloads+group('Partly downloaded')+content+group('Ready offline')+entry(2,'Slow mornings','Playlist · 4 songs','list3')+group('Ready to play')+rows(savedFiles):f===5?liked+rows([1,2,4,5,7]):(f<2?liked:'')+content+(f===0?group('Library tools')+downloads+tools+extra:''))
}
let which=1;
function playlist(){
 const name=lists[which],big=!old&&v(),all=which===3?[1,2,3,6]:listSongs,available=all.filter(has),items=!old&&partial?available:all;
 const header=big?'<div class="center">'+art(which-1,168,'hero')+'</div>'+title(name)+'<small>'+all.length+' songs · '+(which===3?'13':'35')+' min</small>':'<div class="line" style="margin-top:15px">'+art(which-1,96)+'<div><b class="title">'+name+'</b><small>'+all.length+' songs · '+(which===3?'13':'35')+' min</small></div></div>';
 return back('Playlist','back',btn('Edit','Edit')+hit('more','Playlist options','Playlist options'))+header+
 '<div class="icons">'+hit('@download','page8','Download status',25)+btn('Smart shuffle','✧','hit','Smart shuffle')+'<span class="fill"></span>'+hit('shuffle','Shuffle','Shuffle',24)+btn('play'+items[0],ic('play'),'big primary','Play playlist')+'</div>'+
 (old?'':btn('page8',ic('@download',16)+(which===3?' 4 of 4 ready':' 7 of 10 ready · '+(offline?'Waiting for connection':'3 downloading')),'line accent')+chips(['All songs','Downloaded'],partial?1:0))+
 '<div class="between"><div class="field fill">'+ic('search',16)+'Find in playlist</div>'+ic('sort',20)+'</div>'+rows(items)+group('Suggested songs')+row(11)+row(10)
}
const words=()=>'<div class="words"><div class="between"><b>Lyrics</b>'+ic('share',19)+'</div><p style="opacity:.5">Streetlights on the water</p><p>We follow the line</p><p style="opacity:.6">The last train is leaving<br>We’re taking our time</p></div>';
function player(){
 const [t,s,d]=data[current], heart=old||v(), up=q.concat([3,4,6,7,8]).filter(i=>!offline||has(i)).slice(0,5);
 const save=heart?btn('heart',ic('heart',28,likes(current)),'hit '+(likes(current)?'accent':''),'Like'):hit(saved(current)?'@check':'@plus','save',saved(current)?'Edit saved playlists':'Save to Liked Songs',30,saved(current)?'accent':'');
 return '<div class="now"><div class="between">'+hit('down','back','Close',22,'start')+'<div class="center"><div class="meta">PLAYING FROM</div><b>'+source+'</b></div>'+hit('more','menu'+current,'Song options',21,'end')+'</div>'+
 (lyrics&&!old?'<div style="height:372px;padding-top:24px">'+words()+'</div>':art(current,326,'hero'))+
 '<div class="between"><div class="fill"><div class="title ellipsis">'+t+'</div><small style="font-size:16px">'+s+'</small></div>'+save+'</div>'+track()+'<div class="between times"><span>1:18</span><span>'+d+'</span></div>'+
 '<div class="transport">'+hit('shuffle','Shuffle','Shuffle',24,'start')+hit('prev','prev','Previous',30)+btn('pause',ic(paused?'play':'pause',32),'big',paused?'Play':'Pause')+hit('next','next','Next',30)+hit('repeat','Repeat','Repeat',23,'end')+'</div>'+
 (old?'<div class="msg"><b class="accent">Next</b> &nbsp;'+data[up[0]][0]+'<small>Then '+up.slice(1,3).map(i=>data[i][0]).join(' · ')+'</small></div><div class="icons">'+ic('output')+'<b class="meta">UP NEXT　 LYRICS　 RELATED</b>'+ic('sleep')+'</div>':
 '<div class="icons">'+hit('output','Audio output','Audio output',21,'start')+btn('lyrics',ic('lyrics',19)+' Lyrics','line '+(lyrics?'accent':''))+hit('sleep','Sleep timer','Sleep timer')+hit('share','Share','Share')+hit('queue','page7','Open queue',25,'end')+'</div>'+btn('page7','<span class="accent">Next</span> '+txt(data[up[0]][0],'Then '+up.slice(1,3).map(i=>data[i][0]).join(' · '))+ic('queue',19),'item')+btn('Related','Related music','pick'))+
 '</div>'+(!lyrics||old?words():'')+'<div class="box"><div class="between"><b>Next in queue</b>'+btn('page7','Open queue','sub')+'</div>'+rows(up)+'</div><div class="box"><b>About the artist</b>'+entry(current,s,'Artist','Artist')+'<p class="sub">Independent songwriter and producer based on the coast.</p></div>'
}
function action(t,k,a=t,s=''){return btn(a,ic(k,21)+txt(t,s),'action')}
function menu(){
 const items=[
 ['Play','play','play'+target],['Go to album','grid'],['Go to artist','user'],['Play next','next','front','First in your queue'],['Add to queue','queue','append','After your other additions'],['Start radio','radio'],['Grow Discover from this','stats'],[likes(target)?'Remove from liked songs':'Like','heart','like'],['Add to playlist','@plus','page6'],['Hide or snooze','@hide'],[has(target)?'Remove download':'Download','@download','page8'],['Listen later','@time'],['Share','share'],['QR code','grid']];
 const order=old||v()?numbers.concat([12,13]):[8,7,3,4,10,11,12,0,2,1,5,6,13,9];
 return back('Song options','dismiss')+(old?'':entry(target,...data[target].slice(0,2),'dismiss'))+'<small>4 plays · Last played yesterday</small>'+
 order.map((i,j)=>(!old&&!v()&&[2,7,13].includes(j)?'<div class="group"></div>':'')+action(...items[i].slice(0,old?3:4))).join('')+
 (returnPage===4?'<div class="group"></div>'+['Bookmark 1:18','Share from 1:18','Sleep timer','Speed & pitch','Car mode','Private session','Show the YouTube Music page'].map((t,i)=>action(t,['save','share','sleep','@time','next','hide','radio'][i])).join(''):'')
}
function saveSheet(){
 const order=lists.map((_,i)=>i).slice(1);if(!old&&v())order.sort((a,b)=>lists[a].localeCompare(lists[b]));
 return (old?back('Add to playlist'):'<div class="between">'+btn('dismiss','Cancel')+'<b>Save to</b>'+btn('commit','Done','accent')+'</div>'+entry(target,...data[target].slice(0,2),'dismiss'))+
 action('New playlist','plus')+(old?order:[0,...order]).map(i=>old?action(lists[i],(members[target]||[]).includes(i)?'check':'library'):entry(i-1,lists[i],i?'Playlist':'On this phone','pick'+i,draft.includes(i)?'<span class="accent">'+ic('@check',24)+'</span>':'<span style="border:1.5px solid #999;border-radius:50%;width:21px;height:21px"></span>')).join('')
}
function queue(){
 const previous=group('Played before')+past.map(i=>row(i,'','','again'+i)).join('');
 const top='<div class="between">'+btn('Edit','Edit')+'<b>Queue</b><div class="line">'+btn('back','Done')+hit('plus','Save queue','Save as playlist',20,'end')+'</div></div>';
 const modes='<div class="between">'+pill('Shuffle','Shuffle')+pill('Repeat off','Repeat')+(old?'':pill('Sleep timer','Sleep timer'))+'</div>';
 const now=group('Now playing')+row(current,'accent')+'<small>Ends at 10:16</small>';
 return top+(old?previous:v()?'':chips(['Up next','History'],historyOpen?1:0))+(!old&&!v()&&historyOpen?previous:now+
 (old?'':modes)+'<div class="between">'+group(old?'Next from your queue':'Added by you')+btn('Sort','Sort','sub')+btn('empty','Clear','sub')+'</div>'+
 (q.length?q.map((i,j)=>row(i,'',old?'':hit(j?'up':'down','move'+j,j?'Move up':'Move down',18,'end'))).join(''):'<small>No songs added. Playback continues below.</small>')+
 action('Set this queue aside','queue')+group('Next from '+source)+rows([3,4,6,7,8])+(old?modes:v()?previous:''))
}
function downloads(){
 const status=offline?'Waiting for a connection':'Downloading · Keep the app open';
 const listView=!old&&!Number(filter||v()),active='<div class="between"><b>'+(old?'Downloading':status)+'</b>'+btn('Cancel all','Cancel all','sub')+'</div>';
 return back('Downloads')+(old?group('Downloading')+'<div class="between">'+art(4,42)+'<div class="fill">Blue in Motion'+track(60)+'</div>ϟ '+ic('close')+'</div><small>2 more waiting</small><small>'+status+'</small>':
 title('7 songs ready')+'<div class="box">'+active+track(70)+'<div class="between"><small>Night drive · 7 of 10</small>'+btn('info','Details','accent')+'</div>'+(info?row(4)+'<small>Whole file · 60% · 2 waiting</small>':'')+'</div>')+
 '<div class="between"><small>7 songs · 24 MB</small>'+btn('Storage','Storage','accent')+'</div>'+
 (old?'':chips(['Lists','Songs'],listView?0:1))+
 '<div class="between"><div class="field fill">'+ic('search',17)+'Find in downloads</div>'+ic('sort',18)+'</div><div class="icons">'+pill('Play','play0',true)+pill('Shuffle','Shuffle')+'</div>'+
 (listView?group('Partly downloaded')+entry(0,'Night drive','7 of 10 ready · '+(offline?'Paused':'3 downloading'),'list1')+group('Ready offline')+entry(2,'Slow mornings','Playlist · 4 of 4 songs','list3')+entry(7,'First Train','Album · 3 of 3 songs','Album')+group('Recently downloaded')+rows([0,1,6]):rows(savedFiles))
}
let info=false,downloadsFrom=2;
const views=[home,search,library,playlist,player,menu,saveSheet,queue,downloads],seg=(items,pick,prefix)=>items.map((t,i)=>btn(prefix+i,t,i===pick?'chosen':'')).join('');
const statusBar=()=>'<div class="status">9:41<i></i><span>'+(offline?'✈ &nbsp;':'<svg width="39" height="14" viewBox="0 0 39 14"><path fill="white" d="M0 13V9h3v4zm5 0V7h3v6zm5 0V4h3v9zm5 0V1h3v12zM22 4Q30 -2 38 4l-2 2q-6-5-12 0zm3 3q5-4 10 0l-2 2q-3-2-6 0zm3 3q2-2 4 0l-2 3z"/></svg> ' )+'<svg width="24" height="14"><rect x="1" y="2" width="20" height="10" rx="3" stroke="#aaa" fill="none"/><rect x="3" y="4" width="15" height="6" rx="1" fill="white"/></svg></span></div>';
function fit(){
 const w=$('#right').clientWidth||$('#left').clientWidth;
 document.documentElement.style.setProperty('--fit',Math.min(1,(w-2)/390,full||innerWidth<991?1:Math.max(.68,(innerHeight-147)/844)));
}

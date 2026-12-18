// Compare the actual functions embedded in index.html against the archived counts.
const fs=require("node:fs"),path=require("node:path"),assert=require("node:assert/strict");
const page=fs.readFileSync(path.join(__dirname,'..','index.html'),'utf8');
assert(!/<script[^>]+src|<link[^>]+stylesheet|<iframe|[\u0600-\u06ff]/i.test(page));
const source=page.split('<script>')[1].split('</script>')[0];
new Function(source);
const data=JSON.parse(source.split('const DATA=')[1].split(';')[0].trim());
const fn=source.slice(source.indexOf('function traceFor'),source.indexOf('const spec='));
const [replay,config]=new Function('DATA',fn+'\nreturn [replay,defaultCfg]')(data);
const seen=new Set();
for(const [k,id,stall,off,sent,expired,full,u,n] of data.rows){
 const m=replay(config(id,stall,off)).a[k];
 assert.deepEqual([m.sent,m.ex,m.ov,m.urgent,m.sent-m.urgent],[sent,expired,full,u,n],[k,id,stall,off].join('/'));
 seen.add([k,id,stall,off].join('/'));
}
assert.equal(seen.size,340);
let depthRows=0;
for(const stall of [82,96]){
 const byDepth=Array(32).fill(0);
 for(const id of Object.keys(data.traces)){
  for(let depth=1;depth<=32;depth++){
   let m=replay({...config(id,stall),depth});
   byDepth[depth-1]+=m.a[3].ov;depthRows++;
   if(depth===32)assert.equal(m.bound,m.a[3].sent);
  }
 }
 assert.deepEqual(byDepth,data.depth[stall]);
}
for(const stride of [1,200,400])for(const share of [0,25,60])for(const threshold of [20,64,100]){
 const res=replay({...config('702105',130,8),stride,share,thr:threshold,period:131},true);
 for(const h of res.snap)for(const m of h.items)assert.equal(m.sent+m.ex+m.ov+m.q.flat().length,h.idx);
}
console.log('PASS',seen.size,'board-linked rows,',depthRows,'depth inputs, 27 exploratory settings, per-event accounting');

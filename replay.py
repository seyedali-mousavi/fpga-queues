"""Transport replay on integer fabric cycles. Python 3.9+, standard library only."""
import csv, json, statistics, sys
from pathlib import Path
from collections import Counter
ROOT=Path(__file__).resolve().parent
TRACES=json.loads((ROOT/'data/traces.json').read_text())
NAMES=('FIFO16','Banked','EDF16','FIFO32')
PERIOD=17200
def release(c,phase,blocked,period=PERIOD):
    t=(c+phase)%period
    return c+max(0,blocked-t)
def events(seed,offset=0):
    for c,i,anchor,u,d in TRACES[str(seed)]['offers']:
        end=100*(anchor+(offset if offset and u else d)+1)-1
        yield c,i,end,u
def simulate(seed,stall,policy='FIFO16',urgent=0,*,depth=None,period=172,trace=None,history=False,head_rule="oldest"):
    """Skip only cycles with no offer, expiry or service. The sink edge comes before admission."""
    assert 0<=stall<period and policy in NAMES
    phase=TRACES[str(seed)]['phase']
    src=list(events(seed,urgent) if trace is None else trace)
    bank=(policy=='Banked')
    lanes=[[],[]] if bank else [[]]
    cap=depth if depth is not None else (32 if policy=='FIFO32' else 16)
    if bank:cap=8
    pos=t=possible=ex=full=peak=late=0
    delivered=[0,0]
    inf=10**14
    log=[]
    def when(at):return release(at,phase,stall*100,period*100)
    while pos<len(src) or any(lanes):
        offer=src[pos][0] if pos<len(src) else inf
        expiry=min((q[0][0]+1 for q in lanes if q),default=inf)
        t=min(offer,max(t,expiry),when(t) if any(lanes) else inf)
        assert t<inf
        room=[len(q)<cap for q in lanes]
        due=[j for j,q in enumerate(lanes) if q and q[0][0]<t]
        live=[j for j,q in enumerate(lanes) if q and j not in due]
        if live and when(t)==t:
            j=min(live,key=lambda k:lanes[k][0][1])
            if bank and head_rule=="short": j=min(live)
            if bank and head_rule=="long": j=max(live)
            d,a,i,u=lanes[j].pop(0)
            delivered[u]+=1; room[j]=True
            if history: log.append((t,i))
        for j in due:
            lanes[j].pop(0); ex+=1
            if not bank: room[j]=True
        if offer==t:
            c,i,d,u=src[pos]; pos+=1
            possible+=int(when(t+1)<=d)
            j=int(bank and d//100-t//100>64)
            if bank and not room[j]: j=1-j
            if d<t:ex+=1;late+=1
            elif not room[j]:full+=1
            else:
                q=lanes[j]
                q.append((d,pos,i,u))
                if policy=='EDF16': q.sort()
            peak=max(peak,sum(map(len,lanes)))
        t+=1
    assert sum(delivered)+ex+full==len(src)
    return dict(sent=sum(delivered),sent_normal=delivered[0],sent_urgent=delivered[1],
                expired=ex,overflow=full,peak=peak,bound=possible,late_on_offer=late,departures=log)
def verify():
    if not __debug__:raise SystemExit('Run without -O')
    rows=list(csv.DictReader((ROOT/'data/observations.csv').open()))
    pool={}
    for r in rows:
        key=(int(r['stall_us']),int(r['urgent_us']),r['queue'])
        m=simulate(r['seed'],key[0],key[2],key[1])
        for k in ('sent','sent_normal','sent_urgent','expired','overflow'):
            assert int(r[k])==m[k],(r,k,m[k])
        a=pool.setdefault(key,[])
        a.append(m['sent'])
    assert len(rows)==340 and all(len(v)==5 for v in pool.values())
    print('PASS 340 transport rows including the two sensitivity sweeps')
    depth=list(csv.DictReader((ROOT/'data/depth.csv').open()))
    assert len(depth)==320
    for r in depth:
        seed,stall=r['key'].split('/stall')
        m=simulate(seed,int(stall),depth=int(r['slots']))
        for k in ('sent','expired','overflow','peak','bound'):
            assert m[k]==int(r[k]),(r,k,m[k])
    print('PASS 320 capacity rows')
    for s in (82,96):
        for n in NAMES:
            vals=pool[s,0,n]; ds=[100*(a-b)/924 for a,b in zip(vals,pool[s,0,'FIFO16'])]
            print(s,n,sum(vals), 'gain pp / min / max',*(round(x,3) for x in (statistics.mean(ds),min(ds),max(ds))))
        for n in NAMES[:3]:
            q=[simulate(i,s,n,8) for i in TRACES]
            print(s,n,'8 us urgent delivered / arrived late',sum(r['sent_urgent'] for r in q),sum(r['late_on_offer'] for r in q))
    gaps=Counter()
    for tr in TRACES.values():
        a=tr['offers'];gaps.update(y[0]-x[0] for x,y in zip(a,a[1:]))
    print('Offer spacings in fabric cycles',dict(gaps))
    for s in [45,60,70,82,96,110,120,130]:
        q=[simulate(i,s,'FIFO32') for i in TRACES]
        print('Model only',s,'us, FIFO32 overflow / peak',sum(r['overflow'] for r in q),max(r['peak'] for r in q))
        assert not any(r['overflow'] for r in q)
if __name__=='__main__':verify()

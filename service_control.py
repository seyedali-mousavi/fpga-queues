"""Post hoc service-order sensitivity. Same two banks and admission/retirement logic."""
from replay import TRACES,simulate
for stall in (82,96):
    records={}
    for rule in ('oldest','short','long'):
        v=[simulate(s,stall,'Banked',head_rule=rule,history=True) for s in TRACES]
        totals=[sum(m[k] for m in v) for k in ('sent','sent_urgent','expired','overflow')]
        records[rule]=[dict(m['departures']) for m in v]
        reordered=sum(sum(a.get(t)!=b.get(t) for t in a.keys()|b.keys()) for a,b in zip(records['oldest'],records[rule]))
        print(stall,rule,totals,'departure edges with a changed ID or service decision',reordered)
        for a,b in zip(records['oldest'],records[rule]):
            assert sorted(a.values())==sorted(b.values())
    peaks=[simulate(seed,stall,depth=len(row['offers']))['peak'] for seed,row in TRACES.items()]
    print('Identical delivered transaction sets, per-seed unbounded FIFO peaks',peaks)

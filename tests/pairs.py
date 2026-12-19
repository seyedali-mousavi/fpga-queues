"""Audit the two primary board comparisons from the archived counters."""
import csv
from pathlib import Path

queues = ['FIFO16', 'Banked', 'EDF16', 'FIFO32']
with (Path(__file__).resolve().parents[1]/'data/observations.csv').open() as f:
    rows = list(csv.DictReader(f))
for stall in ('82', '96'):
    selected = [r for r in rows if r['stall_us']==stall and r['urgent_us']=='0']
    indexed = {(r['seed'], r['queue']): r for r in selected}
    seeds = sorted({s for s,q in indexed})
    assert len(seeds)==5 and len(indexed)==len(selected)==20
    counts = []
    for seed in seeds:
        group = [indexed[seed,q] for q in queues]
        assert len({(r['normal'], r['urgent']) for r in group})==1
        for r in group:
            assert r['source']=='board' and r['mismatches']=='0'
            assert sum(int(r[f]) for f in ('sent','expired','overflow'))==int(r['seen'])==924
            assert int(r['sent'])==int(r['sent_normal'])+int(r['sent_urgent'])
        counts.append([int(r['sent']) for r in group])
    print(stall, queues, list(map(sum,zip(*counts))), 'FIFO32 minus EDF16', [v[3]-v[2] for v in counts])

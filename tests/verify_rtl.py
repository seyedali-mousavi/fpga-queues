"""Run in a fresh directory with Vivado tools on PATH. No board or estimator required."""
from pathlib import Path
import tempfile,subprocess,sys,shutil,os
root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root))
from replay import TRACES,NAMES,simulate,events
def vectors(d,n):
    with (d/'events.txt').open('x') as offers,(d/'sends.txt').open('x') as tx,(d/'runs.txt').open('x') as runs:
        for stall in (82,96):
            for seed,v in TRACES.items():
                m=simulate(seed,stall,n,history=True)
                print(stall*100,v['phase'],441260,m['sent'],m['expired'],m['overflow'],file=runs)
                for c,i,end,u in events(seed):print(c,i,end//100,u,file=offers)
                print(-1,0,0,0,file=offers)
                for c,i in m['departures']:print(c,i,file=tx)
                print(-1,0,file=tx)
def run(n,top):
    work=top/n
    work.mkdir()
    vectors(work,n)
    shutil.copyfile(root/'rtl'/(n+'.sv'),work/'scheduler.sv')
    shutil.copyfile(root/'tests/transport_tb.sv',work/'tb.sv')
    with (work/'test.log').open('x') as log:
        for exe,args in [('xvlog',['-sv','scheduler.sv','tb.sv']),('xelab',['transport_tb','-timescale','1ns/1ps','-mt','2','-s','test']),('xsim',['test','-runall'])]:
            tool=shutil.which(exe+('.bat' if os.name=='nt' else ''))
            if not tool:raise FileNotFoundError(exe)
            proc=subprocess.Popen([tool]+args,cwd=work,stdout=log,stderr=subprocess.STDOUT)
            try:rc=proc.wait(timeout=120)
            except subprocess.TimeoutExpired:
                if os.name=='nt':subprocess.run(['taskkill','/pid',str(proc.pid),'/t','/f'],timeout=10)
                else:proc.kill()
                raise
            if rc:raise RuntimeError((n,exe,rc))
    text=(work/'test.log').read_text(errors='replace')
    if 'TRANSPORT_PASS' not in text or text.count('EDGE_MATCH ')!=10:raise RuntimeError(n)
    print(n,'PASS',text.count('EDGE_MATCH '),'traces',flush=True)
if __name__=='__main__':
    dest=Path(tempfile.mkdtemp(prefix='transport-',dir=Path.cwd()))
    print('Output',dest,flush=True)
    for n in NAMES:run(n,dest)

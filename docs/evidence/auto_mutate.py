# auto_mutate.py - automatic mutation: one operator or constant of the RTL changed at a time, each
# in its own copy, then the full regression. Needs verilator 5.054 and z3.
#   python3 docs/evidence/auto_mutate.py 180      result lines: number, result, file, line, new text
import re,random,subprocess,os,shutil,sys
R=os.path.abspath(os.path.dirname(os.path.abspath(__file__))+'/../..'); W=os.environ.get('MUT_DIR','/tmp/wm_mutants'); os.makedirs(W,exist_ok=True)
files=[l.strip() for l in open(R+'/rtl/rtl.f') if l.strip()]
ops=[(r' == ',' != '),(r' != ',' == '),(r' && ',' || '),(r' \|\| ',' && '),(r' \+ ',' - '),(r' - ',' + '),(r' >= ',' > '),(r' > ',' >= '),(r' < ',' <= '),(r"1'b1",  "1'b0"),(r"1'b0","1'b1"),(r' \? ',' ?~ ')]
c=[]
for f in files:
    L=open(R+'/'+f).read().split('\n')
    for i,l in enumerate(L):
        code=l.split('//')[0]
        if not code.strip() or re.search(r'localparam|parameter|`|^\s*(input|output)|for \(|typedef|^\s*logic',code): continue
        for a,b in ops:
            if a==' \\? ': continue
            for m in re.finditer(a,code): c.append((f,i,m.start(),m.end(),b))
        m=re.search(r"12'd(\d+)",code)
        if 'alg1_f' in f and m and int(m[1])>200: c.append((f,i,m.start(),m.end(),"12'd%d"%(int(m[1])^64)))
        m=re.search(r"13'd(\d{4})",code)
        if 'wm_exp' in f and m: c.append((f,i,m.start(),m.end(),"13'd%d"%(int(m[1])^128)))
random.seed(40); random.shuffle(c)
N=int(sys.argv[1]);print(len(c),'candidates, sampling',N,flush=True)
sel=c[:N]
from concurrent.futures import ThreadPoolExecutor
def run(k):
    f,i,s,e,b=sel[k]; d=f'{W}/m{k}'; shutil.copytree(R+'/rtl',d+'/rtl',dirs_exist_ok=True); shutil.copytree(R+'/tb',d+'/tb',dirs_exist_ok=True)
    L=open(d+'/'+f).read().split('\n'); old=L[i]; L[i]=old[:s]+b+old[e:]; open(d+'/'+f,'w').write('\n'.join(L))
    r=subprocess.run(['verilator','--binary','--timing','--assert','--timescale','1ns/1ps','-Wno-fatal','-Wno-lint','-Wno-style','+incdir+.','-f','rtl/rtl.f','-f','tb/tb.f','--top-module','tb_top','--Mdir',d+'/obj','-o','simv','-CFLAGS','-O1 -std=c++20 -fcoroutines'],cwd=d,capture_output=True,text=True)
    if not os.path.exists(d+'/obj/simv'): res='NOCOMPILE'
    else:
        try:
            o=subprocess.run([d+'/obj/simv','+TEST=all'],cwd=d,capture_output=True,text=True,timeout=150).stdout
            res='survived' if re.search('^TOTAL.*PASS',o,re.M) else ('sva' if 'SVA rule' in o else 'scoreboard' if '[SB]' in o else 'other')
        except subprocess.TimeoutExpired: res='timeout'
    shutil.rmtree(d+'/obj',ignore_errors=True)
    print(k,res,f,i+1,L[i].strip()[:110],flush=True)
with ThreadPoolExecutor(2) as p: list(p.map(run,range(N)))
print('DONE',flush=True)

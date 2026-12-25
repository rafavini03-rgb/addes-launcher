"""Gera a arte do design Pixel: loja/designs/pixel/fundo.png (parado) e
folha.png (quadros do cenario e bichos). Atualiza o loja/designs.json."""
import hashlib, json, math, random
import numpy as np
from PIL import Image

W,H=320,200; im=np.zeros((H,W,3),np.uint8)
hx=lambda s: tuple(int(s[i:i+2],16) for i in(1,3,5))
QUADROS=16
B=np.array([[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]])/16
ceu=[hx(c) for c in('#1B2A6B','#24449B','#2F66C8','#4A8FE6','#7CBBF2','#B8E2F7')]
def ret(x,y,w,h,c):
    x0,y0=max(x,0),max(y,0); im[y0:max(y+h,0),x0:max(x+w,0)]=hx(c) if isinstance(c,str) else c
def nuvem(x,y,e):
    for a,b,w,h in((0,4,28,5),(4,0,12,5),(13,-3,9,8)): ret(x+a*e,y+b*e,w*e,h*e,'#FFFFFF')
    ret(x+2*e,y+8*e,24*e,2*e,'#CFE6FA')
def picos(base,lista,cor,luz,neve):
    alt=[base]*W
    for px,py,inc in lista:
        for x in range(W): alt[x]=min(alt[x],int(py+abs(x//4*4+2-px)*inc)//3*3)
    for x in range(W):
        h=alt[x]; esq=x<min(lista,key=lambda p:abs(p[0]-x))[0]
        ret(x,h,1,H-h,luz if esq else cor)
        if neve and h<base-22: ret(x,h,1,min(9,base-22-h)+(x//4%2)*3,'#FFFFFF' if esq else '#D3E4F7')
T=6  # meia largura do bloco
tons={'agua':('#4FC3F0','#2F8FD0','#2473B4'),'areia':('#F6E3A1','#D9BC74','#BF9E58'),'grama':('#7ED957','#4FA63A','#3B862D'),'mato':('#5CC24A','#3C8D34','#2C7028'),
 'terra':('#A8703F','#8A5630','#6E4325'),'pedra':('#B4BCC8','#8A93A3','#6D7686'),'tronco':('#8A5630','#6E4325','#573219'),'folha':('#48B046','#2F8536','#216B2B'),'folha2':('#F29CC0','#D76F9F','#B95384'),'neve':('#FFFFFF','#D6E6F5','#B7CCE2'),'telha':('#F0605A','#C43C41','#9D2B34'),'parede':('#FFF1CF','#E2CB9B','#C7AD7C'),'luz':('#FFE27A','#FFE27A','#F2B93B')}
def bloco(cx,cy,tipo,alt=T):
    topo,esq,dir_=[hx(c) for c in tons[tipo]]
    for dy in range(-T//2,T//2+1):
        l=T-abs(dy)*2
        for dx in range(-l,l+1):
            X,Y=cx+dx,cy+dy
            if 0<=X<W and 0<=Y<H: im[Y,X]=topo
    for dx in range(-T,T+1):
        y0=cy+(T-abs(dx))//2
        for k in range(1,alt+1):
            X,Y=cx+dx,y0+k
            if 0<=X<W and 0<=Y<H: im[Y,X]=esq if dx<0 else dir_
def ruido(x,y): return math.sin(x*.31+1.3)*math.cos(y*.27)+.6*math.sin(x*.13-y*.19+2)+.35*math.sin(x*.7+y*.5)
N=64; OX,OY=160,112

def sorte(i,j,n): return random.Random(i*7919+j*104729+n*31)
def altura(i,j): return max(0,int(round((ruido(i,j)+.55)*2.3)))
def tem_arvore(i,j,h): return h in(2,3,4) and (i*31+j*17)%23==0

def ceu_e_serra(parado):
    for y in range(H):
        t=min(y/128,1)*(len(ceu)-1); i=min(int(t),len(ceu)-2); fr=t-i
        for x in range(W): im[y,x]=ceu[i+1] if fr>B[y%4,x%4] else ceu[i]
    if parado:
        for x,y in((18,52),(120,30),(186,70)): nuvem(x,y,1)
    nuvem(-10,86,1); nuvem(292,84,1)
    picos(118,[(30,92,.8),(78,100,.7),(196,84,.75),(236,96,.8),(292,78,.7)],'#5C7FC4','#7C9DDA',True)
    picos(130,[(56,112,.5),(140,108,.5),(262,106,.45),(330,112,.5)],'#4672B2','#5C8BC6',False)

def terreno(q):
    """q=None desenha parado; senao, o quadro q do vento e do brilho da agua."""
    for s in range(0,2*N):
        for i in range(max(0,s-N+1),min(N,s+1)):
            j=s-i; cx=OX+(i-j)*T; cy=OY+(s-24)*T//2
            if cx<-T or cx>W+T or cy<104 or cy>H+60: continue
            h=altura(i,j)
            if h==0:
                bloco(cx,cy+2,'agua',4)
                r=sorte(i,j,1)
                if r.random()<.2 and 2<cx<W-4 and 0<=cy+2<H:
                    ini,dx,dy,l=r.randrange(QUADROS),r.randint(0,3),r.randint(0,3),r.choice((2,3,4))
                    f=0 if q is None and ini%2 else 3 if q is None else (q-ini)%QUADROS
                    if 0<f<9: # nasce pequeno, cresce, anda e some
                        l=min(l,f,9-f); ret(cx-dx+f//4,cy+dy,l,1,'#C9F1FF')
                continue
            t='areia' if h==1 else('mato' if (i*7+j*13)%5==0 else 'grama') if h<5 else 'pedra' if h<6 else 'neve'
            for k in range(h): bloco(cx,cy-k*T,'terra' if k<h-1 and h<5 else('pedra' if k<h-1 else t))
            topo=cy-(h-1)*T
            # A rajada atravessa a paisagem: cada arvore balanca um pouco depois.
            v=0 if q is None else math.sin(2*math.pi*(q/QUADROS)-cx*.03)+.35*math.sin(4*math.pi*(q/QUADROS)-cx*.05)
            if tem_arvore(i,j,h):
                b1,b2=int(round(v*.9)),int(round(v*1.9))
                for k in(1,2): bloco(cx,topo-k*T,'tronco')
                f='folha2' if (i+j)%3==0 else 'folha'
                for ax,ay in((0,-T),(-T,-T//2),(T,-T//2),(0,0)): bloco(cx+ax+b1,topo-3*T+ay+T//2,f)
                bloco(cx+b2,topo-4*T,f)
            elif h in(2,3) and (i*31+j*17)%23==9:
                b=int(round(v*.8))
                for X,Y,c in((cx-1+b,topo-1,'#FFE27A'),(cx+2+b,topo,'#FFFFFF')):
                    if 0<=X<W-1 and 0<=Y<H: ret(X,Y,2,1,c)

def cena(q):
    ceu_e_serra(q is None)
    if q is None:
        ret(246,26,30,30,'#FFE27A'); ret(250,22,22,38,'#FFE27A'); ret(242,30,38,22,'#FFE27A'); ret(250,30,22,22,'#FFF6C9')
        for dx,dy,w,h in((259,10,4,7),(259,65,4,7),(230,39,7,4),(285,39,7,4)): ret(dx,dy,w,h,'#FFE27A')
    terreno(q)
    return im.copy()

# ---- Bichos, em letras: cada letra e uma cor ----
CORES={'.':None,'b':'#FFFFFF','c':'#CFE0F2','k':'#2A2440','a':'#FFB02E','v':'#E8564F','z':'#3565C9','Z':'#7FB0FF','p':'#F7C9A9','m':'#A8703F','M':'#7A4A28','l':'#F29CC0','y':'#FFE27A','r':'#FF8DA1','n':'#6B4630'}
BICHOS={
 'gaivota':["""
b.......b
.bb...bb.
...bbb...
....ka...
.........""","""
.........
.........
bbbbbbbb.
...cbbka.
.........""","""
.........
...bbb...
.bbccbka.
b......b.
.........""","""
.........
.........
bbbbbbbb.
...cbbka.
........."""],
 'azulao':["""
z...z..
.zzzka.
..Z....
.......""","""
.......
zzzzka.
.zZz...
.z.z..."""],
 'ovelha':["""
..bbbbb....
.bbbbbbbpp.
bbbbbbbbkpp
bbbbbbbbpp.
.bcbcbcb...
..k...k....
..k...k....""","""
..bbbbb....
.bbbbbbbpp.
bbbbbbbbkpp
bbbbbbbbpp.
.bcbcbcb...
.k...k.....
.k....k....""","""
..bbbbb....
.bbbbbbb...
bbbbbbbbb..
bbbbbbbbpp.
.bcbcbcbkpp
..k...k.pp.
..k...k...."""],
 'coelho':["""
.....m.m
.....m.m
.....mmm
..mmmmkr
bmmmmmm.
.mM..mM.""","""
.....m.m
.....mmm
..mmmmkr
bmmmmmm.
.M.....M
........"""],
 'pato':["""
.....yy..
.....ykaa
y...yyy..
yyyyyyy..
.yyyyy...
C.C.C.C.C""","""
.....yy..
.....ykaa
y...yyy..
yyyyyyy..
.yyyyy...
.C.C.C.C."""],
 'borboleta':["""
l.l
lkl
l.l""","""
.l.
.k.
.l."""],
}
CORES['C']='#C9F1FF'
def sprite(txt):
    ls=txt.strip("\n").split("\n"); w=max(map(len,ls)); a=np.zeros((len(ls),w,4),np.uint8)
    for y,l in enumerate(ls):
        for x,ch in enumerate(l):
            if CORES[ch]: a[y,x]=(*hx(CORES[ch]),255)
    return a
def sol(q):
    """Disco com raios que giram entre reto e diagonal, em 4 quadros."""
    n=65; a=np.zeros((n,n,4),np.uint8); m=n//2; A=(*hx('#FFE27A'),255); C=(*hx('#FFF6C9'),255)
    for dy in range(-19,20):
        for dx in range(-19,20):
            x,y=abs(dx),abs(dy)
            if x+y<=30 and max(x,y)<=19: a[m+dy,m+dx]=C if max(x,y)<=11 else A
    def raio(ang,r0,r1,g):
        for r in range(r0*2,r1*2):
            px,py=m+math.cos(ang)*r/2,m+math.sin(ang)*r/2
            for ex in range(-g,g+1):
                for ey in range(-g,g+1):
                    X,Y=int(round(px+ex)),int(round(py+ey))
                    if 0<=X<n and 0<=Y<n: a[Y,X]=A
    for k in range(8): raio(k*math.pi/4+q*math.pi/16,24,(29,31,29,27)[(q+k*2)%4] if k%2 else (31,29,27,29)[(q+k)%4],1)
    return a
def halo():
    n=101; m=n//2; a=np.zeros((n,n,4),np.uint8)
    for y in range(n):
        for x in range(n):
            f=1-math.hypot(x-m,y-m)/m
            if f>0 and f*.85>B[y%4,x%4]: a[y,x]=(*hx('#FFF0B0'),255)
    return a
def nuvem_solta():
    global im
    antes=im; im=np.zeros((H,W,3),np.uint8); nuvem(0,3,1); r=im[:14,:28].copy(); im=antes
    al=(r.any(2)*255).astype(np.uint8); return np.dstack([r,al])

parado=cena(None)
Image.fromarray(parado).quantize(64,dither=0).resize((1920,1200),Image.NEAREST).save('loja/designs/pixel/fundo.png')

COL=4; LIN=QUADROS//COL
folha=np.zeros((LIN*H+170,COL*W,4),np.uint8)
for q in range(QUADROS): folha[q//COL*H:q//COL*H+H,q%COL*W:q%COL*W+W]=np.dstack([cena(q),np.full((H,W),255,np.uint8)])
px=0; py=LIN*H
rec={}
def guardar(nome,arrs):
    global px,py
    rec[nome]=[]
    for a in arrs:
        h,w=a.shape[:2]
        if px+w+1>COL*W: px=0; py+=30
        folha[py:py+h,px:px+w]=a; rec[nome].append([px,py,w,h]); px+=w+1
guardar('halo',[halo()]); guardar('sol',[sol(q) for q in range(4)]); guardar('nuvem',[nuvem_solta()])
for n,qs in BICHOS.items(): guardar(n,[sprite(s) for s in qs])

# ---- Por onde os bichos andam: trechos planos que nada na frente esconde ----
def tela(i,j): h=altura(i,j); return OX+(i-j)*T, OY+(i+j-24)*T//2-(h-1)*T if h else OY+(i+j-24)*T//2+4
def livre(i,j,hs):
    h=altura(i,j)
    if h not in hs or tem_arvore(i,j,h): return False
    for d in range(1,9):
        for a in range(-2,3):
            u,v=i+d+a,j+d-a
            if u<0 or v<0: continue
            g=altura(u,v)
            if max(g-h,0)>d*1.0+abs(a)*.4: return False
            if tem_arvore(u,v,g) and d<6 and abs(a)<2: return False
    return True
def trechos(hs,minimo):
    r=[]
    for eixo in(0,1):
        for a in range(N):
            b=0
            while b<N:
                ij=(lambda k:(k,a) if eixo==0 else (a,k)); ini=b
                while b<N and livre(*ij(b),hs) and altura(*ij(b))==altura(*ij(ini)): b+=1
                if b-ini>=minimo:
                    p,q=tela(*ij(ini)),tela(*ij(b-1))
                    if all(6<x<W-6 and 112<y<H-3 for x,y in(p,q)): r.append((b-ini,p,q))
                b=max(b,ini+1)
    return sorted(r,reverse=True)

# ---- Itens que se mexem por cima do cenario, de tras para a frente ----
# caminho: pontos [segundo, x, y]; parado entre dois pontos iguais; volta ao comeco no fim.
itens=[]
def item(nome,caminho,fps=0,**k): itens.append({'quadros':rec[nome],'fps':fps,'caminho':caminho,**k})
cx,cy=261,41 # centro do sol
arco=[[0,-13,5],[12,-6,0],[24,3,-3],[36,13,1],[48,3,-3],[60,-6,0],[72,-13,5]]
item('halo',[[s,cx+a-50,cy+b-50] for s,a,b in arco],luz=[.28,.95,5])
item('sol',[[s,cx+a-32,cy+b-32] for s,a,b in arco],fps=3)
for y,dur,fase in((20,170,30),(34,130,95),(50,150,10),(10,200,150)): item('nuvem',[[0,-32,y],[dur,324,y-3]],fase=fase)
for dx,dy,f in((0,0,0),(-14,7,.3),(-27,-3,.55),(-11,-9,.8)): item('gaivota',[[0,-40+dx,56+dy],[26,345+dx,38+dy],[44,345+dx,38+dy]],vira=True,fps=5,fase=f,balanco=[2,2.6])
for dx,dy,f in((0,0,20),(12,6,20.4)): item('azulao',[[0,335+dx,70+dy],[19,-30+dx,58+dy],[37,-30+dx,58+dy]],vira=True,fps=8,fase=f,balanco=[3,1.7])
def passeio(a,b,anda,descansa,w,h):
    # os pontos sao onde os pes pisam; o sprite fica acima
    A,Q=(a[0]-w//2,a[1]-h+1),(b[0]-w//2,b[1]-h+1); m=(round((A[0]+Q[0])/2),round((A[1]+Q[1])/2)); r=[[0,*A]]; s=0
    for dest,parar in((m,descansa*.6),(Q,descansa),(m,0),(A,descansa*.8)):
        s+=anda/2; r.append([round(s,1),*dest])
        if parar: s+=parar; r.append([round(s,1),*dest])
    return r
bichos=[('ovelha',(106,169),(130,181),9,7,2.5,0),('ovelha',(190,175),(172,184),8,9,2.5,5),('ovelha',(256,148),(232,160),9,6,2.5,11),
 ('coelho',(214,181),(184,196),5,4,5,2),('coelho',(190,151),(172,160),4,6,5,7),
 ('pato',(40,134),(94,161),24,5,2,0),('pato',(106,137),(58,161),21,7,2,13),('pato',(250,119),(220,134),15,6,2,4)]
for n,a,b,an,de,fps,fa in sorted(bichos,key=lambda z:max(z[1][1],z[2][1])):
    w,h=rec[n][0][2:]
    extra={'parado':2} if n=='ovelha' else {}
    if n=='pato': extra={'sempre':True}
    item(n,passeio(a,b,an,de,w,h),vira=True,fps=fps,fase=fa,**extra)
item('borboleta',[[0,134,150],[4,146,143],[7,156,151],[11,149,158],[15,134,150]],fps=7,balanco=[2,1.1],sempre=True)
item('borboleta',[[0,284,168],[5,296,160],[9,303,170],[13,284,168]],fps=7,fase=3,balanco=[2,1.3],sempre=True)

usado=max(r[1]+r[3] for v in rec.values() for r in v)
Image.fromarray(folha[:usado]).quantize(255,dither=0,method=Image.Quantize.FASTOCTREE).save('loja/designs/pixel/folha.png',optimize=True)
def arq(c):
    b=open('loja/designs/'+c,'rb').read(); return {'arquivo':c,'tamanho':len(b),'sha256':hashlib.sha256(b).hexdigest()}
J='loja/designs.json'; d=json.load(open(J)); e=next(x for x in d['designs'] if x['id']=='pixel')
e['imagem']=arq('pixel/fundo.png')
e['cenario']={'folha':arq('pixel/folha.png'),'largura':W,'altura':H,'quadros':QUADROS,'colunas':COL,'fps':6,'itens':itens}

if __name__=='__main__':
    txt=json.dumps(d,ensure_ascii=False,indent=2)
    # listas de numeros em uma linha so, para dar para ler
    import re
    txt=re.sub(r'\[[\d\s,.\-]+\]',lambda m:re.sub(r'\s+',' ',m.group()).replace('[ ','[').replace(' ]',']'),txt)
    open(J,'w').write(txt+'\n'); print(len(txt),usado,folha.shape,e['cenario']['folha']['tamanho'],e['imagem']['tamanho'])

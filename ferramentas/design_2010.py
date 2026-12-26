"""Gera a versao animada do Frutiger Aero (loja/designs/2010/folha.webp) e o
"ambiente" dele no loja/designs.json. No segundo zero, tudo esta igual ao
fundo.jpg: as mesmas formulas e os mesmos sorteios desenharam aquela imagem."""
import hashlib, json, math, re
import numpy as np, cv2
from PIL import Image
W,H=1920,1200; QW,QH=480,300
v=(np.arange(QH)+.5)/QH; u=(np.arange(QW)+.5)/QW; u,v=np.meshgrid(u,v)
mix=lambda a,b,t: np.array(a,float)*(1-t[...,None])+np.array(b,float)*t[...,None]
base=mix((4,22,58),(6,96,158),np.clip(v*1.05,0,1))+np.exp(-(((u-.62)/.55)**2+((v-.62)/.42)**2))[...,None]*np.array((10,95,120.))
rng=np.random.default_rng(2010); CORES=[(200,245,255),(150,230,255),(170,255,235)]; REF=.5
bolhas=[]
for i in range(46):
    cx=int(rng.uniform(0,W)); cy=int(H*(.25+.65*rng.beta(2.2,2))); r=int(rng.choice([9,16,26,44,70],p=[.3,.28,.22,.14,.06])); a=rng.uniform(.10,.34)*(1 if r<50 else .5)
    bolhas.append((cx,cy,r,a,i%3))

def sprite(r,cor):
    m=r+44; n=2*m+1; S=4; g=np.zeros((n*S,n*S),np.float32); c=(m*S+S//2,)*2
    cv2.circle(g,c,int((r+.5)*S),REF,-1,cv2.LINE_AA); cv2.circle(g,c,int(r*S),REF*1.9,max(1,r//14)*S,cv2.LINE_AA)
    g=cv2.resize(g,(n,n),interpolation=cv2.INTER_AREA); g=cv2.GaussianBlur(g,(0,0),1.2)+.6*cv2.GaussianBlur(g,(0,0),16)
    s=np.zeros((n,n,4),np.uint8); s[...,:3]=CORES[cor]; s[...,3]=np.clip(g*255,0,255); return s
usados=sorted({(r,c) for _,_,r,_,c in bolhas},reverse=True); LARG=1024
rec={}; blocos=[]; x,y,alt=0,QH+8,0
for k in usados:
    s=sprite(*k); n=s.shape[0]
    if x+n>LARG: x=0; y+=alt+4; alt=0
    rec[k]=[x,y,n,n]; blocos.append((x,y,s)); x+=n+4; alt=max(alt,n)
folha=np.zeros((y+alt,LARG,4),np.uint8); folha[:QH,:QW]=np.dstack([np.clip(base+np.random.default_rng(1).uniform(-.5,.5,base.shape[:2])[...,None],0,255),np.full((QH,QW),255)])
folha[:QH,QW:QW+4]=folha[:QH,QW-1:QW]; folha[QH:QH+4,:QW]=folha[QH-1:QH,:QW]
for x,y,s in blocos: folha[y:y+s.shape[0],x:x+s.shape[1]]=s
ARQ='loja/designs/2010/folha.webp'; Image.fromarray(folha).save(ARQ,lossless=True,quality=100,method=6)  # com perdas, o degradê ampliado mostra bloquinhos

# ---- Bolhas: sobem sempre na mesma velocidade. Somem no alto, reaparecem mais
# embaixo e chegam de novo ao ponto de partida bem na hora de recomecar. ----
g=np.random.default_rng(77); itens=[]
for i,(cx,cy,r,a,c) in enumerate(bolhas):
    T=round(float(g.uniform(26,46)+r*.35),1); s=float({9:95,16:85,26:75,44:60,70:45}[r]*g.uniform(.8,1.2)); d=float(g.uniform(-22,22)); n=rec[(r,c)][2]/2
    X,Y=cx-n+.5,cy-n+.5; o=round(a/REF,3)
    m=.22+.56*((i*.618)%1); M=round(T*m,1); la,lb=g.uniform(.10,.17,2)  # cada uma some em uma hora diferente
    itens.append({'quadros':[rec[(r,c)]],'soma':True,
      'caminho':[[0,X,Y],[M,round(X+2*d*m,1),round(Y-2*s*m,1)],[M,round(X-2*d*(1-m),1),round(Y+2*s*(1-m),1)],[T,X,Y]],
      'opacidade':[[0,o],[round(T*(m-la-.03),1),o],[round(T*(m-.03),1),0],[round(T*(m+.03),1),0],[round(T*(m+lb+.03),1),o],[T,o]],
      'vaivem':[round(float(g.uniform(5,14)),1),round(float(g.uniform(9,17)),1)]})
# ---- Ondas: a crista anda para um lado e volta, como agua calma ----
ondas=[]
for k,(b,amp,f,ph,cauda,cor,forca) in enumerate([(.40,.13,.85,.3,.26,(60,190,255),.42),(.52,.11,1.05,1.7,.20,(90,255,214),.30),(.63,.10,.8,2.9,.24,(120,220,255),.34),(.74,.07,1.2,.9,.16,(190,250,255),.26)]):
    ondas.append({'base':b,'altura':amp,'voltas':f,'fase':ph,'segunda':[.03,2.3,ph*2],'cauda':round(cauda/2.6,4),'fio':.0035,'cor':'#%02X%02X%02X'%cor,
      'corpo':round(forca*.8,3),'linha':round(forca*1.3*.8,3),'pontas':.35,
      'mexe':[[.55,-.5,.6,-.65][k],[31,37,27,43][k]],'sobe':[[.014,.012,.013,.010][k],[23,19,29,17][k]],'respira':[.14,[41,33,47,29][k]]})
for i in range(9):
    ondas.append({'base':round(.45+.018*i,4),'altura':round(.12-.008*i,4),'voltas':.9,'fase':round(.6+i*.07,3),'cauda':0,'fio':.0011,'cor':'#BEF0FF','corpo':0,'linha':.35,'pontas':0,
      'mexe':[.5,35],'sobe':[round(.010+.0012*i,4),25],'respira':[.18,round(39+i*.0,1)]})
b=open(ARQ,'rb').read(); J='loja/designs.json'; d=json.load(open(J)); e=next(x for x in d['designs'] if x['id']=='anos2010')
e['ambiente']={'folha':{'arquivo':'2010/folha.webp','tamanho':len(b),'sha256':hashlib.sha256(b).hexdigest()},'largura':W,'altura':H,'quadro':[QW,QH],'quadros':1,'colunas':1,'fps':1,'ondas':ondas,'itens':itens}
t=json.dumps(d,ensure_ascii=False,indent=2); t=re.sub(r'\[[\d\s,.\-]+\]',lambda m:re.sub(r'\s+',' ',m.group()).replace('[ ','[').replace(' ]',']'),t)
open(J,'w').write(t+'\n'); print(folha.shape,len(b),len(t))

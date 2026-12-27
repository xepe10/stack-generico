from PIL import Image, ImageDraw, ImageFont
import math
S=3
W,H=1800,1220
img=Image.new('RGB',(W*S,H*S),'white'); d=ImageDraw.Draw(img)
F='/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf'
FB='/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf'
def font(sz,b=False): return ImageFont.truetype(FB if b else F,int(sz*S))
def twidth(t,f):
    bb=d.textbbox((0,0),t,font=f); return (bb[2]-bb[0])/S
def box(x,y,w,h,title,lines,fill='#ECECFF',outline='#9370DB',tsize=24,lsize=20):
    d.rounded_rectangle([x*S,y*S,(x+w)*S,(y+h)*S],radius=8*S,fill=fill,outline=outline,width=2*S)
    ft=font(tsize,True); fl=font(lsize)
    total=(tsize*1.3 if title else 0)+len(lines)*lsize*1.35
    cy=y+(h-total)/2
    if title:
        d.text(((x+(w-twidth(title,ft))/2)*S,cy*S),title,font=ft,fill='#1a1a2e'); cy+=tsize*1.3
    for l in lines:
        d.text(((x+(w-twidth(l,fl))/2)*S,cy*S),l,font=fl,fill='#1a1a2e'); cy+=lsize*1.35
def group(x,y,w,h,label):
    d.rectangle([x*S,y*S,(x+w)*S,(y+h)*S],fill='#FFFFDE',outline='#AAAA33',width=2*S)
    f=font(22)
    d.text(((x+16)*S,(y+10)*S),label,font=f,fill='#333300')
def poly(pts,label=None,dashed=False,color='#333333',lseg=None,loff=(0,-30),both=False,end=True):
    def seg(a,b,dash):
        if not dash:
            d.line([a[0]*S,a[1]*S,b[0]*S,b[1]*S],fill=color,width=2*S); return
        L=math.hypot(b[0]-a[0],b[1]-a[1]); n=max(int(L/14),1)
        for i in range(0,n,2):
            p=i/n;q=min((i+1)/n,1)
            d.line([(a[0]+(b[0]-a[0])*p)*S,(a[1]+(b[1]-a[1])*p)*S,(a[0]+(b[0]-a[0])*q)*S,(a[1]+(b[1]-a[1])*q)*S],fill=color,width=2*S)
    for a,b in zip(pts,pts[1:]): seg(a,b,dashed)
    def head(t,f):
        ang=math.atan2(t[1]-f[1],t[0]-f[0]); s=14
        p=[t,(t[0]-s*math.cos(ang-0.4),t[1]-s*math.sin(ang-0.4)),(t[0]-s*math.cos(ang+0.4),t[1]-s*math.sin(ang+0.4))]
        d.polygon([(a*S,b*S) for a,b in p],fill=color)
    if end: head(pts[-1],pts[-2])
    if both: head(pts[0],pts[1])
    if label:
        a,b=(pts[lseg],pts[lseg+1]) if lseg is not None else (pts[0],pts[-1])
        f=font(19); lines=label.split('\n')
        mx=(a[0]+b[0])/2+loff[0]; my=(a[1]+b[1])/2+loff[1]
        ws=[twidth(l,f) for l in lines]; mw=max(ws); lh=24
        d.rectangle([(mx-mw/2-6)*S,(my-4)*S,(mx+mw/2+6)*S,(my+lh*len(lines)+3)*S],fill='white',outline='#bbbbbb')
        for i,l in enumerate(lines):
            d.text(((mx-ws[i]/2)*S,(my+i*lh)*S),l,font=f,fill='#222222')

cols=[30,330,630,930,1230,1530]; bw=240
# people
box(cols[1],20,bw,90,'Personal del bar',['fotos y mensajes de corte'],fill='#f5f5ff')
box(cols[4],20,bw,90,'Dueño del negocio',['WhatsApp + dashboard'],fill='#f5f5ff')
# team
group(20,195,1760,575,'Equipo de agentes de Barmin: cada uno captura, procesa y propone')
ay=280; ah=170
box(cols[1],ay,bw,ah,'WhatsApp',['centro de mensajería','({gateway_whatsapp})'])
box(cols[2],ay,bw,ah,'Caja',['cierres de turno,','ingresos del bar,','cuadre de efectivo'])
box(cols[3],ay,bw,ah,'Analítica',['solo consolida y reporta','(lotes de jueves y lunes)'])
box(cols[4],ay,bw,ah,'Barmin CEO',['orquestador para el dueño:','enruta solicitudes, reenvía lotes,','chequeo semanal de respaldo','del POS'])
cy2=520; bh=200
box(cols[0],cy2,bw,bh,'Facturación',['DTE/FEL emitidas','y recibidas'])
box(cols[2],cy2,bw,bh,'Inventario',['existencias, mínimos,','compras, alertas de reposición,','licor de la noche'])
box(cols[3],cy2,bw,bh,'Bancos',['cuentas bancarias, conciliaciones','y puente banco→{app_finanzas}'])
box(cols[4],cy2,bw,bh,'{app_finanzas}',['(si el cliente la usa)'],fill='#f5f5ff')

# database
group(20,800,1760,400,'Base de datos Supabase propia del negocio (una por cliente)')
box(260,880,560,200,'Línea base de Barmin',['tablas mínimas de cada agente','(lo único versionado centralmente)'],fill='#E8F4EA',outline='#4c9a5f')
box(980,880,560,200,'Extensiones del cliente',['cada agente propone y aplica directamente','los cambios de esquema que necesite','su cliente'],fill='#E8F4EA',outline='#4c9a5f')
poly([(820,980),(980,980)],'se personaliza',loff=(0,-40))
f=font(20)
note='Qué esquemas guarda o lee cada agente: ver la matriz agente-tablas de la sección 4.k.'
d.text(((W-twidth(note,f))/2*S,1135*S),note,font=f,fill='#333333')


# people -> agents
poly([(cols[1]+bw/2,110),(cols[1]+bw/2,ay)])
poly([(cols[4]+bw/2-60,110),(cols[4]+bw/2-60,ay)],'solicitudes y\naprobaciones',both=True,loff=(-95,-62))
poly([(cols[4]+bw/2+60,ay),(cols[4]+bw/2+60,110)],'lotes',loff=(45,-55))
# agent flows
m=ay+ah/2
poly([(cols[1]+bw,m),(cols[2],m)],'fotos de corte',loff=(0,-122))
poly([(cols[2]+bw,m),(cols[3],m)],'ventas',loff=(0,-122))
poly([(cols[3]+bw,m),(cols[4],m)],'lotes',loff=(0,-122))
# inventario -> analitica (up)
poly([(cols[2]+bw/2+40,cy2),(cols[2]+bw/2+40,ay+ah+45),(cols[3]+bw/2,ay+ah+45),(cols[3]+bw/2,ay+ah)],'licor al costo',lseg=1,loff=(0,-28))
# bancos -> app de finanzas
poly([(cols[3]+bw,cy2+bh/2),(cols[4],cy2+bh/2)],'puente\nbanco→{app_finanzas}',loff=(0,-125))

img.save('16_agentes_multirrol.png')

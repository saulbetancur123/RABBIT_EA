//+------------------------------------------------------------------+
//|                                        RABBIT_EA_v5_13.mq5      |
//|  Expert Advisor para MetaTrader 5 - XAUUSD (oro), pensado para M1 |
//|  Ultima version. Todo lo de la v5.10 mas:                         |
//|                                                                   |
//|  v5.11  En el probador sin modo visual no crea panel, temporizador|
//|         ni dibujos, y calcula con 600 velas: pruebas mucho mas    |
//|         rapidas. En el grafico real funciona igual que la v5.10.  |
//|  v5.12  Entrada InpT_Mezcla: el tipo 1 cierra en su TP y los      |
//|         tipos 2 y 3 siguen sin TP (break even / trailing / SP1).  |
//|  v5.13  Filtros de tendencia para el probador:                    |
//|         - InpT_ADX: ADX(14) en M15 minimo, con DI a favor del SP1 |
//|         - InpT_HTF: precio y EMA50 de H1 a favor del SP1          |
//|         - InpT_FiltroSP2: solo con el SP2 a favor                 |
//|         - InpT_FiltroLateral: no opera si el tramo anterior fue   |
//|           lateral                                                 |
//|  Ver README.md y CHANGELOG.md para el detalle y los resultados    |
//|  de las pruebas con ticks reales.                                 |
//+------------------------------------------------------------------+
#property copyright "Saul Betancur 2026"
#property version   "5.13"
#property description "RABBIT_EA v5 - tramos SP1/SP2 (SuperTrend), escalones, 3 tipos de trade y panel"

#include <Trade\Trade.mqh>
CTrade trade;

//=== Inputs (casi todo se maneja desde el panel) ===================
input group "=== General ==="
input ulong  InpMagic      = 123456;  // Magic Number
input double InpPipSize    = 0.0;     // Tamano de 1 pip en precio (0 = auto; oro = 0.10)
input int    InpDrawBars   = 300;     // Velas a dibujar (SP1, SP2, media, cajones)
input bool   InpResetPanel = false;   // Restaurar el panel a los valores por defecto
input int    InpFont       = 8;       // Tamano de letra del panel
input int    InpSlippage   = 30;      // Desviacion maxima (puntos)
input int    InpSrvNY      = 7;       // Horas que el servidor va adelante de Nueva York (IC Markets = 7)

input group "=== PROBADOR DE ESTRATEGIAS (solo se usan en el probador) ==="
input bool   InpTesterOverride = true;  // En el probador usar estos valores en vez del panel
input bool   InpT_ModoTest     = true;  // Modo test (escalera)
input double InpT_DistPips     = 3;     // Distancia de escalon (pips)
input int    InpT_Tipos        = 1;     // Tipos de trade activos (1 = solo scalping, 3 = los tres)
input double InpT_TP           = 0;     // TP fijo USD por posicion (0 = sin TP)
input double InpT_BE           = 2;     // Break even: activar en +USD (0 = sin BE)
input double InpT_BELock       = 0;     // Break even: asegurar USD
input double InpT_TrailStart   = 3;     // Trailing: activar en +USD (0 = sin trailing)
input double InpT_TrailDist    = 2;     // Trailing: distancia USD detras del maximo
input double InpT_StopUSD      = 10;    // Riesgo por posicion USD (stop en el SP1)
input double InpT_MaxLot       = 0.05;  // Lote maximo
input double InpT_MetaDia      = 200;   // Meta diaria USD (0 = sin meta)
input double InpT_StopDia      = 200;   // Stop diario USD (0 = sin stop)
input double InpT_Canasta      = 0;     // Stop de canasta USD (0 = sin)
input int    InpT_HoraInicio   = -1;    // Hora inicio Colombia (-1 = todo el dia)
input int    InpT_Horas        = 4;     // Duracion de la franja (horas)
input bool   InpT_Mezcla       = false; // Mezcla: tipo 1 cierra en el TP, tipos 2 y 3 sin TP (corren con BE/trailing)
input double InpT_ADX          = 0;     // Filtro ADX(14) M15 minimo (0 = sin filtro)
input int    InpT_HTF          = 0;     // Filtro tendencia H1 con EMA50 (0 = no, 1 = si)
input bool   InpT_FiltroSP2    = false; // Solo operar con SP2 a favor
input bool   InpT_FiltroLateral= false; // No operar si el tramo anterior fue lateral

#define PFX    "HG5_"
#define NOLOCK -1.0e9
#define COLW   200
#define GAP    6
#define ROWH   21
#define CELLH  19
#define TOPY   46

#define C_ON   C'0,190,70'
#define C_OFF  C'105,105,105'
#define C_LBL  C'80,80,80'
#define C_HEAD C'30,144,255'
#define C_BOX  C'30,30,30'

//=== Tipos de widget ===============================================
#define WK_TOG  0   // boton "LABEL : ON/OFF"
#define WK_FLAG 1   // boton con texto fijo, verde si activo
#define WK_SEL  2   // boton tipo radio (V[pid]=onv)
#define WK_EDIT 3   // casilla editable
#define WK_LBL  4   // etiqueta fija
#define WK_DYN  5   // etiqueta dinamica
#define WK_ACT  6   // boton de accion
#define WK_HEAD 7   // cabecera azul

#define F_NUM  0
#define F_USD  1
#define F_PCT  2
#define F_HORA 3
#define F_INT  4
#define F_USDP 5
#define F_USDN 6

#define D_LOT    1
#define D_PIPS   2
#define D_MAXBAL 3

#define A_TIPO    1
#define A_CL_LOSS 2
#define A_CL_WIN  3
#define A_TR_UP   4
#define A_TR_DN   5
#define A_HI_UP   6
#define A_HI_DN   7
#define A_HI_RST  8
#define A_CL_ALL  9

//=== Bloque de parametros por tipo de trade ========================
#define T_ON     0
#define T_N      1
#define T_SGA    2
#define T_SGB    3
#define T_SLT    4
#define T_BE_ON  5
#define T_BEA    6
#define T_BEB    7
#define T_AS_ON  8
#define T_ASA    9
#define T_ASB    10
#define T_ASC    11
#define T_PF     12
#define T_PAR_ON 13
#define T_PARA   14
#define T_PARP   15
#define T_CNT    16

//=== Registro de parametros (persisten en Variables Globales) ======
#define MAXP 220
double V[MAXP];
double VDef[MAXP];
string VKey[MAXP];
int    NP=0;

int P_ON,P_SHOW_PAR,P_SHOW_EST,P_SHOW_TR,P_SHOW_HI;
int P_VER_MENOR,P_SP1_ATR,P_SP1_MULT,P_PMIN_ON,P_PMIN_A,P_PMIN_B,P_VER_ZONA,P_ZONA,P_FILT_ZONA;
int P_VER_MAYOR,P_SP2_ATR,P_SP2_MULT,P_FILT_MAYOR,P_VER_ORO,P_FILT_ORO,P_PIPS_ORO;
int P_Q1_ON,P_Q1_N,P_Q2_ON,P_Q2_N,P_EXIT1,P_EXIT2,P_SOLO_ESC,P_TEST,P_TEST_DIST,P_TPF_ON,P_TPF,P_VER_LIN,P_RET_ON,P_RET_PCT;
int P_VC_ON,P_VC_PIPS,P_VC_MAX,P_VC_FAV,P_VC_CON,P_VC_DIST;
int P_VF_ON,P_VF_PIPS,P_VF_MAX,P_VF_FAV,P_VF_CON,P_VF_DIST;
int P_VER_NIV,P_MAX_TRAMO,P_MAX_OPEN,P_BE_NOC,P_DESDE_ON,P_DESDE_N,P_MAX_AL,P_MAX_CO,P_MAXV_AL,P_MAXV_CO;
int P_LAT_ON,P_VER_CAJ,P_LAT_VELAS,P_LAT_AV,P_LAT_EF,P_HIST;
int P_T[3];
int P_MED_ON,P_MED_TIPO,P_MED_LEN,P_MED_SUAV,P_MED_SIZE,P_MED_GRAD,P_MED_COLG,P_MED_PUNTOS,P_MED_GRIS;
int P_LOT_SP1,P_SP1_BUF,P_LOTE,P_STOP_USD,P_TP_OC,P_SL_OC,P_MAX_SPR,P_CAP,P_CAP_PCT,P_CA_ON,P_CA_A,P_CA_B,P_HORA,P_MAX_DD,P_PROF_DIA;
int P_CL_PCT,P_CL_USD,P_TR_ROWS,P_HI_ROWS;
int P_MAXLOT,P_HOR_ON,P_HOR_A,P_HOR_B,P_CANASTA;

int Reg(string key,double def)
{
   VKey[NP]=key; VDef[NP]=def; V[NP]=def; NP++;
   return NP-1;
}

string GVName(string key) { return "HG5_"+(string)InpMagic+"_"+key; }
void   SaveP(int i)       { GlobalVariableSet(GVName(VKey[i]),V[i]); }

void RegType(int t,double on,double n,double sga,double sgb,double slt,double beon,double bea,double beb,
             double ason,double asa,double asb,double asc,double pf,double paron,double para,double parp)
{
   string k="t"+IntegerToString(t)+"_";
   P_T[t]=Reg(k+"on",on);
   Reg(k+"n",n); Reg(k+"sga",sga); Reg(k+"sgb",sgb); Reg(k+"slt",slt);
   Reg(k+"beon",beon); Reg(k+"bea",bea); Reg(k+"beb",beb);
   Reg(k+"ason",ason); Reg(k+"asa",asa); Reg(k+"asb",asb); Reg(k+"asc",asc);
   Reg(k+"pf",pf); Reg(k+"paron",paron); Reg(k+"para",para); Reg(k+"parp",parp);
}

void RegisterAll()
{
   NP=0;
   P_ON=Reg("on",0); P_SHOW_PAR=Reg("showpar",1); P_SHOW_EST=Reg("showest",1); P_SHOW_TR=Reg("showtr",1); P_SHOW_HI=Reg("showhi",1);
   // columna 1
   P_VER_MENOR=Reg("vmenor",1); P_SP1_ATR=Reg("sp1atr",10); P_SP1_MULT=Reg("sp1mult",1);
   P_PMIN_ON=Reg("pminon",0); P_PMIN_A=Reg("pmina",10); P_PMIN_B=Reg("pminb",10);
   P_VER_ZONA=Reg("vzona",0); P_ZONA=Reg("zona",10); P_FILT_ZONA=Reg("fzona",0);
   P_VER_MAYOR=Reg("vmayor",1); P_SP2_ATR=Reg("sp2atr",10); P_SP2_MULT=Reg("sp2mult",5);
   P_FILT_MAYOR=Reg("fmayor",0); P_VER_ORO=Reg("voro",0); P_FILT_ORO=Reg("foro",0); P_PIPS_ORO=Reg("poro",30);
   P_Q1_ON=Reg("q1on",0); P_Q1_N=Reg("q1n",1); P_Q2_ON=Reg("q2on",0); P_Q2_N=Reg("q2n",1);
   P_EXIT1=Reg("exit1",1); P_EXIT2=Reg("exit2",1); P_SOLO_ESC=Reg("soloesc",0);
   P_TEST=Reg("test",1); P_TEST_DIST=Reg("testdist",3); P_TPF_ON=Reg("tpfon",1); P_TPF=Reg("tpf",5);
   P_VER_LIN=Reg("vlin",0); P_RET_ON=Reg("reton",0); P_RET_PCT=Reg("retpct",0);
   // columna 2
   P_VC_ON=Reg("vcon",1); P_VC_PIPS=Reg("vcpips",10); P_VC_MAX=Reg("vcmax",5); P_VC_FAV=Reg("vcfav",1); P_VC_CON=Reg("vccon",1); P_VC_DIST=Reg("vcdist",5);
   P_VF_ON=Reg("vfon",1); P_VF_PIPS=Reg("vfpips",10); P_VF_MAX=Reg("vfmax",5); P_VF_FAV=Reg("vffav",1); P_VF_CON=Reg("vfcon",1); P_VF_DIST=Reg("vfdist",5);
   P_VER_NIV=Reg("vniv",0); P_MAX_TRAMO=Reg("maxtramo",50); P_MAX_OPEN=Reg("maxopen",100); P_BE_NOC=Reg("benoc",0);
   P_DESDE_ON=Reg("desdeon",0); P_DESDE_N=Reg("desden",1);
   P_MAX_AL=Reg("maxal",2); P_MAX_CO=Reg("maxco",2); P_MAXV_AL=Reg("maxval",2); P_MAXV_CO=Reg("maxvco",2);
   P_LAT_ON=Reg("laton",0); P_VER_CAJ=Reg("vcaj",0); P_LAT_VELAS=Reg("latvelas",3); P_LAT_AV=Reg("latav",2.5); P_LAT_EF=Reg("latef",0.30); P_HIST=Reg("hist",5000);
   // columna 3: tipos de trade      on n  sga sgb slt beon bea beb ason asa asb asc  pf  paron para parp
   RegType(0,                         1, 1, 10, 25, 0,  0,   25, 2,  0,   30, 20, 10,  25, 0,    50,  50);
   RegType(1,                         1, 1, 10, 25, 0,  1,   25, 2,  1,   30, 20, 10, 100, 0,    50,  50);
   RegType(2,                         1, 1, 10, 25, 0,  1,   25, 2,  1,   50, 30, 20, 200, 0,    50,  50);
   // columna 4
   P_MED_ON=Reg("medon",0); P_MED_TIPO=Reg("medtipo",0); P_MED_LEN=Reg("medlen",5); P_MED_SUAV=Reg("medsuav",3);
   P_MED_SIZE=Reg("medsize",1); P_MED_GRAD=Reg("medgrad",5); P_MED_COLG=Reg("medcolg",1); P_MED_PUNTOS=Reg("medpts",0); P_MED_GRIS=Reg("medgris",0);
   P_LOT_SP1=Reg("lotsp1",1); P_SP1_BUF=Reg("sp1buf",0); P_LOTE=Reg("lote",0.02); P_STOP_USD=Reg("stopusd",10);
   P_TP_OC=Reg("tpoc",0); P_SL_OC=Reg("sloc",0); P_MAX_SPR=Reg("maxspr",2);
   P_CAP=Reg("cap",500); P_CAP_PCT=Reg("cappct",50); P_CA_ON=Reg("caon",0); P_CA_A=Reg("caa",5); P_CA_B=Reg("cab",1);
   P_HORA=Reg("hora",0); P_MAX_DD=Reg("maxdd",200); P_PROF_DIA=Reg("profdia",200);
   // cajas
   P_MAXLOT=Reg("maxlot",0.05); P_HOR_ON=Reg("horon",0); P_HOR_A=Reg("hora_a",7); P_HOR_B=Reg("hora_b",2); P_CANASTA=Reg("canasta",0);
   P_CL_PCT=Reg("clpct",100); P_CL_USD=Reg("clusd",0); P_TR_ROWS=Reg("trrows",8); P_HI_ROWS=Reg("hirows",10);
}

void LoadAll()
{
   for(int i=0;i<NP;i++)
   {
      string g=GVName(VKey[i]);
      if(!InpResetPanel && GlobalVariableCheck(g)) V[i]=GlobalVariableGet(g);
      else { V[i]=VDef[i]; GlobalVariableSet(g,V[i]); }
   }
}

//=== Widgets ========================================================
struct Widget
{
   string name;
   int    kind;
   int    pid;
   string label;
   int    col;     // >=0 columna de parametros; -1 barra superior; -2 caja trades; -3 caja historial
   int    row;     // fila (columnas) o y en px (cajas)
   double fx0;     // fraccion inicial (columnas) o x en px (cajas)
   double fx1;     // fraccion final (columnas) o ancho en px (cajas)
   int    fmt;
   double onv;
   color  onClr;
};
Widget WG[];
int    NW=0;
int    R[4];

//=== Estado de mercado ==============================================
double gPip=0.1;
datetime gLastBar=0;
int    gN=0;
double BH[],BL[],BC[],BO[];
datetime BT[];
double ST1[],ST2[],MA[];
int    D1[],D2[];
int    gSp1Dir=0,gSp2Dir=0,gPrev1=0,gPrev2=0;
double gSp1Line=0,gSp2Line=0;
int    gVela=0,gTramoStartIdx=0;
datetime gTramoId=0,gCurTramo=0;
int    gMedColor=0;
bool   gLateral=false;
//--- tramo
datetime gArmed=0,gBlockTramo=0;
int    gTramoEnt=0;
double gLastEsc=0;
bool   gQ1Done=false,gQ2Pending=false;
double gTramoExt=0;
//--- vela actual
datetime gVelaT=0;
int    gVF_cnt=0,gVC_cnt=0;
double gVF_last=0,gVC_last=0;
//--- control diario / protecciones
bool   gPausedDay=false;
string gPauseMsg="";
int    gDayId=-1;
double gDayStartBal=0,gMaxBal=0;
double gBasketPeak=NOLOCK;
bool   gBasketArmed=false;
datetime gStart=0;
double gStartBal=0;
int    gEntId=0;
string gMsg2="";
int    gTrOff=0,gHiOff=0;
int    gTimerCnt=0;
bool   gUI=true;
double gADXmin=0;
int    gHTF=0;
int    hADX=INVALID_HANDLE, hEMA=INVALID_HANDLE;            // false en el probador sin modo visual: sin panel ni dibujos
//--- memoria por posicion
ulong  SlTk[];
double SlPeak[],SlLock[];
bool   SlPart[];
int    NS=0;
//--- geometria de cajas
int EX=90,EY=70,EW=545,EH=86;
int TX=125,TY=0,TW=505,TH=0;
int HX=12,HY=0,HW=625,HH=0;
//--- historial
struct HRow { datetime t; int side; double vol; double net; double spr; int typ; };
HRow   HR[];
int    NH=0;

//=== Utilidades =====================================================
double SAsk() { return SymbolInfoDouble(_Symbol,SYMBOL_ASK); }
double SBid() { return SymbolInfoDouble(_Symbol,SYMBOL_BID); }

double CalcPip()
{
   if(InpPipSize>0) return InpPipSize;
   if(StringFind(_Symbol,"XAU")>=0 || StringFind(_Symbol,"GOLD")>=0) return 0.10;
   if(_Digits==3 || _Digits==5) return _Point*10.0;
   return _Point;
}

double ValuePerPrice(double lot)
{
   double tv=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE);
   double ts=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(ts<=0) return 0;
   return lot*tv/ts;
}

double LotNorm(double lot)
{
   double st=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   double mn=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double mx=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   if(st<=0) st=0.01;
   if(P_MAXLOT>0 && V[P_MAXLOT]>0 && lot>V[P_MAXLOT]) lot=V[P_MAXLOT];
   lot=MathFloor(lot/st+1e-9)*st;
   if(lot<mn) lot=mn;
   if(lot>mx) lot=mx;
   return NormalizeDouble(lot,2);
}

double LotFromRisk(double d)
{
   double vpp1=ValuePerPrice(1.0);
   if(d<=0 || vpp1<=0) return LotNorm(V[P_LOTE]);
   return LotNorm(V[P_STOP_USD]/(d*vpp1));
}

string Num(double v)
{
   string s=DoubleToString(v,3);
   while(StringLen(s)>1 && StringSubstr(s,StringLen(s)-1,1)=="0") s=StringSubstr(s,0,StringLen(s)-1);
   if(StringSubstr(s,StringLen(s)-1,1)==".") s=StringSubstr(s,0,StringLen(s)-1);
   return s;
}

string Sgn(double v) { return (v>=0?"+":"")+DoubleToString(v,2); }

string Fmt(double v,int f)
{
   if(f==F_USD)  return "$"+Num(v);
   if(f==F_USDP) return "+$"+Num(v);
   if(f==F_USDN) return "-$"+Num(v);
   if(f==F_PCT)  return Num(v)+"%";
   if(f==F_INT)  return IntegerToString((int)MathRound(v));
   if(f==F_HORA) { int m=(int)MathRound(v); return StringFormat("%02d:%02d",m/60,m%60); }
   return Num(v);
}

double ParseNum(string s,int f)
{
   if(f==F_HORA)
   {
      string p[];
      int k=StringSplit(s,':',p);
      int hh=(int)StringToInteger(k>0?p[0]:"0");
      int mm=(int)StringToInteger(k>1?p[1]:"0");
      hh=(int)MathMax(0,MathMin(23,hh)); mm=(int)MathMax(0,MathMin(59,mm));
      return hh*60+mm;
   }
   StringReplace(s,"$",""); StringReplace(s,"%",""); StringReplace(s,"+","");
   StringReplace(s,"-",""); StringReplace(s,",","."); StringReplace(s," ","");
   return StringToDouble(s);
}

string ShortDT(datetime t) { return StringSubstr(TimeToString(t,TIME_DATE|TIME_MINUTES),5); }

string DirTxt(int d) { return d>0?"ALCISTA":(d<0?"BAJISTA":"-"); }

datetime NthSunday(int y,int mon,int nth)
{
   datetime d=StringToTime(IntegerToString(y)+"."+StringFormat("%02d",mon)+".01");
   MqlDateTime m; TimeToStruct(d,m);
   int add=(7-m.day_of_week)%7;
   return d+(add+7*(nth-1))*86400;
}
bool NYDst(datetime srv)
{
   datetime ny=srv-InpSrvNY*3600;
   MqlDateTime m; TimeToStruct(ny,m);
   datetime a=NthSunday(m.year,3,2)+2*3600, b=NthSunday(m.year,11,1)+2*3600;
   return (ny>=a && ny<b);
}
datetime ColT(datetime srv) { return srv-(InpSrvNY+(NYDst(srv)?1:0))*3600; }
int ColHour(datetime srv) { MqlDateTime m; TimeToStruct(ColT(srv),m); return m.hour; }
bool HorOn() { return V[P_HOR_ON]>0.5 && (int)V[P_HOR_A]!=(int)V[P_HOR_B]; }
bool InHorario()
{
   if(!HorOn()) return true;
   int h=ColHour(TimeCurrent()), a=(int)V[P_HOR_A], b=(int)V[P_HOR_B];
   return (a<b)?(h>=a && h<b):(h>=a || h<b);
}

bool ParseCm(string cm,int &t,double &spc,double &d,string &tag)
{
   string p[];
   int k=StringSplit(cm,'|',p);
   if(k<6 || p[0]!="HG5") return false;
   t=(int)StringToInteger(p[2]); if(t<0 || t>2) t=0;
   spc=StringToDouble(p[3]); tag=p[4]; d=StringToDouble(p[5]);
   return true;
}

int EntIdOf(string cm)
{
   string p[];
   if(StringSplit(cm,'|',p)>=2 && p[0]=="HG5") return (int)StringToInteger(p[1]);
   return -1;
}

bool IsOwn()
{
   return PositionGetString(POSITION_SYMBOL)==_Symbol && PositionGetInteger(POSITION_MAGIC)==(long)InpMagic;
}

//=== Memoria por posicion ===========================================
int FindSlot(ulong tk)
{
   for(int i=0;i<NS;i++) if(SlTk[i]==tk) return i;
   return -1;
}

int Slot(ulong tk)
{
   int s=FindSlot(tk);
   if(s>=0) return s;
   ArrayResize(SlTk,NS+1); ArrayResize(SlPeak,NS+1); ArrayResize(SlLock,NS+1); ArrayResize(SlPart,NS+1);
   SlTk[NS]=tk; SlPeak[NS]=NOLOCK;
   string gl=GVName("lk"+(string)tk);
   SlLock[NS]=GlobalVariableCheck(gl)?GlobalVariableGet(gl):NOLOCK;
   SlPart[NS]=GlobalVariableCheck(GVName("par"+(string)tk));
   NS++;
   return NS-1;
}

void CleanSlots()
{
   for(int i=NS-1;i>=0;i--)
   {
      if(PositionSelectByTicket(SlTk[i])) continue;
      GlobalVariableDel(GVName("par"+(string)SlTk[i]));
      GlobalVariableDel(GVName("lk"+(string)SlTk[i]));
      int l=NS-1;
      SlTk[i]=SlTk[l]; SlPeak[i]=SlPeak[l]; SlLock[i]=SlLock[l]; SlPart[i]=SlPart[l];
      NS--;
      ArrayResize(SlTk,NS); ArrayResize(SlPeak,NS); ArrayResize(SlLock,NS); ArrayResize(SlPart,NS);
   }
}

//=== Indicadores ====================================================
void CalcST(int per,double mult,double &line[],int &dir[])
{
   int n=gN;
   ArrayResize(line,n); ArrayResize(dir,n);
   if(per<1) per=1;
   if(mult<=0) mult=0.1;
   double atr=0,up=0,dn=0;
   for(int i=0;i<n;i++)
   {
      double tr=(i==0)?BH[i]-BL[i]:MathMax(BH[i]-BL[i],MathMax(MathAbs(BH[i]-BC[i-1]),MathAbs(BL[i]-BC[i-1])));
      if(i<per) atr=(atr*i+tr)/(i+1);
      else      atr=(atr*(per-1)+tr)/per;
      double hl2=(BH[i]+BL[i])/2.0;
      double bu=hl2-mult*atr;
      double bd=hl2+mult*atr;
      if(i==0) { up=bu; dn=bd; dir[i]=1; line[i]=up; continue; }
      double pup=up,pdn=dn;
      up=(BC[i-1]>pup)?MathMax(bu,pup):bu;
      dn=(BC[i-1]<pdn)?MathMin(bd,pdn):bd;
      int d=dir[i-1];
      if(d==1 && BC[i]<pup) d=-1;
      else if(d==-1 && BC[i]>pdn) d=1;
      dir[i]=d;
      line[i]=(d==1)?up:dn;
   }
}

void CalcMA()
{
   int n=gN;
   ArrayResize(MA,n);
   double raw[];
   ArrayResize(raw,n);
   int len=(int)MathMax(1,V[P_MED_LEN]);
   int tp=(int)V[P_MED_TIPO];
   double k=2.0/(len+1.0);
   for(int i=0;i<n;i++)
   {
      if(tp==0)      raw[i]=(i==0)?BC[i]:raw[i-1]+k*(BC[i]-raw[i-1]);
      else if(tp==2) raw[i]=(i==0)?BC[i]:(raw[i-1]*(len-1)+BC[i])/len;
      else if(tp==1)
      {
         double s=0; int c=0;
         for(int j=i;j>i-len && j>=0;j--) { s+=BC[j]; c++; }
         raw[i]=s/c;
      }
      else
      {
         double s=0,w=0; int c=0;
         for(int j=i;j>i-len && j>=0;j--) { double ww=len-c; s+=BC[j]*ww; w+=ww; c++; }
         raw[i]=(w>0)?s/w:BC[i];
      }
   }
   int sm=(int)MathMax(1,V[P_MED_SUAV]);
   for(int i=0;i<n;i++)
   {
      double s=0; int c=0;
      for(int j=i;j>i-sm && j>=0;j--) { s+=raw[j]; c++; }
      MA[i]=s/c;
   }
}

int MedDirAt(int i)
{
   if(i<1 || i>=gN) return 0;
   if(V[P_MED_COLG]>0.5)
   {
      double unit=MathMax(1e-9,V[P_MED_SIZE]*gPip);
      double deg=MathArctan((MA[i]-MA[i-1])/unit)*180.0/M_PI;
      if(deg> V[P_MED_GRAD]) return 1;
      if(deg<-V[P_MED_GRAD]) return -1;
      return 0;
   }
   return (BC[i]>MA[i])?1:-1;
}

color DirClr(int d) { return d>0?clrLime:(d<0?clrRed:clrGray); }

bool IsLatSeg(int s,int e)
{
   int len=e-s+1;
   if(len<=0) return false;
   double path=0,rng=0;
   for(int i=s;i<=e;i++) { if(i>0) path+=MathAbs(BC[i]-BC[i-1]); rng+=BH[i]-BL[i]; }
   double base=(s>0)?BC[s-1]:BO[s];
   double net=MathAbs(BC[e]-base);
   double avgR=rng/len;
   double eff=(path>0)?net/path:0;
   double adv=(avgR>0)?net/avgR:0;
   if(len<V[P_LAT_VELAS]) return true;
   if(adv<V[P_LAT_AV])    return true;
   if(eff<V[P_LAT_EF])    return true;
   return false;
}

bool LoadBars()
{
   int need=(int)MathMax(200,MathMin(V[P_HIST],50000));
   int avail=Bars(_Symbol,_Period);
   if(avail<60) return false;
   int n=MathMin(need,avail);
   if(CopyHigh(_Symbol,_Period,0,n,BH)!=n) return false;
   if(CopyLow(_Symbol,_Period,0,n,BL)!=n)  return false;
   if(CopyClose(_Symbol,_Period,0,n,BC)!=n)return false;
   if(CopyOpen(_Symbol,_Period,0,n,BO)!=n) return false;
   if(CopyTime(_Symbol,_Period,0,n,BT)!=n) return false;
   gN=n;
   CalcST((int)V[P_SP1_ATR],V[P_SP1_MULT],ST1,D1);
   CalcST((int)V[P_SP2_ATR],V[P_SP2_MULT],ST2,D2);
   CalcMA();
   int k=n-2;                                   // ultima vela cerrada
   gSp1Dir=D1[k]; gSp2Dir=D2[k]; gSp1Line=ST1[k]; gSp2Line=ST2[k];
   int s=k;
   while(s>0 && D1[s-1]==gSp1Dir) s--;          // primera vela cerrada del tramo (la del quiebre)
   gTramoStartIdx=s; gTramoId=BT[s];
   gVela=(n-1)-s;                                // la vela en curso: 1 = primera tras el quiebre
   gMedColor=MedDirAt(k);
   int e=s-1;                                    // tramo anterior completo
   gLateral=false;
   if(e>=1)
   {
      int d=D1[e]; int s2=e;
      while(s2>0 && D1[s2-1]==d) s2--;
      gLateral=IsLatSeg(s2,e);
   }
   // extremo del tramo
   double ext=(gSp1Dir>0)?-DBL_MAX:DBL_MAX;
   for(int i=s+1;i<n;i++) ext=(gSp1Dir>0)?MathMax(ext,BH[i]):MathMin(ext,BL[i]);
   if(s+1<n) gTramoExt=ext;
   return true;
}

void ResetTramo()
{
   gTramoEnt=0; gLastEsc=0; gQ1Done=false; gTramoExt=0;
}

//=== Dibujo =========================================================
void Seg(string id,datetime t1,double p1,datetime t2,double p2,color c,int w)
{
   string n=PFX+"d"+id;
   if(!ObjectCreate(0,n,OBJ_TREND,0,t1,p1,t2,p2)) return;
   ObjectSetInteger(0,n,OBJPROP_COLOR,c);
   ObjectSetInteger(0,n,OBJPROP_WIDTH,w);
   ObjectSetInteger(0,n,OBJPROP_RAY_RIGHT,false);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,n,OBJPROP_BACK,true);
}

void DrawHistory()
{
   ObjectsDeleteAll(0,PFX+"d");
   if(gN<3) return;
   int from=MathMax(1,gN-MathMax(10,InpDrawBars));
   for(int i=from;i<gN;i++)
   {
      string id=IntegerToString((long)BT[i]);
      if(V[P_VER_MENOR]>0.5 && D1[i]==D1[i-1]) Seg("a"+id,BT[i-1],ST1[i-1],BT[i],ST1[i],DirClr(D1[i]),1);
      if(V[P_VER_MAYOR]>0.5 && D2[i]==D2[i-1]) Seg("b"+id,BT[i-1],ST2[i-1],BT[i],ST2[i],DirClr(D2[i]),3);
      if(V[P_MED_ON]>0.5) Seg("m"+id,BT[i-1],MA[i-1],BT[i],MA[i],DirClr(MedDirAt(i)),2);
   }
   if(V[P_VER_CAJ]>0.5)
   {
      int e=gN-2;
      while(e>=from)
      {
         int d=D1[e]; int s=e;
         while(s>0 && D1[s-1]==d) s--;
         if(IsLatSeg(s,e))
         {
            double hi=-DBL_MAX,lo=DBL_MAX;
            for(int i=s;i<=e;i++) { hi=MathMax(hi,BH[i]); lo=MathMin(lo,BL[i]); }
            string n=PFX+"dbox"+IntegerToString((long)BT[s]);
            if(ObjectCreate(0,n,OBJ_RECTANGLE,0,BT[s],hi,BT[e],lo))
            {
               ObjectSetInteger(0,n,OBJPROP_COLOR,C'70,70,90');
               ObjectSetInteger(0,n,OBJPROP_FILL,true);
               ObjectSetInteger(0,n,OBJPROP_BACK,true);
               ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
               ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
            }
         }
         e=s-1;
      }
   }
}

void HL(string id,double price,color c,ENUM_LINE_STYLE st)
{
   string n=PFX+"o"+id;
   if(!ObjectCreate(0,n,OBJ_HLINE,0,0,price)) return;
   ObjectSetInteger(0,n,OBJPROP_COLOR,c);
   ObjectSetInteger(0,n,OBJPROP_STYLE,st);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,n,OBJPROP_BACK,true);
}

void DrawOverlay()
{
   ObjectsDeleteAll(0,PFX+"o");
   if(gN<3) return;
   if(V[P_VER_ZONA]>0.5)
   {
      HL("z1",gSp1Line+V[P_ZONA]*gPip,clrSilver,STYLE_DOT);
      HL("z2",gSp1Line-V[P_ZONA]*gPip,clrSilver,STYLE_DOT);
   }
   if(V[P_VER_ORO]>0.5)
   {
      double ph=iHigh(_Symbol,PERIOD_D1,1),pl=iLow(_Symbol,PERIOD_D1,1),z=V[P_PIPS_ORO]*gPip;
      HL("g1",ph,clrGold,STYLE_DASH); HL("g2",pl,clrGold,STYLE_DASH);
      HL("g3",ph+z,clrDarkGoldenrod,STYLE_DOT); HL("g4",ph-z,clrDarkGoldenrod,STYLE_DOT);
      HL("g5",pl+z,clrDarkGoldenrod,STYLE_DOT); HL("g6",pl-z,clrDarkGoldenrod,STYLE_DOT);
   }
   if(V[P_VER_LIN]>0.5)
   {
      for(int i=PositionsTotal()-1;i>=0;i--)
      {
         ulong tk=PositionGetTicket(i);
         if(tk==0 || !IsOwn()) continue;
         bool buy=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY;
         HL("p"+(string)tk,PositionGetDouble(POSITION_PRICE_OPEN),buy?clrDodgerBlue:clrOrangeRed,STYLE_DOT);
      }
   }
   if(V[P_VER_NIV]>0.5 && gSp1Dir!=0)
   {
      if(V[P_TEST]>0.5 && gLastEsc>0)
      {
         for(int k=1;k<=3;k++) HL("n"+IntegerToString(k),gLastEsc+gSp1Dir*k*V[P_TEST_DIST]*gPip,clrAqua,STYLE_DOT);
      }
      else
      {
         double o=iOpen(_Symbol,_Period,0);
         HL("nf",o+gSp1Dir*V[P_VF_PIPS]*gPip,clrLime,STYLE_DOT);
         HL("nc",o-gSp1Dir*V[P_VC_PIPS]*gPip,clrTomato,STYLE_DOT);
      }
   }
}

//=== Widgets: creacion, pintura, colocacion =========================
void CreateW(int i)
{
   string n=WG[i].name;
   int k=WG[i].kind;
   bool isEdit=(k==WK_EDIT || k==WK_LBL || k==WK_DYN || k==WK_HEAD);
   ObjectCreate(0,n,isEdit?OBJ_EDIT:OBJ_BUTTON,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,InpFont);
   ObjectSetString(0,n,OBJPROP_FONT,"Arial");
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,n,OBJPROP_BACK,false);
   ObjectSetInteger(0,n,OBJPROP_ZORDER,10);
   ObjectSetInteger(0,n,OBJPROP_BORDER_COLOR,C'40,40,40');
   if(isEdit)
   {
      ObjectSetInteger(0,n,OBJPROP_ALIGN,ALIGN_CENTER);
      ObjectSetInteger(0,n,OBJPROP_READONLY,k!=WK_EDIT);
   }
}

int AddW(int kind,int pid,string label,int col,int row,double fx0,double fx1,int fmt=F_NUM,double onv=1,color onc=clrNONE)
{
   int i=NW;
   NW++;
   ArrayResize(WG,NW);
   WG[i].name=PFX+"w"+IntegerToString(i);
   WG[i].kind=kind; WG[i].pid=pid; WG[i].label=label; WG[i].col=col; WG[i].row=row;
   WG[i].fx0=fx0; WG[i].fx1=fx1; WG[i].fmt=fmt; WG[i].onv=onv; WG[i].onClr=onc;
   CreateW(i);
   return i;
}

string MedName()
{
   int t=(int)V[P_MED_TIPO];
   if(t==1) return "SMA";
   if(t==2) return "SMMA";
   if(t==3) return "LWMA";
   return "EMA";
}

string DynText(int id)
{
   if(id==D_PIPS) return (gN>0)?DoubleToString(MathAbs(SBid()-gSp1Line)/gPip,3):"-";
   if(id==D_LOT)
   {
      double lot=V[P_LOTE];
      if(V[P_LOT_SP1]>0.5 && gN>0) lot=LotFromRisk(MathAbs(SBid()-gSp1Line)+V[P_SP1_BUF]*gPip);
      return DoubleToString(LotNorm(lot),2);
   }
   if(id==D_MAXBAL) return "max $"+DoubleToString(gMaxBal,2);
   return "";
}

void PaintW(int i)
{
   string n=WG[i].name;
   int k=WG[i].kind, p=WG[i].pid;
   color oc=(WG[i].onClr==clrNONE)?C_ON:WG[i].onClr;
   string tx=WG[i].label;
   color bg=C_LBL, fg=clrWhite;
   if(k==WK_TOG)
   {
      bool on=V[p]>0.5;
      if(p==P_ON) { tx=on?"ENCENDIDO":"APAGADO"; bg=on?C_ON:clrRed; fg=clrWhite; }
      else        { tx=WG[i].label+(on?" : ON":" : OFF"); bg=on?oc:C_OFF; fg=on?clrBlack:clrWhite; }
   }
   else if(k==WK_FLAG) { bool on=V[p]>0.5; bg=on?oc:C_OFF; fg=(on && oc!=C_HEAD)?clrBlack:clrWhite; }
   else if(k==WK_SEL)  { bool on=MathAbs(V[p]-WG[i].onv)<0.01; bg=on?oc:C_OFF; fg=on?clrBlack:clrWhite; }
   else if(k==WK_EDIT) { tx=Fmt(V[p],WG[i].fmt); bg=clrWhite; fg=clrBlack; }
   else if(k==WK_LBL)  { bg=(WG[i].onClr==clrNONE)?C_LBL:WG[i].onClr; }
   else if(k==WK_HEAD) { bg=C_HEAD; }
   else if(k==WK_DYN)  { tx=DynText(p); bg=C'205,205,205'; fg=clrBlack; }
   else if(k==WK_ACT)
   {
      if(p==A_TIPO) tx="TIPO MEDIA : "+MedName()+" >>";
      bg=(WG[i].onClr==clrNONE)?C_OFF:WG[i].onClr;
   }
   ObjectSetString(0,n,OBJPROP_TEXT,tx);
   ObjectSetInteger(0,n,OBJPROP_BGCOLOR,bg);
   ObjectSetInteger(0,n,OBJPROP_COLOR,fg);
}

void RepaintAll()                 { for(int i=0;i<NW;i++) PaintW(i); }
void RepaintPid(int p)            { for(int i=0;i<NW;i++) if(WG[i].pid==p && WG[i].kind!=WK_ACT && WG[i].kind!=WK_DYN && WG[i].kind!=WK_LBL) PaintW(i); }
void RepaintDyn()                 { for(int i=0;i<NW;i++) if(WG[i].kind==WK_DYN) PaintW(i); }

//--- filas de columnas
void RowTog(int c,int p,string l,color oc=clrNONE)          { AddW(WK_TOG,p,l,c,R[c],0,1,F_NUM,1,oc); R[c]++; }
void RowHead(int c,string l)                                 { AddW(WK_HEAD,-1,l,c,R[c],0,1); R[c]++; }
void RowLblEdit(int c,string l,int p,int f=F_NUM,double s=0.62)
{
   AddW(WK_LBL,-1,l,c,R[c],0,s); AddW(WK_EDIT,p,"",c,R[c],s,1,f); R[c]++;
}
void RowLblEdit2(int c,string l,int p1,int f1,int p2,int f2,double s=0.46)
{
   double m=(1+s)/2.0;
   AddW(WK_LBL,-1,l,c,R[c],0,s); AddW(WK_EDIT,p1,"",c,R[c],s,m,f1); AddW(WK_EDIT,p2,"",c,R[c],m,1,f2); R[c]++;
}
void RowEdit2(int c,int p1,int f1,int p2,int f2)
{
   AddW(WK_EDIT,p1,"",c,R[c],0,0.5,f1); AddW(WK_EDIT,p2,"",c,R[c],0.5,1,f2); R[c]++;
}
void RowTogEdit(int c,int pt,string l,int pe,int f=F_NUM,double s=0.72)
{
   AddW(WK_TOG,pt,l,c,R[c],0,s); AddW(WK_EDIT,pe,"",c,R[c],s,1,f); R[c]++;
}
void RowTogEdit2(int c,int pt,string l,int p1,int f1,int p2,int f2,double s=0.46)
{
   double m=(1+s)/2.0;
   AddW(WK_TOG,pt,l,c,R[c],0,s); AddW(WK_EDIT,p1,"",c,R[c],s,m,f1); AddW(WK_EDIT,p2,"",c,R[c],m,1,f2); R[c]++;
}
void RowTogEdit3(int c,int pt,string l,int p1,int f1,int p2,int f2,int p3,int f3,double s=0.37)
{
   double w=(1-s)/3.0;
   AddW(WK_TOG,pt,l,c,R[c],0,s);
   AddW(WK_EDIT,p1,"",c,R[c],s,s+w,f1); AddW(WK_EDIT,p2,"",c,R[c],s+w,s+2*w,f2); AddW(WK_EDIT,p3,"",c,R[c],s+2*w,1,f3);
   R[c]++;
}
void RowTog2(int c,int p1,string l1,int p2,string l2)
{
   AddW(WK_TOG,p1,l1,c,R[c],0,0.5); AddW(WK_TOG,p2,l2,c,R[c],0.5,1); R[c]++;
}
void RowFlag2(int c,int p1,string l1,int p2,string l2)
{
   AddW(WK_FLAG,p1,l1,c,R[c],0,0.5); AddW(WK_FLAG,p2,l2,c,R[c],0.5,1); R[c]++;
}
void RowTogEditTog(int c,int p1,string l1,int pe,int p2,string l2)
{
   AddW(WK_TOG,p1,l1,c,R[c],0,0.40); AddW(WK_EDIT,pe,"",c,R[c],0.40,0.54); AddW(WK_TOG,p2,l2,c,R[c],0.54,1); R[c]++;
}

void BuildParams()
{
   for(int c=0;c<4;c++) R[c]=0;
   //--- columna 1: tendencias, quiebres, salidas, modo test
   RowTog(0,P_VER_MENOR,"VER TREND MENOR (SP1)");
   RowEdit2(0,P_SP1_ATR,F_INT,P_SP1_MULT,F_NUM);
   RowTogEdit2(0,P_PMIN_ON,"PIPS MIN STOP",P_PMIN_A,F_NUM,P_PMIN_B,F_NUM,0.5);
   RowTogEditTog(0,P_VER_ZONA,"ZONA SP1",P_ZONA,P_FILT_ZONA,"FILTRO ZONA");
   RowTog(0,P_VER_MAYOR,"VER TREND MAYOR (SP2)");
   RowEdit2(0,P_SP2_ATR,F_INT,P_SP2_MULT,F_NUM);
   RowTog(0,P_FILT_MAYOR,"FILTRO TREND MAYOR");
   RowTog2(0,P_VER_ORO,"VER LIMITE ORO",P_FILT_ORO,"FILTRO ORO");
   RowLblEdit(0,"Pips ZONA ORO",P_PIPS_ORO);
   RowTogEdit(0,P_Q1_ON,"TRADES QUIEBRE SP1",P_Q1_N,F_INT);
   RowTogEdit(0,P_Q2_ON,"TRADES QUIEBRE SP2",P_Q2_N,F_INT);
   RowTog(0,P_EXIT1,"EXIT al cambiar SP1");
   RowTog(0,P_EXIT2,"EXIT al cambiar SP2");
   RowTog(0,P_SOLO_ESC,"Solo escalonados a favor");
   RowTog(0,P_TEST,"MODO TEST (v5.00)");
   RowLblEdit(0,"Distancia pips (Test)",P_TEST_DIST);
   RowTogEdit(0,P_TPF_ON,"TP FIJO USD",P_TPF,F_USD);
   RowTog(0,P_VER_LIN,"VER LINEAS");
   RowTogEdit(0,P_RET_ON,"RETROCESO AL SP1",P_RET_PCT,F_PCT);
   RowLblEdit(0,"Lote maximo",P_MAXLOT);
   RowTogEdit2(0,P_HOR_ON,"HORARIO COL",P_HOR_A,F_INT,P_HOR_B,F_INT,0.5);
   RowLblEdit(0,"Stop canasta USD",P_CANASTA,F_USD);
   //--- columna 2: entradas por vela, topes, filtro lateral
   RowTog(1,P_VC_ON,"VELAS CONTRA");
   RowLblEdit(1,"Pips Open (Contra)",P_VC_PIPS);
   RowLblEdit(1,"Max trades x vela",P_VC_MAX,F_INT);
   RowFlag2(1,P_VC_FAV,"A FAVOR",P_VC_CON,"EN CONTRA");
   RowLblEdit(1,"Distancia pips (Contra)",P_VC_DIST);
   RowTog(1,P_VF_ON,"VELA A FAVOR");
   RowLblEdit(1,"Pips Open (Favor)",P_VF_PIPS);
   RowLblEdit(1,"Max trades x vela",P_VF_MAX,F_INT);
   RowFlag2(1,P_VF_FAV,"A FAVOR",P_VF_CON,"EN CONTRA");
   RowLblEdit(1,"Distancia pips (Favor)",P_VF_DIST);
   RowTog(1,P_VER_NIV,"MOSTRAR NIVELES DIST.");
   RowLblEdit(1,"Max entradas x TRAMO",P_MAX_TRAMO,F_INT);
   RowLblEdit(1,"MAX OPEN TRADES",P_MAX_OPEN,F_INT);
   RowTog(1,P_BE_NOC,"BE NO CUENTA");
   RowTogEdit(1,P_DESDE_ON,"ENTRAR DESDE VELA N",P_DESDE_N,F_INT);
   RowLblEdit(1,"Max entr. SP1 a favor SP2",P_MAX_AL,F_INT,0.76);
   RowLblEdit(1,"Max entr. SP1 contra SP2",P_MAX_CO,F_INT,0.76);
   RowLblEdit(1,"x vela (SP1 a favor SP2)",P_MAXV_AL,F_INT,0.76);
   RowLblEdit(1,"x vela (SP1 contra SP2)",P_MAXV_CO,F_INT,0.76);
   RowTog(1,P_LAT_ON,"FILTRO LATERAL");
   RowTog(1,P_VER_CAJ,"VER CAJONES");
   RowLblEdit(1,"Velas min. tramo",P_LAT_VELAS);
   RowLblEdit(1,"Avance min. (velas)",P_LAT_AV);
   RowLblEdit(1,"Eficiencia min.",P_LAT_EF);
   RowLblEdit(1,"Velas historial",P_HIST,F_INT);
   //--- columna 3: tipos de trade
   string tit[3]={"1. TRADES SCALPING","2. TRADES TRAILING","3. PROFIT LARGO"};
   color  tc[3]={C'255,140,0',C'230,190,0',C'170,90,220'};
   for(int t=0;t<3;t++)
   {
      int b=P_T[t];
      RowTog(2,b+T_ON,tit[t],tc[t]);
      RowLblEdit(2,"N trades",b+T_N,F_INT);
      RowLblEdit2(2,"SEGUIR SL",b+T_SGA,F_USDP,b+T_SGB,F_USDN);
      RowTog(2,b+T_SLT,"STOP LOSS TRAILING");
      if(t>0)
      {
         RowTogEdit2(2,b+T_BE_ON,"Break even",b+T_BEA,F_USD,b+T_BEB,F_USD);
         RowTogEdit3(2,b+T_AS_ON,"Asegurar",b+T_ASA,F_USD,b+T_ASB,F_USDP,b+T_ASC,F_USD);
      }
      RowLblEdit(2,"Profit fijo USD",b+T_PF,F_USD);
      if(t>0) RowTogEdit2(2,b+T_PAR_ON,"PARCIAL",b+T_PARA,F_USD,b+T_PARP,F_PCT);
   }
   //--- columna 4: media, gestion, protecciones
   RowTog(3,P_MED_ON,"LINEA MEDIA");
   AddW(WK_ACT,A_TIPO,"",3,R[3],0,1,F_NUM,0,C_HEAD); R[3]++;
   RowLblEdit2(3,"Long / Suav",P_MED_LEN,F_INT,P_MED_SUAV,F_INT,0.4);
   RowLblEdit2(3,"Size / Grados",P_MED_SIZE,F_NUM,P_MED_GRAD,F_NUM,0.4);
   AddW(WK_SEL,P_MED_COLG,"COLOR x GRADOS",3,R[3],0,0.5,F_NUM,1);
   AddW(WK_SEL,P_MED_COLG,"COLOR x CLOSE",3,R[3],0.5,1,F_NUM,0); R[3]++;
   RowTog(3,P_MED_PUNTOS,"ENTRADAS SEGUN MEDIA");
   RowTog(3,P_MED_GRIS,"NO OPERA RANGOS GRISES");
   RowHead(3,"GESTION DE TRADE");
   AddW(WK_LBL,-1,"Lote",3,R[3],0,0.33); AddW(WK_LBL,-1,"Pips al SP1",3,R[3],0.33,0.66);
   AddW(WK_FLAG,P_LOT_SP1,"SP1",3,R[3],0.66,1); R[3]++;
   AddW(WK_DYN,D_LOT,"",3,R[3],0,0.33); AddW(WK_DYN,D_PIPS,"",3,R[3],0.33,0.66);
   AddW(WK_EDIT,P_SP1_BUF,"",3,R[3],0.66,1); R[3]++;
   RowLblEdit(3,"Lote fijo",P_LOTE);
   RowLblEdit(3,"STOP USD",P_STOP_USD,F_USD);
   RowTog2(3,P_TP_OC,"TP OCULTO",P_SL_OC,"SL OCULTO");
   RowLblEdit(3,"MAX SPREAD $",P_MAX_SPR,F_USD);
   RowLblEdit2(3,"PROTEGER CAPITAL",P_CAP,F_USD,P_CAP_PCT,F_PCT);
   AddW(WK_LBL,-1,"PROTEGER BAL. MAX",3,R[3],0,0.46); AddW(WK_DYN,D_MAXBAL,"",3,R[3],0.46,1); R[3]++;
   RowTogEdit2(3,P_CA_ON,"CIERRE ACUM.",P_CA_A,F_USD,P_CA_B,F_USD);
   RowLblEdit(3,"Hora reinicio",P_HORA,F_HORA);
   RowLblEdit(3,"MAX DRAWDOWN USD",P_MAX_DD,F_USD);
   RowLblEdit(3,"PROFIT DIARIO USD",P_PROF_DIA,F_USD);
}

void BuildTopBar()
{
   AddW(WK_FLAG,P_SHOW_EST,"ESTADO",-1,0,2.0,2.334);
   AddW(WK_FLAG,P_SHOW_TR,"TRADES",-1,0,2.334,2.667);
   AddW(WK_FLAG,P_SHOW_HI,"HISTORIAL",-1,0,2.667,3.0);
   AddW(WK_TOG,P_ON,"",-1,0,3.0,4.0);
   AddW(WK_FLAG,P_SHOW_PAR,"PARAMETROS",-1,1,3.0,4.0,F_NUM,1,C_HEAD);
}

void Geometry()
{
   int tr=(int)MathMax(1,MathMin(30,V[P_TR_ROWS]));
   int hr=(int)MathMax(1,MathMin(40,V[P_HI_ROWS]));
   TY=EY+EH+8;
   TH=32+tr*14+52;
   HY=TY+TH+8;
   HH=18+14+14+14+hr*14+20;
}

void MkRect(string n,color border)
{
   ObjectCreate(0,n,OBJ_RECTANGLE_LABEL,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_BGCOLOR,clrBlack);
   ObjectSetInteger(0,n,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   ObjectSetInteger(0,n,OBJPROP_COLOR,border);
   ObjectSetInteger(0,n,OBJPROP_WIDTH,2);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,n,OBJPROP_BACK,false);
}

void MkLbl(string n,color c)
{
   ObjectCreate(0,n,OBJ_LABEL,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetString(0,n,OBJPROP_FONT,"Consolas");
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,InpFont);
   ObjectSetInteger(0,n,OBJPROP_COLOR,c);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
   ObjectSetString(0,n,OBJPROP_TEXT," ");
}

void SetXY(string n,int x,int y,int w,int h,bool vis)
{
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   if(w>0) ObjectSetInteger(0,n,OBJPROP_XSIZE,w);
   if(h>0) ObjectSetInteger(0,n,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,n,OBJPROP_TIMEFRAMES,vis?OBJ_ALL_PERIODS:OBJ_NO_PERIODS);
}

void BuildBoxes()
{
   Geometry();
   int tr=(int)MathMax(1,MathMin(30,V[P_TR_ROWS]));
   int hr=(int)MathMax(1,MathMin(40,V[P_HI_ROWS]));
   //--- estado
   MkRect(PFX+"bE",clrYellow);
   for(int i=0;i<5;i++) MkLbl(PFX+"e"+IntegerToString(i),clrWhite);
   //--- trades abiertos
   MkRect(PFX+"bT",C_HEAD);
   MkLbl(PFX+"tt",C_HEAD); MkLbl(PFX+"th",clrSilver);
   for(int i=0;i<tr;i++) MkLbl(PFX+"t"+IntegerToString(i),clrWhite);
   AddW(WK_ACT,A_TR_UP,"^",-2,2,420,20); AddW(WK_ACT,A_TR_DN,"v",-2,2,442,20);
   AddW(WK_EDIT,P_TR_ROWS,"",-2,2,466,30,F_INT);
   int y=32+tr*14+6;
   AddW(WK_LBL,-1,"ENTRADAS x TRAMO",-2,y,6,110,F_NUM,1,C_BOX);
   AddW(WK_EDIT,P_MAX_TRAMO,"",-2,y,118,40,F_INT);
   AddW(WK_LBL,-1,"MAX OPEN TRADES",-2,y,166,105,F_NUM,1,C_BOX);
   AddW(WK_EDIT,P_MAX_OPEN,"",-2,y,273,40,F_INT);
   AddW(WK_ACT,A_CL_ALL,"CERRAR TODO",-2,y,330,100,F_NUM,1,C'150,30,30');
   y+=22;
   AddW(WK_ACT,A_CL_LOSS,"CERRAR PERDIDAS",-2,y,6,115,F_NUM,1,C'200,70,70');
   AddW(WK_ACT,A_CL_WIN,"CERRAR GANANCIAS",-2,y,125,120,F_NUM,1,C'0,150,60');
   AddW(WK_LBL,-1,"%",-2,y,252,18,F_NUM,1,C_BOX);
   AddW(WK_EDIT,P_CL_PCT,"",-2,y,272,46,F_PCT);
   AddW(WK_LBL,-1,"$",-2,y,324,18,F_NUM,1,C_BOX);
   AddW(WK_EDIT,P_CL_USD,"",-2,y,344,50,F_USD);
   //--- historial
   MkRect(PFX+"bH",C_HEAD);
   MkLbl(PFX+"ht",C_HEAD); MkLbl(PFX+"hh",clrSilver); MkLbl(PFX+"hs",clrWhite); MkLbl(PFX+"hm",clrSilver);
   for(int i=0;i<hr;i++) { MkLbl(PFX+"h"+IntegerToString(i),clrWhite); MkLbl(PFX+"hd"+IntegerToString(i),clrOrange); }
   MkLbl(PFX+"hz",clrWhite);
   AddW(WK_ACT,A_HI_UP,"^",-3,2,520,20); AddW(WK_ACT,A_HI_DN,"v",-3,2,542,20);
   AddW(WK_ACT,A_HI_RST,"R",-3,2,564,20,F_NUM,1,C'0,110,180');
   AddW(WK_EDIT,P_HI_ROWS,"",-3,2,588,30,F_INT);
   //--- reloj
   string ck=PFX+"clk";
   ObjectCreate(0,ck,OBJ_LABEL,0,0,0);
   ObjectSetInteger(0,ck,OBJPROP_CORNER,CORNER_RIGHT_LOWER);
   ObjectSetInteger(0,ck,OBJPROP_ANCHOR,ANCHOR_RIGHT_LOWER);
   ObjectSetInteger(0,ck,OBJPROP_XDISTANCE,12);
   ObjectSetInteger(0,ck,OBJPROP_YDISTANCE,24);
   ObjectSetInteger(0,ck,OBJPROP_FONTSIZE,18);
   ObjectSetString(0,ck,OBJPROP_FONT,"Arial");
   ObjectSetInteger(0,ck,OBJPROP_COLOR,clrWhite);
   ObjectSetInteger(0,ck,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,ck,OBJPROP_HIDDEN,true);
}

int CW() { return (int)MathMax(5,MathRound(InpFont*0.75)); }

void PlaceAll()
{
   Geometry();
   int cw=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
   int total=4*COLW+3*GAP;
   int x0=cw-total-8; if(x0<0) x0=0;
   bool sp=V[P_SHOW_PAR]>0.5, se=V[P_SHOW_EST]>0.5, st=V[P_SHOW_TR]>0.5, sh=V[P_SHOW_HI]>0.5;
   for(int i=0;i<NW;i++)
   {
      int c=WG[i].col, x=0, y=0, w=0, h=CELLH;
      bool vis=true;
      if(c>=0)
      {
         x=x0+c*(COLW+GAP)+(int)(WG[i].fx0*COLW)+1;
         w=(int)((WG[i].fx1-WG[i].fx0)*COLW)-2;
         y=TOPY+WG[i].row*ROWH;
         vis=sp;
      }
      else if(c==-1)
      {
         x=x0+(int)(WG[i].fx0*(COLW+GAP));
         w=(int)((WG[i].fx1-WG[i].fx0)*(COLW+GAP))-GAP+2;
         y=2+WG[i].row*21;
      }
      else if(c==-2) { x=TX+(int)WG[i].fx0; y=TY+WG[i].row; w=(int)WG[i].fx1; h=17; vis=st; }
      else           { x=HX+(int)WG[i].fx0; y=HY+WG[i].row; w=(int)WG[i].fx1; h=17; vis=sh; }
      SetXY(WG[i].name,x,y,w,h,vis);
   }
   int tr=(int)MathMax(1,MathMin(30,V[P_TR_ROWS]));
   int hr=(int)MathMax(1,MathMin(40,V[P_HI_ROWS]));
   SetXY(PFX+"bE",EX,EY,EW,EH,se);
   for(int i=0;i<5;i++) SetXY(PFX+"e"+IntegerToString(i),EX+8,EY+6+i*15,0,0,se);
   SetXY(PFX+"bT",TX,TY,TW,TH,st);
   SetXY(PFX+"tt",TX+6,TY+4,0,0,st);
   SetXY(PFX+"th",TX+6,TY+18,0,0,st);
   for(int i=0;i<tr;i++) SetXY(PFX+"t"+IntegerToString(i),TX+6,TY+32+i*14,0,0,st);
   SetXY(PFX+"bH",HX,HY,HW,HH,sh);
   SetXY(PFX+"ht",HX+6,HY+4,0,0,sh);
   SetXY(PFX+"hh",HX+6,HY+20,0,0,sh);
   SetXY(PFX+"hs",HX+6,HY+34,0,0,sh);
   SetXY(PFX+"hm",HX+6,HY+48,0,0,sh);
   for(int i=0;i<hr;i++)
   {
      SetXY(PFX+"h"+IntegerToString(i),HX+6,HY+62+i*14,0,0,sh);
      SetXY(PFX+"hd"+IntegerToString(i),HX+6+30*CW(),HY+62+i*14,0,0,sh);
   }
   SetXY(PFX+"hz",HX+6,HY+62+hr*14+2,0,0,sh);
}

void BuildAll()
{
   ObjectsDeleteAll(0,PFX);
   ArrayResize(WG,0); NW=0;
   BuildTopBar();
   BuildParams();
   BuildBoxes();
   PlaceAll();
   RepaintAll();
   DrawHistory();
   RefreshUI(true);
   ChartRedraw();
}

//=== Operaciones ====================================================
double FixStop(int side,double price,bool isSL)
{
   if(price<=0) return 0;
   double minD=(SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)+2)*_Point;
   double ask=SAsk(), bid=SBid();
   if(side>0) price=isSL?MathMin(price,bid-minD):MathMax(price,bid+minD);
   else       price=isSL?MathMax(price,ask+minD):MathMin(price,ask-minD);
   return NormalizeDouble(price,_Digits);
}

bool ClosePos(ulong tk,string why)
{
   bool ok=trade.PositionClose(tk);
   if(ok) PrintFormat("HG5 cierre #%I64u: %s",tk,why);
   return ok;
}

void CloseAll(string why)
{
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || !IsOwn()) continue;
      ClosePos(tk,why);
   }
}

void CloseSide(int side,string why)
{
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || !IsOwn()) continue;
      int s=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY)?1:-1;
      if(s==side) ClosePos(tk,why);
   }
}

void CloseFiltered(bool losers)
{
   double pct=MathMax(1,MathMin(100,V[P_CL_PCT]));
   double mn=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double stp=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(stp<=0) stp=0.01;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || !IsOwn()) continue;
      double pr=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP);
      if(losers && pr>=0) continue;
      if(!losers && pr<=0) continue;
      if(V[P_CL_USD]>0 && MathAbs(pr)<V[P_CL_USD]) continue;
      double vol=PositionGetDouble(POSITION_VOLUME);
      if(pct>=99.99) { ClosePos(tk,losers?"manual perdidas":"manual ganancias"); continue; }
      double cv=MathFloor(vol*pct/100.0/stp+1e-9)*stp;
      if(cv<mn) continue;
      if(vol-cv<mn-1e-9) ClosePos(tk,"manual");
      else trade.PositionClosePartial(tk,NormalizeDouble(cv,2));
   }
}

void CountOpen(int &pos,int &ent)
{
   pos=0; ent=0;
   int ids[];
   int ni=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || !IsOwn()) continue;
      int s=FindSlot(tk);
      if(V[P_BE_NOC]>0.5 && s>=0 && SlLock[s]>=0) continue;
      pos++;
      int id=EntIdOf(PositionGetString(POSITION_COMMENT));
      bool f=false;
      for(int j=0;j<ni;j++) if(ids[j]==id) { f=true; break; }
      if(!f) { ArrayResize(ids,ni+1); ids[ni]=id; ni++; }
   }
   ent=ni;
}

double ExtremeOpen(int side)
{
   double ex=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || !IsOwn()) continue;
      int s=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY)?1:-1;
      if(s!=side) continue;
      double op=PositionGetDouble(POSITION_PRICE_OPEN);
      if(ex==0 || (op-ex)*side>0) ex=op;
   }
   return ex;
}

bool HasOwn()
{
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong tk=PositionGetTicket(i);
      if(tk!=0 && IsOwn()) return true;
   }
   return false;
}

bool OpenPos(int side,int t,double lot,double d,double spCost,string tag)
{
   double px=(side>0)?SAsk():SBid();
   double sl=0,tp=0;
   if(V[P_SL_OC]<0.5) sl=(side>0)?px-d:px+d;
   int b=P_T[t];
   double pf=V[b+T_PF];
   if(V[P_TEST]>0.5 && V[P_TPF_ON]>0.5) pf=V[P_TPF];
   if(V[P_TP_OC]<0.5 && pf>0)
   {
      double vpp=ValuePerPrice(lot);
      if(vpp>0) tp=(side>0)?px+pf/vpp:px-pf/vpp;
   }
   sl=FixStop(side,sl,true);
   tp=FixStop(side,tp,false);
   string cm=StringFormat("HG5|%d|%d|%.2f|%s|%.3f",gEntId,t,spCost,tag,d);
   bool ok=(side>0)?trade.Buy(lot,_Symbol,0,sl,tp,cm):trade.Sell(lot,_Symbol,0,sl,tp,cm);
   uint rc=trade.ResultRetcode();
   if(!ok || (rc!=TRADE_RETCODE_DONE && rc!=TRADE_RETCODE_PLACED && rc!=TRADE_RETCODE_DONE_PARTIAL))
   {
      PrintFormat("HG5 error al abrir (%s): %u %s",tag,rc,trade.ResultRetcodeDescription());
      return false;
   }
   return true;
}

bool TryEntrada(int side,string tag)
{
   if(V[P_MAX_TRAMO]>0 && gTramoEnt>=V[P_MAX_TRAMO]) { gMsg2="Tope de entradas del tramo alcanzado"; return false; }
   int openPos,openEnt;
   CountOpen(openPos,openEnt);
   if(V[P_MAX_OPEN]>0 && openPos>=V[P_MAX_OPEN]) { gMsg2="MAX OPEN TRADES alcanzado"; return false; }
   bool aligned=(gSp2Dir==gSp1Dir);
   int capE=(int)(aligned?V[P_MAX_AL]:V[P_MAX_CO]);
   if(capE>0 && openEnt>=capE) { gMsg2="Tope de entradas abiertas (SP1 "+(aligned?"a favor":"contra")+" SP2)"; return false; }
   if(V[P_MED_ON]>0.5 && V[P_MED_PUNTOS]>0.5 && gMedColor!=side) { gMsg2="Media no confirma"; return false; }
   double px=(side>0)?SAsk():SBid();
   if(V[P_SOLO_ESC]>0.5 && side==gSp1Dir)
   {
      double ex=ExtremeOpen(side);
      if(ex>0 && (px-ex)*side<=0) { gMsg2="Solo escalonados a favor"; return false; }
   }
   //--- distancia del stop
   double d=0;
   if(V[P_LOT_SP1]>0.5) d=MathAbs(px-gSp1Line)+V[P_SP1_BUF]*gPip;
   else
   {
      double vpp=ValuePerPrice(LotNorm(V[P_LOTE]));
      d=(vpp>0)?V[P_STOP_USD]/vpp:0;
   }
   if(V[P_PMIN_ON]>0.5)
   {
      double mp=((side==gSp1Dir)?V[P_PMIN_A]:V[P_PMIN_B])*gPip;
      if(d<mp) d=mp;
   }
   if(d<=0) return false;
   double lot=(V[P_LOT_SP1]>0.5)?LotFromRisk(d):LotNorm(V[P_LOTE]);
   double spCost=(SAsk()-SBid())*ValuePerPrice(lot);
   if(V[P_MAX_SPR]>0 && spCost>V[P_MAX_SPR]) { gMsg2="Spread alto: $"+DoubleToString(spCost,2); return false; }
   gEntId++;
   GlobalVariableSet(GVName("entid"),gEntId);
   int opened=0;
   for(int t=0;t<3;t++)
   {
      int b=P_T[t];
      if(V[b+T_ON]<0.5) continue;
      int n=(int)MathMax(1,V[b+T_N]);
      for(int k=0;k<n;k++) if(OpenPos(side,t,lot,d,spCost,tag)) opened++;
   }
   if(opened>0) { gTramoEnt++; return true; }
   return false;
}

bool NearDayLimits(double price)
{
   double ph=iHigh(_Symbol,PERIOD_D1,1), pl=iLow(_Symbol,PERIOD_D1,1), z=V[P_PIPS_ORO]*gPip;
   if(ph<=0 || pl<=0) return false;
   return (MathAbs(price-ph)<=z || MathAbs(price-pl)<=z);
}

bool FiltersOK(int dir)
{
   double bid=SBid();
   if(V[P_FILT_MAYOR]>0.5 && gSp2Dir!=dir)                          { gMsg2="Filtro trend mayor: SP2 en contra"; return false; }
   if(V[P_FILT_ZONA]>0.5 && MathAbs(bid-gSp1Line)<=V[P_ZONA]*gPip) { gMsg2="Filtro zona SP1: precio pegado al SP1"; return false; }
   if(V[P_FILT_ORO]>0.5 && NearDayLimits(bid))                       { gMsg2="Filtro zona oro: cerca del alto/bajo de ayer"; return false; }
   if(gADXmin>0 && hADX!=INVALID_HANDLE)
   {
      double adx[],pdi[],mdi[];
      if(CopyBuffer(hADX,0,1,1,adx)==1 && CopyBuffer(hADX,1,1,1,pdi)==1 && CopyBuffer(hADX,2,1,1,mdi)==1)
      {
         bool dirOk=(dir>0)?(pdi[0]>mdi[0]):(mdi[0]>pdi[0]);
         if(adx[0]<gADXmin || !dirOk) { gMsg2="ADX: sin tendencia a favor"; return false; }
      }
   }
   if(gHTF>0 && hEMA!=INVALID_HANDLE)
   {
      double e[];
      if(CopyBuffer(hEMA,0,1,2,e)==2)
      {
         double c1=iClose(_Symbol,PERIOD_H1,1);
         bool up=(c1>e[1] && e[1]>e[0]), dn=(c1<e[1] && e[1]<e[0]);
         if((dir>0 && !up) || (dir<0 && !dn)) { gMsg2="H1 sin tendencia a favor"; return false; }
      }
   }
   if(V[P_LAT_ON]>0.5 && gLateral)                                   { gMsg2="Filtro lateral: tramo anterior lateral"; return false; }
   if(V[P_MED_ON]>0.5 && V[P_MED_GRIS]>0.5 && gMedColor==0)          { gMsg2="Media gris: no opera"; return false; }
   if(V[P_RET_ON]>0.5 && V[P_RET_PCT]>0)
   {
      double span=(gTramoExt-gSp1Line)*dir;
      double cur=(bid-gSp1Line)*dir;
      if(span<=0 || cur>span*V[P_RET_PCT]/100.0) { gMsg2="Esperando retroceso al SP1"; return false; }
   }
   return true;
}

void Entries()
{
   gMsg2="";
   int dir=gSp1Dir;
   if(dir==0) return;
   if(!InHorario()) { gMsg2="Fuera de horario"; return; }
   if(gBlockTramo==gTramoId) { gMsg2="Stop de canasta: espera el proximo quiebre"; return; }
   //--- armado del tramo
   if(gArmed!=gTramoId)
   {
      int desde=(int)MathMax(1,V[P_DESDE_N]);
      bool can=(V[P_DESDE_ON]>0.5)?(gVela>=desde):(gVela==1);
      if(!can) return;
      gArmed=gTramoId;
      ResetTramo();
   }
   double ask=SAsk(), bid=SBid();
   if(gTramoExt==0) gTramoExt=bid;
   gTramoExt=(dir>0)?MathMax(gTramoExt,bid):MathMin(gTramoExt,bid);
   datetime t0=iTime(_Symbol,_Period,0);
   if(t0!=gVelaT) { gVelaT=t0; gVF_cnt=0; gVC_cnt=0; gVF_last=0; gVC_last=0; }
   if(!FiltersOK(dir)) return;
   //--- quiebres
   if(V[P_Q1_ON]>0.5 && !gQ1Done && gVela==1)
   {
      gQ1Done=true;
      for(int k=0;k<(int)MathMax(1,V[P_Q1_N]);k++) TryEntrada(dir,"Q1");
   }
   if(gQ2Pending)
   {
      gQ2Pending=false;
      if(V[P_Q2_ON]>0.5 && gSp2Dir==dir)
         for(int k=0;k<(int)MathMax(1,V[P_Q2_N]);k++) TryEntrada(dir,"Q2");
   }
   //--- modo test: escalera a favor del SP1
   if(V[P_TEST]>0.5)
   {
      double dist=MathMax(0.1,V[P_TEST_DIST])*gPip;
      double px=(dir>0)?ask:bid;
      if(gLastEsc==0 || (px-gLastEsc)*dir>=dist)
         if(TryEntrada(dir,"T")) gLastEsc=px;
      return;
   }
   //--- modo normal: velas a favor / en contra
   double o=iOpen(_Symbol,_Period,0);
   double mov=(bid-o)*dir;
   bool aligned=(gSp2Dir==dir);
   int capV=(int)(aligned?V[P_MAXV_AL]:V[P_MAXV_CO]);
   if(V[P_VF_ON]>0.5 && mov>=V[P_VF_PIPS]*gPip)
   {
      int mx=(int)V[P_VF_MAX];
      if(capV>0 && (mx==0 || capV<mx)) mx=capV;
      bool step=(gVF_cnt==0) || ((bid-gVF_last)*dir>=V[P_VF_DIST]*gPip);
      if(step && (mx==0 || gVF_cnt<mx))
      {
         bool any=false;
         if(V[P_VF_FAV]>0.5 && TryEntrada(dir,"VF"))  any=true;
         if(V[P_VF_CON]>0.5 && TryEntrada(-dir,"VF")) any=true;
         if(any) { gVF_cnt++; gVF_last=bid; }
      }
   }
   if(V[P_VC_ON]>0.5 && -mov>=V[P_VC_PIPS]*gPip)
   {
      int mx=(int)V[P_VC_MAX];
      if(capV>0 && (mx==0 || capV<mx)) mx=capV;
      bool step=(gVC_cnt==0) || ((gVC_last-bid)*dir>=V[P_VC_DIST]*gPip);
      if(step && (mx==0 || gVC_cnt<mx))
      {
         bool any=false;
         if(V[P_VC_FAV]>0.5 && TryEntrada(dir,"VC"))  any=true;
         if(V[P_VC_CON]>0.5 && TryEntrada(-dir,"VC")) any=true;
         if(any) { gVC_cnt++; gVC_last=bid; }
      }
   }
}

//=== Gestion de posiciones =========================================
void SetLock(int s,double lk)
{
   if(lk>SlLock[s]+0.001)
   {
      SlLock[s]=lk;
      GlobalVariableSet(GVName("lk"+(string)SlTk[s]),lk);
   }
}

void ManagePositions()
{
   double basket=0;
   int cnt=0;
   double mnVol=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double stp=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(stp<=0) stp=0.01;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || !IsOwn()) continue;
      string cm=PositionGetString(POSITION_COMMENT);
      int t=0; double spc=0,d=0; string tag="";
      if(!ParseCm(cm,t,spc,d,tag)) { t=0; d=0; }
      double vol=PositionGetDouble(POSITION_VOLUME);
      double op=PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL=PositionGetDouble(POSITION_SL);
      double curTP=PositionGetDouble(POSITION_TP);
      int side=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY)?1:-1;
      double pr=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP);
      basket+=pr; cnt++;
      int s=Slot(tk);
      if(pr>SlPeak[s]) SlPeak[s]=pr;
      double vpp=ValuePerPrice(vol);
      int b=P_T[t];
      //--- profit fijo
      double pf=V[b+T_PF];
      if(V[P_TEST]>0.5 && V[P_TPF_ON]>0.5) pf=V[P_TPF];
      if(pf>0 && pr>=pf) { ClosePos(tk,"profit fijo"); continue; }
      //--- stop oculto
      if(V[P_SL_OC]>0.5 && d>0 && vpp>0 && pr<=-d*vpp) { ClosePos(tk,"SL oculto"); continue; }
      //--- parcial
      if(V[b+T_PAR_ON]>0.5 && !SlPart[s] && V[b+T_PARA]>0 && pr>=V[b+T_PARA])
      {
         double cv=MathFloor(vol*V[b+T_PARP]/100.0/stp+1e-9)*stp;
         if(cv>=mnVol && vol-cv>=mnVol-1e-9)
         {
            if(trade.PositionClosePartial(tk,NormalizeDouble(cv,2)))
            {
               double ratio=(vol-cv)/vol;
               SlPeak[s]*=ratio;
               if(SlLock[s]>NOLOCK) { SlLock[s]*=ratio; GlobalVariableSet(GVName("lk"+(string)tk),SlLock[s]); }
               SlPart[s]=true;
               GlobalVariableSet(GVName("par"+(string)tk),1);
            }
         }
         else SlPart[s]=true;                    // el volumen no alcanza para partir
         continue;
      }
      //--- candados (break even, asegurar, seguir SL)
      double pk=SlPeak[s];
      double lk=SlLock[s];
      if(V[b+T_BE_ON]>0.5 && V[b+T_BEA]>0 && pk>=V[b+T_BEA]) lk=MathMax(lk,V[b+T_BEB]);
      if(V[b+T_AS_ON]>0.5 && V[b+T_ASA]>0 && pk>=V[b+T_ASA])
      {
         double l2=V[b+T_ASB];
         if(V[b+T_ASC]>0) l2+=MathFloor((pk-V[b+T_ASA])/V[b+T_ASC])*V[b+T_ASC];
         lk=MathMax(lk,l2);
      }
      if(V[b+T_SLT]>0.5 && V[b+T_SGA]>0 && pk>=V[b+T_SGA]) lk=MathMax(lk,pk-V[b+T_SGB]);
      SetLock(s,lk);
      if(SlLock[s]>NOLOCK && pr<=SlLock[s]) { ClosePos(tk,"candado "+Sgn(SlLock[s])); continue; }
      //--- llevar el candado al SL real del broker
      if(SlLock[s]>NOLOCK && V[P_SL_OC]<0.5 && vpp>0)
      {
         double nsl=FixStop(side,op+side*SlLock[s]/vpp,true);
         bool better=(curSL==0) || (side>0?nsl>curSL+_Point:nsl<curSL-_Point);
         if(better && MathAbs(nsl-curSL)>=gPip*0.2) trade.PositionModify(tk,nsl,curTP);
      }
   }
   //--- cierre acumulado de la canasta
   if(cnt==0) { gBasketArmed=false; gBasketPeak=NOLOCK; return; }
   if(V[P_CANASTA]>0 && basket<=-V[P_CANASTA])
   {
      CloseAll("stop canasta "+Sgn(basket));
      gBlockTramo=gTramoId;                       // no reentrar en este tramo
      gBasketArmed=false; gBasketPeak=NOLOCK;
      return;
   }
   if(V[P_CA_ON]>0.5 && V[P_CA_A]>0)
   {
      if(basket>=V[P_CA_A]) gBasketArmed=true;
      if(gBasketArmed)
      {
         if(basket>gBasketPeak) gBasketPeak=basket;
         if(basket<=gBasketPeak-V[P_CA_B])
         {
            CloseAll("cierre acumulado "+Sgn(basket));
            gBasketArmed=false; gBasketPeak=NOLOCK;
         }
      }
   }
}

//=== Control diario y protecciones =================================
void DailyAndProtections()
{
   double bal=AccountInfoDouble(ACCOUNT_BALANCE);
   double eq=AccountInfoDouble(ACCOUNT_EQUITY);
   int dayId=(int)((TimeCurrent()-(long)MathRound(V[P_HORA])*60)/86400);
   if(HorOn()) dayId=(int)(((long)ColT(TimeCurrent())-(long)V[P_HOR_A]*3600)/86400);
   if(HorOn() && !InHorario() && HasOwn()) CloseAll("fin de horario");
   if(dayId!=gDayId)
   {
      gDayId=dayId; gDayStartBal=bal; gPausedDay=false;
      GlobalVariableSet(GVName("dayid"),gDayId);
      GlobalVariableSet(GVName("daybal"),gDayStartBal);
      GlobalVariableSet(GVName("dpause"),0);
      if(StringFind(gPauseMsg,"PAUSA")>=0) gPauseMsg="";
   }
   if(bal>gMaxBal) { gMaxBal=bal; GlobalVariableSet(GVName("maxbal"),gMaxBal); }
   //--- proteger capital (piso que sube con el balance maximo)
   if(V[P_CAP]>0 && (V[P_ON]>0.5 || HasOwn()))
   {
      double fl=V[P_CAP];
      if(gMaxBal>V[P_CAP]) fl+=V[P_CAP_PCT]/100.0*(gMaxBal-V[P_CAP]);
      if(eq<=fl)
      {
         CloseAll("proteger capital");
         V[P_ON]=0; SaveP(P_ON); RepaintPid(P_ON);
         gPauseMsg="PROTEGER CAPITAL: eq "+DoubleToString(eq,2)+" <= piso "+DoubleToString(fl,2)+" (OFF)";
      }
   }
   //--- limites diarios
   double dpl=eq-gDayStartBal;
   if(!gPausedDay)
   {
      if(V[P_MAX_DD]>0 && dpl<=-V[P_MAX_DD])
      {
         CloseAll("max drawdown diario");
         gPausedDay=true; GlobalVariableSet(GVName("dpause"),1);
         gPauseMsg="PAUSA: STOP diario ("+Sgn(dpl)+" USD) hasta el reinicio";
      }
      else if(V[P_PROF_DIA]>0 && dpl>=V[P_PROF_DIA])
      {
         CloseAll("profit diario");
         gPausedDay=true; GlobalVariableSet(GVName("dpause"),1);
         gPauseMsg="PAUSA: META diaria ("+Sgn(dpl)+" USD) hasta el reinicio";
      }
   }
}

//=== Interfaz: textos ===============================================
void SetTxt(string n,string s,color c)
{
   ObjectSetString(0,n,OBJPROP_TEXT,(s=="")?" ":s);
   ObjectSetInteger(0,n,OBJPROP_COLOR,c);
}

void RefreshEstado()
{
   int secs=(int)(PeriodSeconds()-(TimeTradeServer()-iTime(_Symbol,_Period,0)));
   if(secs<0) secs=0;
   ObjectSetString(0,PFX+"clk",OBJPROP_TEXT,IntegerToString(secs));
   if(V[P_SHOW_EST]<0.5) return;
   bool on=V[P_ON]>0.5, test=V[P_TEST]>0.5;
   string d1=DirTxt(gSp1Dir), d2=DirTxt(gSp2Dir);
   SetTxt(PFX+"e0",(on?"BOT ENCENDIDO":"BOT APAGADO")+" | SP1 "+d1+" | SP2 "+d2+" | vela cierra en "+IntegerToString(secs)+" s",on?clrLime:clrRed);
   int n=0; double tot=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || !IsOwn()) continue;
      n++; tot+=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP);
   }
   SetTxt(PFX+"e1","Posiciones abiertas: "+IntegerToString(n)+" | Total: "+Sgn(tot)+" USD",clrWhite);
   string l2="",l3="";
   if(gPauseMsg!="" && (gPausedDay || !on)) l2=gPauseMsg;
   else if(on && !InHorario())
   {
      l2="FUERA DE HORARIO (opera de "+IntegerToString((int)V[P_HOR_A])+" a "+IntegerToString((int)V[P_HOR_B])+" h Colombia)";
   }
   else if(gArmed!=gTramoId)
   {
      l2="ESPERANDO el proximo QUIEBRE del SP1"+(test?" (MODO TEST)":"");
      if(V[P_DESDE_ON]>0.5) l3="  - entra desde la vela "+IntegerToString((int)V[P_DESDE_N])+" del tramo (vela actual "+IntegerToString(gVela)+")";
      else if(gVela>1) l3="  - la vela 1 del tramo "+d1+" ya paso (vela "+IntegerToString(gVela)+") sin entrada";
   }
   else
   {
      l2="OPERANDO el tramo "+d1+(test?" (MODO TEST)":"");
      l3=(gMsg2!="")?"  - "+gMsg2:"";
   }
   SetTxt(PFX+"e2",l2,clrYellow);
   SetTxt(PFX+"e3",l3,clrYellow);
   SetTxt(PFX+"e4","TRAMO: "+d1+" | vela "+IntegerToString(gVela)+" | Entradas en el tramo: "+IntegerToString(gTramoEnt)+" de "+IntegerToString((int)V[P_MAX_TRAMO]),clrWhite);
}

void RefreshTrades()
{
   if(V[P_SHOW_TR]<0.5) return;
   int tr=(int)MathMax(1,MathMin(30,V[P_TR_ROWS]));
   SetTxt(PFX+"tt","TRADES ABIERTOS (de arriba a abajo por precio)",C_HEAD);
   SetTxt(PFX+"th","#   TRADE         PRECIO      LOTE       P/L   CANDADO",clrSilver);
   double pp[]; string ln[]; double pl[];
   int n=0;
   string tl[3]={"S","T","L"};
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || !IsOwn()) continue;
      int t=0; double spc=0,d=0; string tag="";
      ParseCm(PositionGetString(POSITION_COMMENT),t,spc,d,tag);
      int side=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY)?1:-1;
      double pr=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP);
      int s=FindSlot(tk);
      string lk=(s>=0 && SlLock[s]>NOLOCK)?Sgn(SlLock[s]):"-";
      ArrayResize(pp,n+1); ArrayResize(ln,n+1); ArrayResize(pl,n+1);
      pp[n]=PositionGetDouble(POSITION_PRICE_OPEN); pl[n]=pr;
      ln[n]=StringFormat("%-13s %-10s %5.2f %9s %9s",(side>0?"COMPRA ":"VENTA  ")+tl[t]+" "+tag,
                         DoubleToString(pp[n],_Digits),PositionGetDouble(POSITION_VOLUME),Sgn(pr),lk);
      n++;
   }
   // ordenar por precio (mayor arriba)
   for(int a=0;a<n-1;a++)
      for(int c=a+1;c<n;c++)
         if(pp[c]>pp[a])
         {
            double tp=pp[a]; pp[a]=pp[c]; pp[c]=tp;
            double tq=pl[a]; pl[a]=pl[c]; pl[c]=tq;
            string ts=ln[a]; ln[a]=ln[c]; ln[c]=ts;
         }
   if(gTrOff>MathMax(0,n-tr)) gTrOff=MathMax(0,n-tr);
   for(int i=0;i<tr;i++)
   {
      int k=gTrOff+i;
      string nm=PFX+"t"+IntegerToString(i);
      if(n==0 && i==0) { SetTxt(nm,"no hay trades abiertos del bot",clrGray); continue; }
      if(k>=n) { SetTxt(nm,"",clrWhite); continue; }
      SetTxt(nm,StringFormat("%-3d ",k+1)+ln[k],pl[k]>=0?clrLime:clrTomato);
   }
}

void LoadHist()
{
   NH=0; ArrayResize(HR,0);
   if(!HistorySelect(gStart,TimeCurrent()+86400)) return;
   int nd=HistoryDealsTotal();
   long pidA[]; double sprA[],volA[],comA[]; int typA[];
   int na=0;
   for(int i=0;i<nd;i++)
   {
      ulong dk=HistoryDealGetTicket(i);
      if(dk==0) continue;
      if(HistoryDealGetInteger(dk,DEAL_MAGIC)!=(long)InpMagic || HistoryDealGetString(dk,DEAL_SYMBOL)!=_Symbol) continue;
      if(HistoryDealGetInteger(dk,DEAL_ENTRY)!=DEAL_ENTRY_IN) continue;
      int t=0; double spc=0,d=0; string tag="";
      if(!ParseCm(HistoryDealGetString(dk,DEAL_COMMENT),t,spc,d,tag)) { t=0; spc=0; }
      ArrayResize(pidA,na+1); ArrayResize(sprA,na+1); ArrayResize(volA,na+1); ArrayResize(comA,na+1); ArrayResize(typA,na+1);
      pidA[na]=HistoryDealGetInteger(dk,DEAL_POSITION_ID);
      sprA[na]=spc; volA[na]=HistoryDealGetDouble(dk,DEAL_VOLUME);
      comA[na]=HistoryDealGetDouble(dk,DEAL_COMMISSION); typA[na]=t;
      na++;
   }
   for(int i=0;i<nd;i++)
   {
      ulong dk=HistoryDealGetTicket(i);
      if(dk==0) continue;
      if(HistoryDealGetInteger(dk,DEAL_MAGIC)!=(long)InpMagic || HistoryDealGetString(dk,DEAL_SYMBOL)!=_Symbol) continue;
      long en=HistoryDealGetInteger(dk,DEAL_ENTRY);
      if(en!=DEAL_ENTRY_OUT && en!=DEAL_ENTRY_OUT_BY) continue;
      long pid=HistoryDealGetInteger(dk,DEAL_POSITION_ID);
      int j=-1;
      for(int k=0;k<na;k++) if(pidA[k]==pid) { j=k; break; }
      HRow r;
      r.t=(datetime)HistoryDealGetInteger(dk,DEAL_TIME);
      r.side=(HistoryDealGetInteger(dk,DEAL_TYPE)==DEAL_TYPE_SELL)?1:-1;
      r.vol=HistoryDealGetDouble(dk,DEAL_VOLUME);
      double share=(j>=0 && volA[j]>0)?r.vol/volA[j]:0;
      r.net=HistoryDealGetDouble(dk,DEAL_PROFIT)+HistoryDealGetDouble(dk,DEAL_SWAP)+HistoryDealGetDouble(dk,DEAL_COMMISSION)
            +((j>=0)?comA[j]*share:0);
      r.spr=(j>=0)?sprA[j]*share:0;
      r.typ=(j>=0)?typA[j]:0;
      ArrayResize(HR,NH+1); HR[NH]=r; NH++;
   }
}

void RefreshHist()
{
   if(V[P_SHOW_HI]<0.5) return;
   LoadHist();
   int hr=(int)MathMax(1,MathMin(40,V[P_HI_ROWS]));
   datetime colNow=ColT(TimeTradeServer());
   SetTxt(PFX+"ht","HISTORIAL DEL BOT (desde "+ShortDT(gStart)+")   "+TimeToString(colNow,TIME_MINUTES)+" COL",C_HEAD);
   SetTxt(PFX+"hh","FECHA       COL   TRADE         BRUTO SPREAD   BALANCE",clrSilver);
   SetTxt(PFX+"hs",StringFormat("%-11s %-5s %-12s %24s",ShortDT(gStart),TimeToString(ColT(gStart),TIME_MINUTES),"inicio",DoubleToString(gStartBal,2)),clrWhite);
   double bal[];
   ArrayResize(bal,NH);
   double run=gStartBal,gross=0,spr=0,net=0;
   for(int i=0;i<NH;i++) { run+=HR[i].net; bal[i]=run; gross+=HR[i].net+HR[i].spr; spr+=HR[i].spr; net+=HR[i].net; }
   if(gHiOff>MathMax(0,NH-hr)) gHiOff=MathMax(0,NH-hr);
   int last=NH-gHiOff;                  // exclusivo
   int first=MathMax(0,last-hr);
   SetTxt(PFX+"hm",(first>0)?"... "+IntegerToString(first)+" cierres anteriores (^ para ver)":"",clrSilver);
   color dc[3]={clrGold,clrDarkOrange,clrMediumOrchid};
   for(int i=0;i<hr;i++)
   {
      string nm=PFX+"h"+IntegerToString(i), nd=PFX+"hd"+IntegerToString(i);
      int k=first+i;
      if(k>=last) { SetTxt(nm,"",clrWhite); SetTxt(nd,"",clrWhite); continue; }
      string trd=(HR[k].side>0?"COMPRA ":"VENTA ")+DoubleToString(HR[k].vol,2);
      string s=StringFormat("%-11s %-5s %-12s %7s %6s %9s",ShortDT(HR[k].t),TimeToString(ColT(HR[k].t),TIME_MINUTES),
                            trd,Sgn(HR[k].net+HR[k].spr),"-"+DoubleToString(HR[k].spr,2),DoubleToString(bal[k],2));
      SetTxt(nm,s,HR[k].net>=0?clrLime:clrTomato);
      SetTxt(nd,"o",dc[HR[k].typ]);
   }
   SetTxt(PFX+"hz","TOTAL "+IntegerToString(NH)+" | bruto "+Sgn(gross)+" | spread -"+DoubleToString(spr,2)+" | neto "+Sgn(net),clrWhite);
}

void RefreshUI(bool full)
{
   RepaintDyn();
   RefreshEstado();
   RefreshTrades();
   if(full || gTimerCnt%2==0) RefreshHist();
   DrawOverlay();
   ChartRedraw();
}

//=== Recarga de indicadores tras cambiar parametros ================
void Reload()
{
   if(!LoadBars()) return;
   gPrev1=gSp1Dir; gPrev2=gSp2Dir;
   if(gTramoId!=gCurTramo) { gCurTramo=gTramoId; ResetTramo(); }
   DrawHistory();
}

bool IsIndicatorParam(int p)
{
   return (p==P_SP1_ATR || p==P_SP1_MULT || p==P_SP2_ATR || p==P_SP2_MULT || p==P_HIST ||
           p==P_MED_ON || p==P_MED_TIPO || p==P_MED_LEN || p==P_MED_SUAV || p==P_MED_SIZE ||
           p==P_MED_GRAD || p==P_MED_COLG || p==P_VER_MENOR || p==P_VER_MAYOR || p==P_VER_CAJ ||
           p==P_LAT_VELAS || p==P_LAT_AV || p==P_LAT_EF);
}

void OnParamChanged(int p)
{
   if(p==P_TR_ROWS || p==P_HI_ROWS) { BuildAll(); return; }
   if(p==P_SHOW_PAR || p==P_SHOW_EST || p==P_SHOW_TR || p==P_SHOW_HI) PlaceAll();
   if(p==P_ON && V[P_ON]>0.5 && !gPausedDay) gPauseMsg="";
   if(IsIndicatorParam(p)) Reload();
   RefreshUI(true);
}

void DoAction(int a)
{
   if(a==A_TIPO)    { V[P_MED_TIPO]=(double)(((int)V[P_MED_TIPO]+1)%4); SaveP(P_MED_TIPO); RepaintAll(); OnParamChanged(P_MED_TIPO); return; }
   if(a==A_CL_LOSS) CloseFiltered(true);
   if(a==A_CL_WIN)  CloseFiltered(false);
   if(a==A_CL_ALL)  CloseAll("manual: cerrar todo");
   if(a==A_TR_UP)   gTrOff=MathMax(0,gTrOff-1);
   if(a==A_TR_DN)   gTrOff++;
   if(a==A_HI_UP)   gHiOff++;
   if(a==A_HI_DN)   gHiOff=MathMax(0,gHiOff-1);
   if(a==A_HI_RST)
   {
      gStart=TimeCurrent(); gStartBal=AccountInfoDouble(ACCOUNT_BALANCE); gHiOff=0;
      GlobalVariableSet(GVName("start"),(double)gStart);
      GlobalVariableSet(GVName("startbal"),gStartBal);
   }
   RefreshUI(true);
}

//=== Valores del probador =========================================
void ApplyTesterInputs()
{
   V[P_ON]=1; V[P_CAP]=0; V[P_CA_ON]=0;
   V[P_HIST]=600;
   V[P_FILT_MAYOR]=InpT_FiltroSP2?1:0;
   V[P_LAT_ON]=InpT_FiltroLateral?1:0;
   gADXmin=InpT_ADX; gHTF=InpT_HTF;                                // suficiente para el SuperTrend, mucho mas rapido
   V[P_TEST]=InpT_ModoTest?1:0; V[P_TEST_DIST]=InpT_DistPips;
   V[P_TPF_ON]=(InpT_TP>0 && !InpT_Mezcla)?1:0; V[P_TPF]=InpT_TP;
   V[P_STOP_USD]=InpT_StopUSD; V[P_MAXLOT]=InpT_MaxLot; V[P_LOT_SP1]=1;
   V[P_PROF_DIA]=InpT_MetaDia; V[P_MAX_DD]=InpT_StopDia; V[P_CANASTA]=InpT_Canasta;
   V[P_HOR_ON]=(InpT_HoraInicio>=0)?1:0;
   int ha=(InpT_HoraInicio<0)?0:InpT_HoraInicio; int hl=(InpT_Horas<1)?1:InpT_Horas;
   V[P_HOR_A]=ha; V[P_HOR_B]=(ha+hl)%24;
   for(int t=0;t<3;t++)
   {
      int b=P_T[t];
      V[b+T_ON]=(t<InpT_Tipos)?1:0; V[b+T_N]=1;
      V[b+T_PF]=(InpT_Mezcla && t>0)?0:InpT_TP; V[b+T_PAR_ON]=0; V[b+T_AS_ON]=0;
      V[b+T_BE_ON]=(InpT_BE>0)?1:0; V[b+T_BEA]=InpT_BE; V[b+T_BEB]=InpT_BELock;
      V[b+T_SLT]=(InpT_TrailStart>0)?1:0; V[b+T_SGA]=InpT_TrailStart; V[b+T_SGB]=InpT_TrailDist;
   }
}

//=== Eventos MT5 ====================================================
int OnInit()
{
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);
   gPip=CalcPip();
   RegisterAll();
   LoadAll();
   if(MQLInfoInteger(MQL_TESTER) && InpTesterOverride) ApplyTesterInputs();
   if(gADXmin>0) hADX=iADX(_Symbol,PERIOD_M15,14);
   if(gHTF>0)    hEMA=iMA(_Symbol,PERIOD_H1,50,0,MODE_EMA,PRICE_CLOSE);
   //--- estado persistente
   string g=GVName("start");
   if(GlobalVariableCheck(g)) { gStart=(datetime)GlobalVariableGet(g); gStartBal=GlobalVariableGet(GVName("startbal")); }
   else
   {
      gStart=TimeCurrent(); gStartBal=AccountInfoDouble(ACCOUNT_BALANCE);
      GlobalVariableSet(g,(double)gStart); GlobalVariableSet(GVName("startbal"),gStartBal);
   }
   gMaxBal=GlobalVariableCheck(GVName("maxbal"))?GlobalVariableGet(GVName("maxbal")):AccountInfoDouble(ACCOUNT_BALANCE);
   gEntId=GlobalVariableCheck(GVName("entid"))?(int)GlobalVariableGet(GVName("entid")):0;
   if(GlobalVariableCheck(GVName("dayid")))
   {
      gDayId=(int)GlobalVariableGet(GVName("dayid"));
      gDayStartBal=GlobalVariableGet(GVName("daybal"));
      gPausedDay=GlobalVariableGet(GVName("dpause"))>0.5;
      if(gPausedDay) gPauseMsg="PAUSA: limite diario alcanzado hasta el reinicio";
   }
   //--- datos
   if(LoadBars())
   {
      gPrev1=gSp1Dir; gPrev2=gSp2Dir;
      gCurTramo=gTramoId;
      gLastBar=iTime(_Symbol,_Period,0);
   }
   gUI=!(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE));
   if(gUI) { BuildAll(); EventSetTimer(1); }
   PrintFormat("HG5 v5.00 iniciado | pip=%.5f | magic=%I64u",gPip,InpMagic);
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0,PFX);
   ChartRedraw();
}

void OnTick()
{
   datetime t0=iTime(_Symbol,_Period,0);
   if(t0!=gLastBar && LoadBars())
   {
      gLastBar=t0;
      //--- salidas por cambio de tendencia
      if(gPrev1!=0 && gPrev1!=gSp1Dir && V[P_EXIT1]>0.5) CloseSide(gPrev1,"EXIT cambio SP1");
      if(gPrev2!=0 && gPrev2!=gSp2Dir)
      {
         if(V[P_EXIT2]>0.5) CloseSide(gPrev2,"EXIT cambio SP2");
         gQ2Pending=true;
      }
      gPrev1=gSp1Dir; gPrev2=gSp2Dir;
      if(gTramoId!=gCurTramo) { gCurTramo=gTramoId; ResetTramo(); }
      if(gUI) DrawHistory();
      else    CleanSlots();                      // sin temporizador: limpiar memoria en cada vela
   }
   if(gN==0) return;
   DailyAndProtections();
   ManagePositions();
   if(V[P_ON]>0.5 && !gPausedDay) Entries();
}

void OnTimer()
{
   gTimerCnt++;
   if(gTimerCnt%30==0) CleanSlots();
   RefreshUI(false);
}

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
   if(id==CHARTEVENT_CHART_CHANGE) { PlaceAll(); ChartRedraw(); return; }
   if(id!=CHARTEVENT_OBJECT_CLICK && id!=CHARTEVENT_OBJECT_ENDEDIT) return;
   if(StringFind(sparam,PFX+"w")!=0) return;
   int i=(int)StringToInteger(StringSubstr(sparam,StringLen(PFX)+1));
   if(i<0 || i>=NW) return;
   int k=WG[i].kind, p=WG[i].pid;
   if(id==CHARTEVENT_OBJECT_CLICK)
   {
      ObjectSetInteger(0,sparam,OBJPROP_STATE,false);
      if(k==WK_TOG || k==WK_FLAG) { V[p]=(V[p]>0.5)?0:1; SaveP(p); RepaintPid(p); OnParamChanged(p); }
      else if(k==WK_SEL)          { V[p]=WG[i].onv; SaveP(p); RepaintPid(p); OnParamChanged(p); }
      else if(k==WK_ACT)          { DoAction(p); }
      ChartRedraw();
      return;
   }
   if(k==WK_EDIT)
   {
      double v=ParseNum(ObjectGetString(0,sparam,OBJPROP_TEXT),WG[i].fmt);
      if(v<0) v=0;
      V[p]=v; SaveP(p); RepaintPid(p); OnParamChanged(p);
      ChartRedraw();
   }
}
//+------------------------------------------------------------------+

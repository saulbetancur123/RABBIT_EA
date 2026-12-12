//+------------------------------------------------------------------+
//|                                        RABBIT_EA_V6_1_GOLD.mq5   |
//|   Versión 6.1: Optimizada para XAU/USD - Persecución de Precio   |
//|   Basado en la estructura original de Saul Betancur 2026         |
//+------------------------------------------------------------------+
//| v6.00a (revisión de compilación):                                |
//|  - iATR en MQL5 devuelve un handle: se crea en OnInit y se lee   |
//|    con CopyBuffer (antes: error de compilación)                  |
//|  - Una sola entrada por vela M1 y dirección (antes abría hasta   |
//|    5 órdenes en 5 ticks seguidos = $50 de riesgo de golpe)       |
//|  - Si el lote por riesgo queda bajo el mínimo del broker, no     |
//|    opera (antes forzaba el lote mínimo y arriesgaba más de $10)  |
//|  - Trailing: filtra por símbolo y respeta el StopsLevel          |
//| v6.10 (propuesta del revisor, integrada):                        |
//|  - InpMinMomentum activo: la vela M1 actual debe haberse movido  |
//|    al menos N puntos desde su apertura EN LA DIRECCIÓN del trade |
//|  - Rango mínimo por defecto 300 puntos ($3.00)                   |
//|  - Una sola entrada por vela M1 (en total, no por dirección)     |
//|  - Break even opcional (InpUseBE) al ganar InpRiskUSD            |
//+------------------------------------------------------------------+
#property copyright "Saul Betancur 2026"
#property version   "6.10"
#property description "Persecución de Impulso - Filtro Anti-Rango - Riesgo Fijo $10"

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>

CTrade trade;
CPositionInfo posInfo;

//=== Inputs de Estrategia ===
input group "=== CONFIGURACIÓN DE ORO (XAU/USD) ==="
input double InpRiskUSD     = 10.0;    // Riesgo fijo en USD por trade
input int    InpMinMomentum = 70;      // Movimiento mínimo de la vela M1 actual a favor, en puntos (70 = $0.70)
input double InpMaxLot      = 0.50;    // Lote máximo permitido
input int    InpMaxOrders   = 5;       // Máximo de órdenes en la misma dirección
input int    InpSpreadLimit = 40;      // Spread máximo en puntos para operar

input group "=== FILTRO DE RANGO ==="
input int    InpRangeBars    = 10;     // Velas para detectar rango lateral
input int    InpMinRangePips = 300;    // Rango mínimo en PUNTOS (300 = $3.00 en XAUUSD)

input group "=== BREAK EVEN ==="
input bool   InpUseBE       = true;    // Mover SL a entrada +10 pts al ganar InpRiskUSD
input int    InpBEOffset    = 10;      // Puntos por encima/debajo de la entrada

input group "=== PANEL Y VISUALIZACIÓN ==="
input int    InpMagic       = 888888;
input color  InpPanelColor  = C'30,30,30';

// Variables Globales de Control
double TickValue, TickSize, PointSize;
int TotalBuy = 0, TotalSell = 0;
int      gATR = INVALID_HANDLE;
datetime gLastTradeBar = 0;

//+------------------------------------------------------------------+
int OnInit()
{
    trade.SetExpertMagicNumber(InpMagic);
    EventSetTimer(1); // UI se actualiza cada segundo, no cada tick

    TickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
    TickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
    PointSize = _Point;

    gATR = iATR(_Symbol, PERIOD_M1, 14);
    if(gATR == INVALID_HANDLE)
    {
        Print("Error creando ATR: ", GetLastError());
        return(INIT_FAILED);
    }

    Print("Rabbit EA V6 Iniciado - Riesgo por Trade: $", InpRiskUSD);
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    EventKillTimer();
    if(gATR != INVALID_HANDLE) IndicatorRelease(gATR);
    ObjectsDeleteAll(0, "HG5_");
}

//+------------------------------------------------------------------+
//| Lote por riesgo. Devuelve 0 si no se puede respetar el riesgo    |
//+------------------------------------------------------------------+
double CalculateLotSize(double slDistance)
{
    if(slDistance <= 0 || TickSize <= 0 || TickValue <= 0) return 0;

    double lot = InpRiskUSD / ((slDistance / TickSize) * TickValue);

    double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
    lot = MathFloor(lot / lotStep) * lotStep;

    double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
    if(lot < minLot) return 0;            // arriesgaría más de InpRiskUSD
    if(lot > InpMaxLot) lot = InpMaxLot;

    return NormalizeDouble(lot, 2);
}

//+------------------------------------------------------------------+
double GetATR()
{
    double buf[];
    if(CopyBuffer(gATR, 0, 0, 1, buf) != 1) return 0;
    return buf[0];
}

//+------------------------------------------------------------------+
void OnTick()
{
    // 1. Filtro de Spread
    int currentSpread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
    if(currentSpread > InpSpreadLimit) return;

    double atr = GetATR();
    if(atr <= 0) return;

    CountPositions();
    ApplyTrailingStop(atr);   // el trailing corre aunque el mercado esté en rango

    // 2. Filtro de Rango Lateral
    double rangeHigh = iHigh(_Symbol, PERIOD_M1, iHighest(_Symbol, PERIOD_M1, MODE_HIGH, InpRangeBars, 1));
    double rangeLow  = iLow (_Symbol, PERIOD_M1, iLowest (_Symbol, PERIOD_M1, MODE_LOW,  InpRangeBars, 1));
    double rangeSize = (rangeHigh - rangeLow) / PointSize;
    if(rangeSize < InpMinRangePips) return;

    // 3. Ruptura + momentum de la vela actual (una entrada por vela M1)
    double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    datetime bar = iTime(_Symbol, PERIOD_M1, 0);
    if(bar == gLastTradeBar) return;

    double candleOpen = iOpen(_Symbol, PERIOD_M1, 0);
    double momUp   = (bid - candleOpen) / PointSize;   // a favor de la compra
    double momDown = (candleOpen - bid) / PointSize;   // a favor de la venta

    if(bid > rangeHigh && momUp >= InpMinMomentum && TotalBuy < InpMaxOrders)
    {
        double sl  = NormalizeDouble(bid - atr * 2.0, _Digits);
        double lot = CalculateLotSize(ask - sl);
        if(lot > 0)
        {
            gLastTradeBar = bar;
            if(trade.Buy(lot, _Symbol, ask, sl, 0, "Chase_Buy_V6.1"))
                PrintFormat("Entrada alcista: momentum %.0f pts, lote %.2f", momUp, lot);
            else
                Print("Buy falló: ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
        }
    }
    else if(bid < rangeLow && momDown >= InpMinMomentum && TotalSell < InpMaxOrders)
    {
        double sl  = NormalizeDouble(ask + atr * 2.0, _Digits);
        double lot = CalculateLotSize(sl - bid);
        if(lot > 0)
        {
            gLastTradeBar = bar;
            if(trade.Sell(lot, _Symbol, bid, sl, 0, "Chase_Sell_V6.1"))
                PrintFormat("Entrada bajista: momentum %.0f pts, lote %.2f", momDown, lot);
            else
                Print("Sell falló: ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
        }
    }
}

//+------------------------------------------------------------------+
void CountPositions()
{
    TotalBuy = 0; TotalSell = 0;
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(!posInfo.SelectByIndex(i)) continue;
        if(posInfo.Magic() != InpMagic || posInfo.Symbol() != _Symbol) continue;
        if(posInfo.PositionType() == POSITION_TYPE_BUY)  TotalBuy++;
        if(posInfo.PositionType() == POSITION_TYPE_SELL) TotalSell++;
    }
}

//+------------------------------------------------------------------+
void ApplyTrailingStop(double atr)
{
    double trailDist = atr * 1.2;
    double minDist   = (SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) + 1) * _Point;
    double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(!posInfo.SelectByIndex(i)) continue;
        if(posInfo.Magic() != InpMagic || posInfo.Symbol() != _Symbol) continue;

        if(posInfo.PositionType() == POSITION_TYPE_BUY)
        {
            double newSL = NormalizeDouble(bid - MathMax(trailDist, minDist), _Digits);
            if(InpUseBE && posInfo.Profit() >= InpRiskUSD)
            {
                double be = NormalizeDouble(posInfo.PriceOpen() + InpBEOffset * _Point, _Digits);
                if(be <= bid - minDist) newSL = MathMax(newSL, be);
            }
            if(newSL > posInfo.StopLoss() + 5 * _Point)
                trade.PositionModify(posInfo.Ticket(), newSL, posInfo.TakeProfit());
        }
        else if(posInfo.PositionType() == POSITION_TYPE_SELL)
        {
            double newSL = NormalizeDouble(ask + MathMax(trailDist, minDist), _Digits);
            if(InpUseBE && posInfo.Profit() >= InpRiskUSD)
            {
                double be = NormalizeDouble(posInfo.PriceOpen() - InpBEOffset * _Point, _Digits);
                if(be >= ask + minDist) newSL = MathMin(newSL, be);
            }
            if(posInfo.StopLoss() == 0 || newSL < posInfo.StopLoss() - 5 * _Point)
                trade.PositionModify(posInfo.Ticket(), newSL, posInfo.TakeProfit());
        }
    }
}

//+------------------------------------------------------------------+
void OnTimer()
{
    DrawDashboard();
}

void DrawDashboard()
{
    string label = "HG5_Dashboard";
    string text = StringFormat("RABBIT V6.1 | Riesgo: $%0.2f | Buy: %d | Sell: %d", InpRiskUSD, TotalBuy, TotalSell);

    if(ObjectFind(0, label) < 0)
        ObjectCreate(0, label, OBJ_LABEL, 0, 0, 0);

    ObjectSetString (0, label, OBJPROP_TEXT, text);
    ObjectSetInteger(0, label, OBJPROP_XDISTANCE, 20);
    ObjectSetInteger(0, label, OBJPROP_YDISTANCE, 20);
    ObjectSetInteger(0, label, OBJPROP_COLOR, clrCyan);
    ObjectSetInteger(0, label, OBJPROP_FONTSIZE, 10);
    ChartRedraw(0);
}
//+------------------------------------------------------------------+

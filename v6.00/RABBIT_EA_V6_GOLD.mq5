//+------------------------------------------------------------------+
//|                                          RABBIT_EA_V6_GOLD.mq5   |
//|   Versión 6.0: Optimizada para XAU/USD - Persecución de Precio   |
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
//+------------------------------------------------------------------+
#property copyright "Saul Betancur 2026"
#property version   "6.00"
#property description "Persecución de Impulso - Filtro Anti-Rango - Riesgo Fijo $10"

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>

CTrade trade;
CPositionInfo posInfo;

//=== Inputs de Estrategia ===
input group "=== CONFIGURACIÓN DE ORO (XAU/USD) ==="
input double InpRiskUSD     = 10.0;    // Riesgo fijo en USD por trade
input int    InpMinMomentum = 50;      // (sin uso en el código actual)
input double InpMaxLot      = 0.50;    // Lote máximo permitido
input int    InpMaxOrders   = 5;       // Máximo de órdenes en la misma dirección
input int    InpSpreadLimit = 40;      // Spread máximo en puntos para operar

input group "=== FILTRO DE RANGO ==="
input int    InpRangeBars    = 10;     // Velas para detectar rango lateral
input int    InpMinRangePips = 80;     // Rango mínimo en PUNTOS (80 = $0.80 en XAUUSD)

input group "=== PANEL Y VISUALIZACIÓN ==="
input int    InpMagic       = 888888;
input color  InpPanelColor  = C'30,30,30';

// Variables Globales de Control
double TickValue, TickSize, PointSize;
int TotalBuy = 0, TotalSell = 0;
int      gATR = INVALID_HANDLE;
datetime gLastBuyBar = 0, gLastSellBar = 0;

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

    // 3. Ruptura (una entrada por vela M1 y dirección)
    double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    datetime bar = iTime(_Symbol, PERIOD_M1, 0);

    if(bid > rangeHigh && TotalBuy < InpMaxOrders && bar != gLastBuyBar)
    {
        double sl  = NormalizeDouble(bid - atr * 2.0, _Digits);
        double lot = CalculateLotSize(ask - sl);
        if(lot > 0)
        {
            gLastBuyBar = bar;
            if(trade.Buy(lot, _Symbol, ask, sl, 0, "Rabbit_V6_Chase_Buy"))
                Print("Persecución Alcista. Lote: ", lot);
            else
                Print("Buy falló: ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
        }
    }

    if(bid < rangeLow && TotalSell < InpMaxOrders && bar != gLastSellBar)
    {
        double sl  = NormalizeDouble(ask + atr * 2.0, _Digits);
        double lot = CalculateLotSize(sl - bid);
        if(lot > 0)
        {
            gLastSellBar = bar;
            if(trade.Sell(lot, _Symbol, bid, sl, 0, "Rabbit_V6_Chase_Sell"))
                Print("Persecución Bajista. Lote: ", lot);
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
            if(newSL > posInfo.StopLoss() + 5 * _Point)
                trade.PositionModify(posInfo.Ticket(), newSL, posInfo.TakeProfit());
        }
        else if(posInfo.PositionType() == POSITION_TYPE_SELL)
        {
            double newSL = NormalizeDouble(ask + MathMax(trailDist, minDist), _Digits);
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
    string text = StringFormat("RABBIT V6 | Riesgo: $%0.2f | Buy: %d | Sell: %d", InpRiskUSD, TotalBuy, TotalSell);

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

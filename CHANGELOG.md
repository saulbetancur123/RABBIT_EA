# Historial de cambios (RABBIT_EA, antes HedgingGrid EA)


## 6.10 (propuesta del revisor, integrada)
Archivo: `v6.10/RABBIT_EA_V6_1_GOLD.mq5`.
- `InpMinMomentum` (por defecto 70 = $0.70) ya funciona: la vela M1 actual debe haberse movido esa distancia desde su apertura, en la dirección del trade.
- Rango mínimo por defecto subido a 300 puntos ($3.00) en las últimas 10 velas M1.
- Una sola entrada por vela M1 en total.
- Break even opcional (`InpUseBE`, `InpBEOffset`): al ganar `InpRiskUSD`, el SL pasa a la entrada ±10 puntos.
Ajustes sobre el bloque propuesto:
- El momentum usaba `MathAbs`, que aceptaba compras en velas que van cayendo. Ahora el momentum se mide en la dirección del trade.
- `iTime` se guardaba en un `int`. Ahora se guarda en un `datetime`.
- El break even se aplica dentro del trailing, para no mandar dos modificaciones por tick, y respeta el StopsLevel.
Nota: con el stop a 2 ATR y el trailing a 1.2 ATR, cuando la ganancia llega a $10 (2 ATR) el trailing ya dejó el SL unos 0.8 ATR por encima de la entrada. Por eso el break even casi nunca cambia nada.
Sigue sin backtest con ticks reales.

## 6.00 (propuesta de un revisor, corregida)
Reescritura completa propuesta por un revisor externo: ruptura del rango de las últimas 10 velas M1, stop a 2 ATR, trailing a 1.2 ATR y riesgo fijo de $10 por trade. Quita el panel, SP1/SP2, tramos y escalones de la v5.
Correcciones aplicadas sobre la propuesta original:
- `iATR` usaba la firma de MQL4 (no compilaba). Ahora se crea el handle en `OnInit` y se lee con `CopyBuffer`.
- Abría hasta 5 órdenes en ticks consecutivos de la misma ruptura ($50 de riesgo). Ahora hace una entrada por vela M1 y dirección.
- Si el lote por riesgo quedaba bajo el mínimo del broker, forzaba el mínimo y arriesgaba más de $10. Ahora no opera.
- El trailing filtra por símbolo y respeta el StopsLevel del broker.
Pendiente: el filtro de rango (80 puntos = $0.80) casi nunca filtra y `InpMinMomentum` no se usa. No tiene backtest con ticks reales.

## 5.13 (última de la línea v5)
- Filtros de tendencia, configurables desde el probador:
  - `InpT_ADX`: ADX(14) en M15 mínimo, con +DI/−DI a favor del SP1.
  - `InpT_HTF`: precio y EMA 50 de H1 apuntando en la dirección del SP1.
  - `InpT_FiltroSP2`: solo opera si el SP2 va en la misma dirección.
  - `InpT_FiltroLateral`: no opera si el tramo anterior del SP1 fue lateral (pocas velas, poco avance o poca eficiencia).

## 5.12
- Entrada `InpT_Mezcla`: el tipo 1 cierra en su TP y los tipos 2 y 3 siguen sin TP, saliendo por break even, trailing o cambio del SP1.

## 5.11
- En el probador sin modo visual no crea el panel, no usa temporizador y no dibuja; calcula con 600 velas. Las pruebas son mucho más rápidas. En el gráfico real funciona igual.

## 5.10
- **Lote máximo:** evita lotes enormes cuando el precio está pegado al SP1 y el lote por riesgo se dispara.
- **Horario en hora Colombia:** franja configurable que ajusta solo el cambio de horario de Nueva York; cierra las posiciones al terminar la franja. La meta y el stop diario se cuentan por franja.
- **Stop de canasta en USD:** al tocarlo, cierra todo y no vuelve a entrar en el mismo tramo.
- **Historial compactado:** MT5 corta las etiquetas a 63 caracteres y no se veían el balance ni el neto.
- **Entradas `InpT_*` para el probador:** modo test, distancia, tipos activos, TP, break even, trailing, riesgo, lote máximo, meta y stop diario, stop de canasta y franja horaria.

## 5.00
- Reconstrucción de la v4.45, cuyo código fuente se perdió, a partir de capturas del panel y de la v1.10.
- Tramos SP1/SP2 (SuperTrend calculado dentro del EA), modo test en escalera y entradas por vela a favor / en contra.
- Tres tipos de trade con profit fijo, break even, "asegurar" escalonado, stop que sigue al precio y cierre parcial.
- Lote por riesgo con stop en el SP1, protecciones (capital, meta y stop diarios, spread, cierre acumulado) y panel completo con cajas de estado, trades e historial.
- Las reglas marcadas como interpretación de las capturas (por ejemplo "Seguir SL", "Asegurar" y "Proteger capital") pueden diferir de la v4.45 original.

## 1.10
- Grid básico: BUY inicial y un SELL STOP que sigue al precio a una distancia fija, con cierre de la canasta en USD.

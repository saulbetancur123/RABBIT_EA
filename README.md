# RABBIT_EA (MetaTrader 5, XAUUSD)

*Antes llamado HedgingGrid EA.*

Expert Advisor para MetaTrader 5 que opera oro (XAUUSD) en M1. Sigue la dirección de un SuperTrend rápido (SP1) y abre entradas escalonadas dentro de cada tramo, con un panel de control en el gráfico.

Este repositorio tiene dos versiones:

| Carpeta | Versión | Para qué |
|---|---|---|
| [`v5.10/`](v5.10/RABBIT_EA_v5_10.mq5) | 5.10 | Versión de trabajo con panel, lote máximo, horario, stop de canasta y entradas para el probador |
| [`v5.13/`](v5.13/RABBIT_EA_v5_13.mq5) | 5.13 | Última versión: todo lo de la 5.10, más pruebas rápidas, opción "Mezcla" y filtros de tendencia |

El detalle de cada cambio está en [CHANGELOG.md](CHANGELOG.md).

## Cómo funciona

- **SP1 y SP2:** dos SuperTrend calculados dentro del EA. El SP1 (ATR 10 × 1) define la dirección y los *tramos*; el SP2 (ATR 10 × 5) es la tendencia mayor.
- **Tramo:** empieza cuando el SP1 cambia de dirección. El bot se "arma" en la vela 1 del tramo; si no estaba encendido en ese momento, espera al siguiente cambio, salvo que se active "Entrar desde vela N".
- **Modo test (escalera):** abre una entrada al inicio del tramo y otra cada *N* pips a favor (3 por defecto).
- **Modo normal:** abre entradas cuando la vela se aleja *X* pips de su apertura, a favor o en contra del SP1 (columnas "Vela a favor" y "Velas contra").
- **Tres tipos de trade por entrada:** scalping, trailing y profit largo, cada uno con su profit fijo, break even, "asegurar" escalonado, stop que sigue al precio y cierre parcial.
- **Lote por riesgo:** arriesga "Stop USD" con el stop en el SP1, con un lote máximo.
- **Protecciones:** piso de capital que sube con el balance máximo, meta y stop diarios, spread máximo, stop de canasta y cierre acumulado.
- **Panel:** todos los parámetros se cambian en el gráfico y se guardan en Variables Globales de MT5. Incluye cajas de estado, de trades abiertos y de historial.

## Cómo usarlo

1. Copia el `.mq5` a `MQL5\Experts` y compílalo con F7 en MetaEditor.
2. Adjúntalo a un gráfico de XAUUSD M1. Arranca **apagado**; se enciende con el botón de arriba a la derecha.
3. En el **Probador de Estrategias**, el EA usa las entradas `InpT_*` en vez del panel (`InpTesterOverride = true`). Desmarca "modo visual" para que corra rápido.

Por compatibilidad, el código conserva el prefijo interno `HG5_` (objetos del gráfico y Variables Globales del panel).

`InpSrvNY` es la diferencia horaria entre el servidor y Nueva York (7 en IC Markets). Se usa para calcular la hora de Colombia.

## Resultados de las pruebas (noviembre de 2026)

Pruebas con **ticks reales de IC Markets** en el Probador de MT5, con spread y comisión incluidos:

| Prueba | Periodo | Resultado |
|---|---|---|
| M1, 12 combinaciones de break even y trailing | oct 2026 | Las 12 quiebran la cuenta de $600 |
| M15, las mismas 12 combinaciones | abr–nov 2026 | Las 12 quiebran la cuenta |
| Configuración de demo (TP, BE, trailing, riesgo, lote, Mezcla), 144 combinaciones | 1–21 nov 2026 | 22 positivas; la mejor +$1,000 sobre $1,000 con drawdown del 62 % |
| Las 6 mejores de noviembre | abr–oct 2026 | Las 6 quiebran la cuenta (−$962 a −$974) |
| Filtros de tendencia (ADX, H1, SP2, lateral), 32 combinaciones | abr–ago 2026 | Las 32 pierden; la mejor −$164 (filtro de H1) |

**Lo que se encontró:**
- Las pérdidas vienen de los tramos cortos del SP1 (rangos): los tramos de 1 a 5 velas pierden y los de más de 10 velas ganan.
- El filtro de tendencia de H1 es el que más reduce las pérdidas, pero ninguna combinación llegó a positivo fuera del periodo donde se eligió.
- En M1, el bot gana en promedio unos centavos por operación antes de costos, y paga más que eso en spread y comisión.

Revisión bienvenida: cualquier idea o error que veas en la lógica, abre un *issue* o comenta.

## Aviso

Código experimental para investigación. Los resultados anteriores muestran pérdidas en pruebas con datos reales. No es una recomendación de inversión: úsalo solo en cuentas demo.


## v6.00 (experimental)
`v6.00/RABBIT_EA_V6_GOLD.mq5`: estrategia distinta (ruptura de rango M1 + trailing ATR), propuesta por un revisor y corregida para compilar en MQL5. Ver CHANGELOG. Sin backtest todavía.

## v6.10 (experimental)
`v6.10/RABBIT_EA_V6_1_GOLD.mq5`: la v6.00 con filtro de momentum, rango mínimo de $3 y break even opcional. Ver CHANGELOG.

# MQL5 Trading Systems

A portfolio of independently developed Expert Advisors (EAs) written in MQL5. The projects demonstrate automated order management, candlestick-based entry logic, configurable trade parameters, execution filters, and account-level risk controls.

> **Important:** These are code samples for engineering review and educational purposes. They are not investment advice or claims of profitability. No live-performance or backtest results are presented. Review the code and test in MetaTrader 5 Strategy Tester and on a demo account before considering any live use.

## Projects

### 1. Crash Index Sell Engine
**File:** `crash-index-sell-engine.mq5`  
A sell-stop management EA designed around a configurable pending-order distance and holding period. Includes spread filtering, daily loss protection, position timing, and pending-order re-placement.

### 2. Rapid Reverse Trail Engine
**File:** `rapid-reverse-trail-engine.mq5`  
A short-duration sell-stop execution system. It trails a pending sell stop, applies a stop-loss after activation, and manages a configurable maximum holding time.

### 3. Bullish Confirmation Entry
**File:** `bullish-confirmation-entry.mq5`  
A candlestick-pattern EA that looks for a bearish candle followed by three bullish candle closes before opening a buy trade. Uses the bearish candle as the stop-loss reference and targets a 1:1 risk-to-reward ratio.

### 4. Crash Dump Recovery Strategy v5.1
**File:** `crash-dump-recovery-v5-1.mq5`  
A state-based entry system that waits for a bearish candle and then three bullish closes before considering a buy. Includes timeframe and spread checks, stop-loss placement, and a 1:1 target.

### 5. Four-Candle Sequence System
**File:** `four-candle-sequence-system.mq5`  
A four-candle directional strategy focused on Gold and the M5 timeframe. Includes configurable risk-based position sizing, direction controls, session and spread filters, and daily trading limits.

## Repository layout

```
.
├── crash-index-sell-engine.mq5
├── rapid-reverse-trail-engine.mq5
├── bullish-confirmation-entry.mq5
├── crash-dump-recovery-v5-1.mq5
└── four-candle-sequence-system.mq5
```

## Review and testing status

- Source files have been prepared for public portfolio use.
- Account-specific licence identifiers and checks have been removed from these public editions.
- The duplicate v5.1 source file has been consolidated into one project.
- A guard was added to the v4.0 EA to prevent a replacement pending order from being placed immediately after a fill is detected.
- The T11 source retains its original 100% daily profit-target default. This is an unusually high setting and should be reviewed; it is not a recommendation.
- Compilation, Strategy Tester validation, and live/demo performance have **not** been independently verified as part of this publication.

## Safety notes

Automated trading can result in substantial losses. Broker execution rules, symbol specifications, spreads, slippage, stop levels, and market conditions can affect behaviour. Test each EA with appropriate historical data and demo trading before any live deployment. Risk settings in the source are configurable examples, not recommended settings.

## Language

- MQL5
- MetaTrader 5 Expert Advisors

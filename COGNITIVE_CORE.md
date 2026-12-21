# LUMI Cognitive Core (Phase 2)

Phase 2 of the "LUMI AI × DRS Cognitive Intelligence Integration" plan: the
cognitive core, the router and the operating modes. The app stays Flutter/Dart;
nothing existing was removed or rewritten.

## Flow of one message

```
ChatPage.send ─► LumiCognitiveCore.respond(history, mode, geminiOptIn)
                   │
                   ├─ CognitiveRouter.route(latest user text, attachments, mode)
                   │    ├─ IntentClassifier      (Arabic + English heuristics)
                   │    ├─ ComplexityEstimator   (simple / medium / complex / extreme)
                   │    └─ RoutingDecision: mode, DRS levels, engines, call budget,
                   │                        needsResearch, needsVerification
                   ├─ InstructionBuilder.build(decision)
                   │    = AiClient.baseSystem + mode/levels/engines/verification text
                   └─ CognitiveExecutor.execute(request)   ◄─ budget-guarded ModelCall
                        └─ SinglePassExecutor: one AiClient.reply(systemInstruction: …)
```

## Files (`lib/cognitive/`)

| File | Role |
|---|---|
| `text_signals.dart` | Arabic folding (diacritics, alef forms, ى/ة, Arabic-Indic digits) and stem/phrase/whole-word keyword matching with Arabic prefix stripping. |
| `intent_classifier.dart` | 13 intents: simple, factual, research, math (incl. logic), coding, planning, creative, forecasting, analysis, file, learning, verification, evaluation. Keywords + regex signals (arithmetic, code, future years, attachments) + a fixed tie-break order. Also detects security-incident wording. |
| `complexity_estimator.dart` | Points from length, mixed intents, depth words, multi-part structure and attachments; 0-1 simple, 2-3 medium, 4-6 complex, 7+ extreme. |
| `drs_levels.dart` | The 15 DRS levels with rank, Arabic/English names and the directive each adds. |
| `thinking_engines.dart` | The 15 thinking engines with Arabic/English names and directives. |
| `cognitive_mode.dart` | AUTO plus the prompt's 11 modes (CHAT, LEARN, RESEARCH, ANALYZE, LOGIC, VERIFY, ENGINEER, INVENT, STRATEGY, EVOLVE, OMNI), each with its directive, core engines and core levels. |
| `cognitive_router.dart` | `RoutingDecision` and the deterministic router. |
| `instruction_builder.dart` | Builds the per-request system instruction on top of LUMI's unchanged base prompt. |
| `lumi_cognitive_core.dart` | Orchestrator, `CognitiveExecutor` interface, `SinglePassExecutor`, call-budget guard. |
| `cognitive.dart` | Barrel export. |

## Decisions

- **Base prompt is preserved.** `AiClient._system` is exposed as
  `AiClient.baseSystem`; every mode instruction starts with it, so LUMI's
  identity and standing rules never change. `AiClient.reply` and `buildBody`
  gained an optional `systemInstruction`; omitted or blank sends the default,
  byte for byte as before.
- **Only what the task needs.** A greeting routes to CHAT with no engines, one
  level and one call. Caps by complexity: engines 1/3/5/8, levels 2/4/6/9,
  budget 1/2/3/4 calls. CHAT is always 1 call; OMNI is 3-4 calls; nothing
  exceeds `CognitiveRouter.maxCalls = 4`. A manual mode always keeps its own
  engines and levels.
- **Security wording** (hacked, breach, اختراق, ثغرة …) adds the master
  prompt's security engine set (analytical, causal, logical, probabilistic,
  strategic, ethical) and forces verification; in Auto it is never plain chat.
- **No faked research.** There is no search service in the app, so a decision
  with `needsResearch` tells the model to say so, not to claim browsing, and
  not to invent references.
- **Verification** uses the prompt's labels (FACT, SOURCE_SUPPORTED,
  LOGICAL_INFERENCE, HYPOTHESIS, UNCERTAIN, OPINION). In Phase 2 it is an
  instruction inside the single call; a separate verification pass is Phase 4.
- **Extension point for multi-pass.** Executors receive a budget-guarded
  `ModelCall`; a draft → verify → synthesise executor can replace
  `SinglePassExecutor` without touching the router, the builder or the UI, and
  it cannot exceed the decision's budget (`CallBudgetExceeded`).
- **UI.** A compact mode picker sits in the composer (Auto by default). After an
  Auto reply it shows the mode Auto chose, e.g. "Auto · Engineer". The choice
  lives for the session only; it is not persisted yet.

## Status

| Item | Status |
|---|---|
| Intent classifier, complexity estimator (ar/en) | IMPLEMENTED |
| 12 modes incl. AUTO and manual override | IMPLEMENTED |
| Router: levels, engines, budget, research/verification flags | IMPLEMENTED |
| Orchestrator with per-mode system instruction, single call | IMPLEMENTED |
| AiClient system-instruction override | IMPLEMENTED |
| Composer mode selector with ar/en strings | IMPLEMENTED |
| Levels and engines as instruction directives | PARTIALLY IMPLEMENTED (Phase 3 gives each engine its own logic and evaluation criteria) |
| Verification as a separate pass | PLANNED (Phase 4) |
| Live research with sources | NOT SUPPORTED (no search service in the app) |
| Persisting the selected mode | PLANNED |

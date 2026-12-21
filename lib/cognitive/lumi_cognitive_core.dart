import '../ai.dart';
import 'cognitive_mode.dart';
import 'cognitive_router.dart';
import 'instruction_builder.dart';

/// One model round trip with an explicit system instruction. [AiClient.reply]
/// fits this shape; tests pass a fake.
typedef ModelCall = Future<String> Function(
  List<Msg> history, {
  required String systemInstruction,
  bool geminiOptIn,
});

/// What an executor receives for one user message.
class CognitiveRequest {
  final List<Msg> history;
  final RoutingDecision decision;
  final String systemInstruction;
  final bool geminiOptIn;

  /// Budget-guarded model call: throws [CallBudgetExceeded] past
  /// [RoutingDecision.callBudget].
  final ModelCall call;

  const CognitiveRequest({
    required this.history,
    required this.decision,
    required this.systemInstruction,
    required this.geminiOptIn,
    required this.call,
  });
}

class CognitiveReply {
  final String text;
  final RoutingDecision decision;
  final int callsUsed;
  const CognitiveReply(this.text, this.decision, this.callsUsed);
}

class CallBudgetExceeded implements Exception {
  final int budget;
  CallBudgetExceeded(this.budget);
  @override
  String toString() => 'Cognitive call budget of $budget exceeded';
}

/// How a routed request is turned into a reply. The core hands every
/// executor a budget-guarded [ModelCall], so a multi-pass executor (draft,
/// verify, synthesise) can be dropped in without changing the router, the
/// instruction builder or the UI, and it can never exceed the call budget.
abstract interface class CognitiveExecutor {
  Future<String> execute(CognitiveRequest request);
}

/// The executor used now: exactly one model call carrying the routed
/// system instruction, whatever the budget allows.
class SinglePassExecutor implements CognitiveExecutor {
  const SinglePassExecutor();
  @override
  Future<String> execute(CognitiveRequest r) => r.call(
    r.history,
    systemInstruction: r.systemInstruction,
    geminiOptIn: r.geminiOptIn,
  );
}

/// LUMI's cognitive orchestrator: routes the latest user message, builds the
/// mode's system instruction on top of LUMI's base prompt, and runs the
/// executor within the decision's call budget.
class LumiCognitiveCore {
  final ModelCall _call;
  final CognitiveRouter router;
  final InstructionBuilder instructions;
  final CognitiveExecutor executor;

  LumiCognitiveCore(
    this._call, {
    this.router = const CognitiveRouter(),
    this.instructions = const InstructionBuilder(),
    this.executor = const SinglePassExecutor(),
  });

  /// The production wiring: every call goes through [client]'s reply with a
  /// system-instruction override.
  factory LumiCognitiveCore.forClient(
    AiClient client, {
    CognitiveRouter router = const CognitiveRouter(),
    CognitiveExecutor executor = const SinglePassExecutor(),
  }) => LumiCognitiveCore(
    (h, {required systemInstruction, geminiOptIn = false}) => client.reply(
      h,
      geminiOptIn: geminiOptIn,
      systemInstruction: systemInstruction,
    ),
    router: router,
    executor: executor,
  );

  /// Routes the latest user turn of [history].
  RoutingDecision route(
    List<Msg> history, {
    CognitiveMode mode = CognitiveMode.auto,
  }) {
    final last = history.lastWhere((m) => m.user, orElse: () => Msg(true, ''));
    return router.route(last.text, attachments: last.files, mode: mode);
  }

  Future<CognitiveReply> respond(
    List<Msg> history, {
    CognitiveMode mode = CognitiveMode.auto,
    bool geminiOptIn = false,
  }) async {
    final decision = route(history, mode: mode);
    var used = 0;
    Future<String> guarded(
      List<Msg> h, {
      required String systemInstruction,
      bool geminiOptIn = false,
    }) {
      if (used >= decision.callBudget) {
        throw CallBudgetExceeded(decision.callBudget);
      }
      used++;
      return _call(
        h,
        systemInstruction: systemInstruction,
        geminiOptIn: geminiOptIn,
      );
    }

    final text = await executor.execute(
      CognitiveRequest(
        history: history,
        decision: decision,
        systemInstruction: instructions.build(decision),
        geminiOptIn: geminiOptIn,
        call: guarded,
      ),
    );
    return CognitiveReply(text, decision, used);
  }
}

import 'dart:convert';

import 'package:flutter/services.dart';

import '../../../../core/l10n/app_language.dart';
import '../../../../domain/safety_rules.dart';

/// Kinds of answer a question can take. Only yes/no exists today; adding a
/// new type needs UI support AND a doctor-approved rule, so unknown types
/// make the whole file invalid.
enum AnswerType { yesNo }

/// One symptom question, read from the versioned JSON configuration.
class Question {
  const Question({
    required this.id,
    required this.order,
    required this.type,
    required this.required,
    required this.clinicalRule,
    required this.text,
  });

  /// Stable ID saved with every answer. Never reuse an ID for a different question.
  final String id;
  final int order;
  final AnswerType type;
  final bool required;
  final ClinicalRule clinicalRule;

  /// Language code (see [AppLanguage.code]) → question text.
  final Map<String, String> text;

  String textFor(AppLanguage language) => text[language.code]!;
}

/// Approval state of a question set, read from its `"status"` field.
enum QuestionSetStatus {
  /// Wording/rules not yet approved — usable for DEMO testing only.
  draftPendingDoctorApproval('draft_pending_doctor_approval'),

  /// Approved by the project doctors — required for clinical assessments.
  doctorApproved('doctor_approved');

  const QuestionSetStatus(this.key);
  final String key;

  static QuestionSetStatus? fromKey(Object? key) => values.where((s) => s.key == key).firstOrNull;
}

/// A versioned set of questions. Its id + version are saved with every
/// assessment so old reports stay readable after the questions change.
class QuestionSet {
  const QuestionSet({
    required this.id,
    required this.version,
    required this.questions,
    this.status = QuestionSetStatus.draftPendingDoctorApproval,
    this.approvedBy,
    this.approvedOn,
  });

  final String id;
  final String version;

  /// Draft sets can never be used in a clinical (non-DEMO) assessment —
  /// enforced in AssessmentService, not only in the UI.
  final QuestionSetStatus status;

  /// Who approved it and when (required when [status] is doctor-approved).
  final String? approvedBy;
  final String? approvedOn;

  bool get isDoctorApproved => status == QuestionSetStatus.doctorApproved;

  /// Sorted by [Question.order].
  final List<Question> questions;

  Question? byId(String id) => questions.where((q) => q.id == id).firstOrNull;

  /// True when every required question has an answer.
  bool isComplete(Map<String, bool> answers) =>
      questions.where((q) => q.required).every((q) => answers.containsKey(q.id));

  /// Parses and VALIDATES a configuration. Throws [QuestionConfigException]
  /// with a readable reason if anything is wrong, so a broken file can never
  /// reach patients half-working.
  factory QuestionSet.fromJson(Map<String, dynamic> json) {
    String str(Map<String, dynamic> m, String key) {
      final v = m[key];
      if (v is! String || v.trim().isEmpty) throw QuestionConfigException('"$key" missing or empty');
      return v;
    }

    final id = str(json, 'id');
    final version = str(json, 'version');

    // Approval status is mandatory and must be a known value. "Approved"
    // also needs a written record of who approved it and when.
    final status = QuestionSetStatus.fromKey(json['status']);
    if (status == null) {
      throw const QuestionConfigException('"status" must be "draft_pending_doctor_approval" or "doctor_approved"');
    }
    String? approvedBy;
    String? approvedOn;
    if (status == QuestionSetStatus.doctorApproved) {
      final approval = json['approval'];
      if (approval is! Map<String, dynamic>) {
        throw const QuestionConfigException('"doctor_approved" needs an "approval" record');
      }
      approvedBy = str(approval, 'approved_by');
      approvedOn = str(approval, 'approved_on');
    }

    final raw = json['questions'];
    if (raw is! List || raw.isEmpty) throw const QuestionConfigException('"questions" must be a non-empty list');

    final seenIds = <String>{};
    final seenOrders = <int>{};
    final questions = <Question>[];
    for (final item in raw) {
      if (item is! Map<String, dynamic>) throw const QuestionConfigException('each question must be an object');
      final qid = str(item, 'id');
      if (!seenIds.add(qid)) throw QuestionConfigException('duplicate question id "$qid"');

      final order = item['order'];
      if (order is! int || !seenOrders.add(order)) {
        throw QuestionConfigException('question "$qid": "order" must be a unique integer');
      }

      final type = switch (item['type']) {
        'yes_no' => AnswerType.yesNo,
        final other => throw QuestionConfigException('question "$qid": unsupported type "$other"'),
      };

      final requiredFlag = item['required'];
      if (requiredFlag is! bool) throw QuestionConfigException('question "$qid": "required" must be true/false');

      final rule = ClinicalRule.fromKey(item['clinical_rule']);
      if (rule == null) throw QuestionConfigException('question "$qid": unknown clinical_rule');
      // The rule in the file must match the doctor-approved rule in code.
      // This stops a text edit from silently changing escalation behaviour.
      if (SafetyRules.approvedRules[qid] != rule) {
        throw QuestionConfigException(
          'question "$qid": clinical_rule "${rule.key}" is not the approved rule in SafetyRules',
        );
      }

      final textJson = item['text'];
      if (textJson is! Map<String, dynamic>) throw QuestionConfigException('question "$qid": "text" missing');
      final text = <String, String>{};
      for (final language in AppLanguage.values) {
        final t = textJson[language.code];
        if (t is! String || t.trim().isEmpty) {
          throw QuestionConfigException('question "$qid": missing text for "${language.code}"');
        }
        text[language.code] = t;
      }

      questions.add(
        Question(id: qid, order: order, type: type, required: requiredFlag, clinicalRule: rule, text: text),
      );
    }

    // Every question with a tier-changing rule in SafetyRules must be asked.
    for (final entry in SafetyRules.approvedRules.entries) {
      if (entry.value != ClinicalRule.recordOnly && !seenIds.contains(entry.key)) {
        throw QuestionConfigException('approved question "${entry.key}" is missing');
      }
    }

    questions.sort((a, b) => a.order.compareTo(b.order));
    return QuestionSet(
      id: id,
      version: version,
      questions: List.unmodifiable(questions),
      status: status,
      approvedBy: approvedBy,
      approvedOn: approvedOn,
    );
  }
}

class QuestionConfigException implements Exception {
  const QuestionConfigException(this.message);
  final String message;
  @override
  String toString() => 'Invalid question configuration: $message';
}

/// Loads the active question set from the app's assets.
abstract final class QuestionSetLoader {
  /// The question file currently in use. To publish new wording, add a new
  /// file with a new "version" and point this constant at it.
  static const activeAsset = 'lib/features/assessment/data/questions/woundcare_symptoms_v1.json';

  static Future<QuestionSet> load([AssetBundle? bundle]) async {
    final raw = await (bundle ?? rootBundle).loadString(activeAsset);
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) throw const QuestionConfigException('file is not a JSON object');
    return QuestionSet.fromJson(decoded);
  }
}

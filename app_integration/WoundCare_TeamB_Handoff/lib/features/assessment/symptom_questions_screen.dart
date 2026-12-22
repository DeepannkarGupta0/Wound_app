import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/l10n/language_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/layout.dart';
import '../../core/widgets/speaker_button.dart';
import '../../services/assessment_service.dart';
import 'analysis_screen.dart';
import 'assessment_draft.dart';
import 'data/questions/question_set.dart';

/// Symptom questions, drawn from the versioned question configuration.
/// The UI knows nothing about the questions themselves; it renders
/// whatever the validated [QuestionSet] contains.
class SymptomQuestionsScreen extends StatefulWidget {
  const SymptomQuestionsScreen({super.key, required this.draft});

  final AssessmentDraft draft;

  @override
  State<SymptomQuestionsScreen> createState() => _SymptomQuestionsScreenState();
}

class _SymptomQuestionsScreenState extends State<SymptomQuestionsScreen> {
  final Map<String, bool> _answers = {};

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    final language = context.language;
    final set = context.services.questions.set;
    final assessments = context.services.assessments;

    // A broken question file — or draft questions in a CLINICAL (real-model)
    // check — must never let a check continue. AssessmentService enforces
    // the same rule again before anything is analysed or saved.
    final String? blockedReason = set == null
        ? s.questionsLoadError
        : (!assessments.canRunWith(set) ? s.clinicalBlockedDraftQuestions : null);
    if (set == null || blockedReason != null) {
      return Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: ScreenBody(
            children: [
              ScreenHeader(title: s.questionsTitle, voice: (_) => blockedReason!),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline_rounded, color: AppColors.alertRed),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Text(blockedReason!, style: theme.textTheme.bodyLarge)),
                ],
              ),
            ],
          ),
        ),
      );
    }
    final draftWithRealModel =
        assessments.mode == AssessmentMode.clinical && AssessmentService.allowDraftClinical && !set.isDoctorApproved;
    final demoWithDraft = assessments.mode == AssessmentMode.demo && !set.isDoctorApproved;

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ScreenBody(
          bottom: PrimaryButton(
            label: s.continueLabel,
            icon: Icons.arrow_forward_rounded,
            onPressed: set.isComplete(_answers)
                ? () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          AnalysisScreen(draft: widget.draft, questionSet: set, answers: Map.unmodifiable(_answers)),
                    ),
                  )
                : null,
          ),
          children: [
            ScreenHeader(
              title: s.questionsTitle,
              subtitle: s.questionsIntro,
              voice: (s) => [s.questionsIntro, for (final q in set.questions) q.textFor(s.language)].join(' '),
            ),
            // DEMO testing / draft development build is clearly separated from clinical use.
            if (demoWithDraft || draftWithRealModel) ...[
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.warningAmber,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.science_outlined, color: AppColors.ink),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        demoWithDraft ? s.demoDraftQuestions : s.draftClinicalWarning,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            for (final (index, question) in set.questions.indexed) ...[
              _QuestionCard(
                number: index + 1,
                question: question,
                text: question.textFor(language),
                answer: _answers[question.id],
                onAnswer: (value) => setState(() => _answers[question.id] = value),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
          ],
        ),
      ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.number,
    required this.question,
    required this.text,
    required this.answer,
    required this.onAnswer,
  });

  final int number;
  final Question question;
  final String text;
  final bool? answer;
  final ValueChanged<bool> onAnswer;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.paleGreen,
                child: Text('$number', style: theme.textTheme.labelLarge?.copyWith(color: AppColors.forestGreen)),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text(text, style: theme.textTheme.titleMedium)),
              // Question text is dynamic, so it is read by text-to-speech in
              // the speech language (Hinglish is spoken from the Hindi text).
              SpeakerButton(text: (s) => question.textFor(s.language)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          switch (question.type) {
            AnswerType.yesNo => Row(
              children: [
                Expanded(
                  child: _AnswerButton(label: s.yes, selected: answer == true, onTap: () => onAnswer(true)),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: _AnswerButton(label: s.no, selected: answer == false, onTap: () => onAnswer(false)),
                ),
              ],
            ),
          },
        ],
      ),
    );
  }
}

class _AnswerButton extends StatelessWidget {
  const _AnswerButton({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: selected
        ? FilledButton.icon(onPressed: onTap, icon: const Icon(Icons.check_rounded), label: Text(label))
        : OutlinedButton(onPressed: onTap, child: Text(label)),
  );
}

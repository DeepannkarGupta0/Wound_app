import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/l10n/language_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/layout.dart';
import '../../core/widgets/speaker_button.dart';
import '../../services/assessment_service.dart';
import 'assessment_draft.dart';
import 'data/questions/question_set.dart';
import 'result_screen.dart';

/// Runs the model + safety rules and saves the result.
class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key, required this.draft, required this.questionSet, required this.answers});

  final AssessmentDraft draft;
  final QuestionSet questionSet;
  final Map<String, bool> answers;

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

enum _Status { running, needsRetake, failed, blocked }

class _AnalysisScreenState extends State<AnalysisScreen> {
  _Status _status = _Status.running;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _run();
    }
  }

  Future<void> _run() async {
    setState(() => _status = _Status.running);
    final services = context.services;
    final session = context.sessionNoListen;
    final navigator = Navigator.of(context);
    final draft = widget.draft;
    try {
      final outcome = await services.assessments.run(
        patientId: session.patient!.id,
        photos: draft.photos,
        primaryIndex: draft.primaryIndex,
        questionSet: widget.questionSet,
        answers: widget.answers,
        woundId: draft.target.woundId,
        newRegion: draft.target.woundId == null ? draft.target.region : null,
      );
      if (!mounted) return;
      switch (outcome) {
        case NeedsRetake():
          setState(() => _status = _Status.needsRetake);
        case Saved(:final assessmentId):
          session.dataChanged();
          // Clear the flow pages so "back" cannot save the same check twice.
          await navigator.pushAndRemoveUntil(
            MaterialPageRoute<void>(
              builder: (_) => ResultScreen(assessmentId: assessmentId, onDone: draft.onFinished),
            ),
            (route) => route.isFirst,
          );
      }
    } on ClinicalUseBlocked {
      // Defensive: the questions screen already blocks this case.
      if (mounted) setState(() => _status = _Status.blocked);
    } catch (_) {
      if (mounted) setState(() => _status = _Status.failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    return PopScope(
      canPop: _status != _Status.running,
      child: Scaffold(
        appBar: AppBar(automaticallyImplyLeading: _status != _Status.running),
        body: SafeArea(
          child: switch (_status) {
            _Status.running => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: AppColors.forestGreen),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    // The DEMO model never looks at the photo — don't say it does.
                    context.services.assessments.mode == AssessmentMode.demo ? s.demoAnalysing : s.analysing,
                    style: theme.textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            _Status.needsRetake => ScreenBody(
              bottom: PrimaryButton(label: s.retake, icon: Icons.camera_alt_rounded, onPressed: widget.draft.onRetake),
              children: [
                ScreenHeader(
                  title: s.needRetakeTitle,
                  voice: (s) => '${s.needRetakeTitle}. ${s.needRetakeBody}',
                  clipKey: 'needRetake',
                ),
                Text(s.needRetakeBody, style: theme.textTheme.bodyLarge),
              ],
            ),
            _Status.failed => ScreenBody(
              bottom: PrimaryButton(label: s.tryAgain, icon: Icons.refresh_rounded, onPressed: _run),
              children: [
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, color: AppColors.alertRed),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: Text(s.somethingWentWrong, style: theme.textTheme.bodyLarge)),
                    SpeakerButton(text: (s) => s.somethingWentWrong),
                  ],
                ),
              ],
            ),
            _Status.blocked => ScreenBody(
              children: [
                const SizedBox(height: AppSpacing.lg),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.block_rounded, color: AppColors.alertRed),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: Text(s.clinicalBlockedDraftQuestions, style: theme.textTheme.bodyLarge)),
                  ],
                ),
              ],
            ),
          },
        ),
      ),
    );
  }
}

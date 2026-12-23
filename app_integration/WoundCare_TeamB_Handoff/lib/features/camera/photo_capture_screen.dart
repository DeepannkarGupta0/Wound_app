import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/language_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/speaker_button.dart';
import '../../data/wound_repository.dart';
import '../../domain/image_quality.dart';
import '../../services/assessment_service.dart';
import '../assessment/assessment_draft.dart';
import '../assessment/symptom_questions_screen.dart';

/// One photo during capture. [report] is null while its check is running.
class _Shot {
  _Shot(this.jpeg);
  final Uint8List jpeg;
  QualityReport? report;
}

enum _Camera { starting, live, permissionDenied, unavailable }

/// Smart photo guide for up to 4 photos of ONE wound.
/// Each photo gets its own quality check. A passed check only means the
/// photo is clear — never that the wound is safe.
class PhotoCaptureScreen extends StatefulWidget {
  const PhotoCaptureScreen({super.key, required this.target, required this.onFinished});

  final AssessmentTarget target;
  final VoidCallback onFinished;

  @override
  State<PhotoCaptureScreen> createState() => _PhotoCaptureScreenState();
}

class _PhotoCaptureScreenState extends State<PhotoCaptureScreen> with WidgetsBindingObserver {
  static const _max = WoundRepository.maxPhotosPerAssessment;

  CameraController? _controller;
  _Camera _camera = _Camera.starting;
  bool _capturing = false;
  bool _picking = false;

  final List<_Shot> _shots = [];
  int _primary = 0;

  /// Photo shown large for review; null = live camera.
  int? _viewing;

  /// When set, the next capture replaces this photo (Retake).
  int? _replace;

  bool get _allPassed => _shots.isNotEmpty && _shots.every((s) => s.report?.passed == true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _releaseCamera();
    } else if (state == AppLifecycleState.resumed && _viewing == null && _controller == null) {
      _startCamera();
    }
  }

  Future<void> _releaseCamera() async {
    final c = _controller;
    _controller = null;
    if (mounted && _camera == _Camera.live) setState(() => _camera = _Camera.starting);
    await c?.dispose();
  }

  Future<void> _startCamera() async {
    if (_controller != null) return;
    setState(() => _camera = _Camera.starting);
    try {
      // Some faulty camera drivers never answer; don't spin forever.
      final cameras = await availableCameras().timeout(const Duration(seconds: 10));
      if (cameras.isEmpty) {
        if (mounted) setState(() => _camera = _Camera.unavailable);
        return;
      }
      final back = cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cameras.first);
      // 'high' (≈720p) is enough detail for the models and light on memory.
      final controller = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      await controller.setFlashMode(FlashMode.off);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _camera = _Camera.live;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      final denied = e.code.startsWith('CameraAccessDenied') || e.code == 'CameraAccessRestricted';
      setState(() => _camera = denied ? _Camera.permissionDenied : _Camera.unavailable);
    } catch (_) {
      if (mounted) setState(() => _camera = _Camera.unavailable);
    }
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (controller == null || _capturing || _picking) return;
    if (_replace == null && _shots.length >= _max) return;
    setState(() => _capturing = true);
    try {
      final file = await controller.takePicture();
      final bytes = await file.readAsBytes();
      // The camera writes a temporary JPEG to the app cache; delete it so the
      // only copy ends up in the encrypted database.
      try {
        await File(file.path).delete();
      } catch (_) {}
      if (!mounted) return;
      final shot = _Shot(bytes);
      final int index;
      if (_replace != null) {
        index = _replace!;
        _shots[index] = shot;
      } else {
        _shots.add(shot);
        index = _shots.length - 1;
      }
      setState(() {
        _replace = null;
        _viewing = index;
        _capturing = false;
      });
      // Pause the preview while reviewing (saves battery), check in background.
      try {
        await controller.pausePreview();
      } catch (_) {}
      final report = await compute(ImageQuality.check, bytes);
      if (!mounted || !identical(_shots.elementAtOrNull(index), shot)) return;
      setState(() => shot.report = report);
    } catch (_) {
      if (!mounted) return;
      setState(() => _capturing = false);
      showMessage(context, context.strings.somethingWentWrong);
    }
  }

  /// Lets the user pick one or more photos already on the phone (gallery).
  /// Uses the same quality check and photo limit as the camera flow.
  Future<void> _pickFromGallery({int? replace}) async {
    if (_picking || _capturing) return;
    final replaceSlot = replace;
    if (replaceSlot == null && _shots.length >= _max) return;
    setState(() => _picking = true);
    try {
      final picker = ImagePicker();
      final List<XFile> picked;
      if (replaceSlot != null) {
        final one = await picker.pickImage(source: ImageSource.gallery, requestFullMetadata: false);
        picked = one == null ? const [] : [one];
      } else {
        picked = await picker.pickMultiImage(requestFullMetadata: false);
      }
      if (!mounted) return;
      if (picked.isEmpty) {
        setState(() => _picking = false);
        return;
      }
      final slots = replaceSlot != null ? 1 : (_max - _shots.length);
      final chosen = picked.take(slots).toList();
      var added = 0;
      var firstIndex = -1;
      var unreadable = false;
      for (final file in chosen) {
        if (!mounted) return;
        Uint8List raw;
        try {
          raw = await file.readAsBytes();
        } catch (_) {
          unreadable = true;
          continue;
        }
        // The picker makes a temporary copy in the app cache; remove it so
        // the only copy ends up in the encrypted database. Never touch the
        // original file in the phone's gallery.
        final path = file.path.replaceAll('\\', '/');
        if (path.contains('/cache/')) {
          try {
            await File(file.path).delete();
          } catch (_) {}
        }
        final jpeg = await compute(preparePickedPhoto, raw);
        if (jpeg == null) {
          unreadable = true;
          continue;
        }
        if (!mounted) return;
        final shot = _Shot(jpeg);
        final int index;
        if (replaceSlot != null) {
          index = replaceSlot;
          setState(() {
            _shots[index] = shot;
            _replace = null;
            _viewing = index;
          });
        } else {
          if (_shots.length >= _max) break;
          index = _shots.length;
          setState(() {
            _shots.add(shot);
            if (firstIndex < 0) firstIndex = index;
            _viewing = index;
          });
        }
        added++;
        // Pause the preview while a photo is shown (saves battery).
        try {
          await _controller?.pausePreview();
        } catch (_) {}
        final report = await compute(ImageQuality.check, jpeg);
        if (!mounted || !identical(_shots.elementAtOrNull(index), shot)) return;
        setState(() => shot.report = report);
        if (replaceSlot != null) break;
      }
      if (!mounted) return;
      setState(() {
        _picking = false;
        if (firstIndex >= 0 && replaceSlot == null) _viewing = firstIndex;
      });
      if (added == 0 && unreadable) {
        showMessage(context, context.strings.qualityUnreadable);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _picking = false);
      showMessage(context, context.strings.somethingWentWrong);
    }
  }

  Future<void> _goLive({int? replace}) async {
    setState(() {
      _replace = replace;
      _viewing = null;
    });
    if (_controller == null) {
      await _startCamera();
    } else {
      try {
        await _controller!.resumePreview();
      } catch (_) {}
    }
  }

  void _remove(int i) {
    setState(() {
      _shots.removeAt(i);
      if (_primary == i) {
        _primary = 0;
      } else if (_primary > i) {
        _primary--;
      }
      if (_shots.isEmpty) {
        _viewing = null;
      } else {
        _viewing = i.clamp(0, _shots.length - 1);
      }
    });
    if (_shots.isEmpty) _goLive();
  }

  Future<void> _continue() async {
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    await _releaseCamera(); // not needed while answering questions
    if (!mounted) return;
    final draft = AssessmentDraft(
      target: widget.target,
      photos: [for (final s in _shots) CapturedPhoto(jpeg: s.jpeg, quality: s.report!)],
      primaryIndex: _primary,
      onFinished: widget.onFinished,
      onRetake: () {
        // Back to this screen with an empty set of photos.
        navigator.popUntil((r) => r == route);
        if (!mounted) return;
        setState(() {
          _shots.clear();
          _primary = 0;
        });
        _goLive();
      },
    );
    await navigator.push(MaterialPageRoute<void>(builder: (_) => SymptomQuestionsScreen(draft: draft)));
    // Came back with Back: show the photos again (camera stays off until needed).
    if (mounted && _shots.isNotEmpty && _viewing == null) setState(() => _viewing = _primary);
  }

  Future<void> _confirmLeave() async {
    final s = context.strings;
    final ok = await confirmAction(context, message: s.confirmDiscardPhotos, confirmLabel: s.discard);
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final viewing = _viewing;
    return PopScope(
      canPop: _shots.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('${s.cameraTitle} · ${s.region(widget.target.region)}'),
          actions: [
            SpeakerButton(text: (s) => s.cameraVoice, clipKey: 'cameraVoice'),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: viewing == null ? _liveView(context) : _review(viewing)),
                    const SizedBox(height: AppSpacing.sm),
                    _thumbnails(context),
                    const SizedBox(height: AppSpacing.sm),
                    if (viewing == null) _instructions(context) else _feedback(context, _shots[viewing]),
                    const SizedBox(height: AppSpacing.sm),
                    ..._actions(context),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _frame(Widget child) => ClipRRect(
    borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
    child: ColoredBox(color: AppColors.cameraBackdrop, child: child),
  );

  Widget _message(IconData icon, String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: AppColors.softGreen),
          const SizedBox(height: AppSpacing.md),
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.white),
          ),
        ],
      ),
    ),
  );

  Widget _liveView(BuildContext context) {
    final s = context.strings;
    return _frame(switch (_camera) {
      _Camera.live => Stack(
        fit: StackFit.expand,
        children: [
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: 1000,
              height: 1000 * _controller!.value.aspectRatio, // preview is landscape-oriented
              child: CameraPreview(_controller!),
            ),
          ),
          const _FramingGuide(),
          if (_capturing || _picking) const Center(child: CircularProgressIndicator(color: AppColors.white)),
        ],
      ),
      _Camera.permissionDenied => _message(Icons.no_photography_outlined, s.cameraPermissionDenied),
      _Camera.unavailable => _message(Icons.no_photography_outlined, s.cameraUnavailable),
      _Camera.starting => const Center(child: CircularProgressIndicator(color: AppColors.softGreen)),
    });
  }

  Widget _review(int i) {
    final shot = _shots[i];
    return _frame(
      Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(shot.jpeg, fit: BoxFit.cover, cacheWidth: 900, gaplessPlayback: true),
          Positioned(
            left: 12,
            top: 12,
            child: _NumberBadge(number: i + 1, primary: i == _primary),
          ),
          if (shot.report == null)
            ColoredBox(
              color: const Color(0x99000000),
              child: _message(Icons.hourglass_top_rounded, context.strings.checkingPhoto),
            ),
        ],
      ),
    );
  }

  Widget _thumbnails(BuildContext context) {
    final s = context.strings;
    return SizedBox(
      height: 72,
      child: Row(
        children: [
          for (var i = 0; i < _max; i++) ...[
            Expanded(
              child: i < _shots.length
                  ? _Thumb(
                      shot: _shots[i],
                      number: i + 1,
                      primary: i == _primary,
                      selected: i == _viewing,
                      label: s.photoLabel(i + 1),
                      onTap: () => setState(() => _viewing = i),
                    )
                  : _EmptySlot(
                      label: s.addPhoto,
                      onTap: i == _shots.length && _viewing != null ? () => _goLive() : null,
                    ),
            ),
            if (i < _max - 1) const SizedBox(width: AppSpacing.sm),
          ],
        ],
      ),
    );
  }

  Widget _instructions(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.forestGreen, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        line(Icons.center_focus_strong_rounded, s.cameraInstruction),
        line(Icons.visibility_off_outlined, s.cameraPrivacyTip),
        if (_replace == null && _shots.length >= _max) line(Icons.info_outline_rounded, s.maxPhotosReached),
      ],
    );
  }

  Widget _feedback(BuildContext context, _Shot shot) {
    final s = context.strings;
    final theme = Theme.of(context);
    final report = shot.report;
    if (report == null) return const SizedBox(height: 48);
    final ok = report.passed;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm + 4),
      decoration: BoxDecoration(
        color: ok ? AppColors.paleGreen : AppColors.warningAmber,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            color: ok ? AppColors.forestGreen : AppColors.ink,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: ok
                  ? [
                      Text(s.photoOk, style: theme.textTheme.titleMedium),
                      Text(s.photoOkNote, style: theme.textTheme.bodySmall),
                    ]
                  : [
                      for (final issue in report.issues)
                        Text(s.qualityIssue(issue), style: theme.textTheme.titleMedium),
                    ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _actions(BuildContext context) {
    final s = context.strings;
    final viewing = _viewing;

    // Camera problem: one way forward.
    if (viewing == null && (_camera == _Camera.permissionDenied || _camera == _Camera.unavailable)) {
      return [
        PrimaryButton(label: s.tryAgain, icon: Icons.refresh_rounded, onPressed: _startCamera),
        const SizedBox(height: AppSpacing.sm),
        SecondaryButton(
          label: s.uploadFromGallery,
          icon: Icons.photo_library_outlined,
          onPressed: _picking || _capturing ? null : () => _pickFromGallery(replace: _replace),
        ),
      ];
    }

    if (viewing == null) {
      final full = _replace == null && _shots.length >= _max;
      return [
        PrimaryButton(
          label: _replace != null ? s.retake : (_shots.isEmpty ? s.takePhoto : s.addPhoto),
          icon: Icons.camera_alt_rounded,
          onPressed: _camera == _Camera.live && !_capturing && !_picking && !full ? _capture : null,
        ),
        const SizedBox(height: AppSpacing.sm),
        SecondaryButton(
          label: s.uploadFromGallery,
          icon: Icons.photo_library_outlined,
          onPressed: !_capturing && !_picking && !full ? () => _pickFromGallery(replace: _replace) : null,
        ),
        if (_shots.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          SecondaryButton(
            label: s.continueLabel,
            icon: Icons.arrow_forward_rounded,
            onPressed: _allPassed ? _continue : null,
          ),
        ],
      ];
    }

    final shot = _shots[viewing];
    if (shot.report == null) return const [SizedBox(height: AppSpacing.buttonHeight)];

    // Reviewing a failed photo: retake it (or remove it).
    if (!shot.report!.passed) {
      return [
        PrimaryButton(
          label: s.retake,
          icon: Icons.refresh_rounded,
          onPressed: _picking ? null : () => _goLive(replace: viewing),
        ),
        const SizedBox(height: AppSpacing.xs),
        SecondaryButton(
          label: s.uploadFromGallery,
          icon: Icons.photo_library_outlined,
          onPressed: _picking ? null : () => _pickFromGallery(replace: viewing),
        ),
        const SizedBox(height: AppSpacing.xs),
        Center(
          child: TextButton.icon(
            onPressed: () => _remove(viewing),
            icon: const Icon(Icons.delete_outline_rounded),
            label: Text(s.removePhoto),
          ),
        ),
      ];
    }

    // Reviewing a good photo.
    return [
      Wrap(
        alignment: WrapAlignment.center,
        spacing: AppSpacing.xs,
        children: [
          if (_shots.length < _max)
            TextButton.icon(
              onPressed: _picking ? null : () => _goLive(),
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(s.addPhoto),
            ),
          TextButton.icon(
            onPressed: _picking ? null : () => _pickFromGallery(replace: viewing),
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(s.uploadFromGallery),
          ),
          TextButton.icon(
            onPressed: _picking ? null : () => _goLive(replace: viewing),
            icon: const Icon(Icons.refresh_rounded),
            label: Text(s.retake),
          ),
          if (viewing != _primary)
            TextButton.icon(
              onPressed: () => setState(() => _primary = viewing),
              icon: const Icon(Icons.star_outline_rounded),
              label: Text(s.makePrimary),
            ),
          TextButton.icon(
            onPressed: () => _remove(viewing),
            icon: const Icon(Icons.delete_outline_rounded),
            label: Text(s.removePhoto),
          ),
        ],
      ),
      if (!_allPassed)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: Text(s.photoNeedsRetake, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
        ),
      PrimaryButton(
        label: s.continueLabel,
        icon: Icons.arrow_forward_rounded,
        onPressed: _allPassed ? _continue : null,
      ),
    ];
  }
}

class _FramingGuide extends StatelessWidget {
  const _FramingGuide();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Center(
      child: FractionallySizedBox(
        widthFactor: 0.72,
        child: AspectRatio(
          aspectRatio: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.white, width: 3),
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            ),
          ),
        ),
      ),
    ),
  );
}

class _NumberBadge extends StatelessWidget {
  const _NumberBadge({required this.number, required this.primary});
  final int number;
  final bool primary;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: AppColors.forestGreen, borderRadius: BorderRadius.circular(999)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$number', style: Theme.of(context).textTheme.labelLarge?.copyWith(color: AppColors.white)),
        if (primary) ...[
          const SizedBox(width: 4),
          const Icon(Icons.star_rounded, size: 18, color: AppColors.warningAmber),
          const SizedBox(width: 2),
          Text(
            context.strings.primaryLabel,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(color: AppColors.white),
          ),
        ],
      ],
    ),
  );
}

class _Thumb extends StatelessWidget {
  const _Thumb({
    required this.shot,
    required this.number,
    required this.primary,
    required this.selected,
    required this.label,
    required this.onTap,
  });

  final _Shot shot;
  final int number;
  final bool primary;
  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final failed = shot.report != null && !shot.report!.passed;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(
              color: selected ? AppColors.forestGreen : (failed ? AppColors.warningAmber : AppColors.border),
              width: selected || failed ? 3 : 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd - 2),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.memory(shot.jpeg, fit: BoxFit.cover, cacheWidth: 180, gaplessPlayback: true),
                Positioned(
                  left: 4,
                  top: 4,
                  child: CircleAvatar(
                    radius: 11,
                    backgroundColor: AppColors.forestGreen,
                    child: Text(
                      '$number',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: AppColors.white),
                    ),
                  ),
                ),
                if (primary)
                  const Positioned(right: 4, top: 4, child: Icon(Icons.star_rounded, color: AppColors.warningAmber)),
                if (shot.report == null)
                  const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.white),
                    ),
                  ),
                if (failed)
                  const Positioned(
                    right: 4,
                    bottom: 4,
                    child: Icon(Icons.error_rounded, color: AppColors.warningAmber),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptySlot extends StatelessWidget {
  const _EmptySlot({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    label: label,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.paleGreen,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(color: AppColors.softGreen),
        ),
        child: Icon(Icons.add_a_photo_outlined, color: onTap == null ? AppColors.softGreen : AppColors.forestGreen),
      ),
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/services/hybrid_ai_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../logic/lesson/lesson_bloc.dart';
import '../../../logic/lesson/lesson_event.dart';
import '../../widgets/hybrid_source_badge.dart';

class ReflectionModal extends StatefulWidget {
  final String userId;
  final String lessonId;
  final String prompt;
  final String? lessonHook;

  const ReflectionModal({
    super.key,
    required this.userId,
    required this.lessonId,
    required this.prompt,
    this.lessonHook,
  });

  @override
  State<ReflectionModal> createState() => _ReflectionModalState();
}

class _ReflectionModalState extends State<ReflectionModal> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _isSubmitting = false;
  bool _isCoaching = false;
  HybridAIResult? _coachResult;
  String? _coachError;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _requestSocraticNudge() async {
    FocusScope.of(context).unfocus();
    final note = _controller.text.trim();
    if (note.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Write a sentence first so the private coach can respond.'),
        ),
      );
      return;
    }

    setState(() {
      _isCoaching = true;
      _coachError = null;
    });

    try {
      final result = await HybridAIService().generateSocraticReflection(
        reflectionPrompt: widget.prompt,
        userReflection: note,
        lessonContext: widget.lessonHook,
      );
      if (!mounted) return;
      setState(() {
        _coachResult = result;
        _isCoaching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _coachError = e.toString();
        _isCoaching = false;
      });
    }
  }

  void _submitReflection() {
    FocusScope.of(context).unfocus();
    final note = _controller.text.trim();
    if (note.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please write a short reflection before completing.')),
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    context.read<LessonBloc>().add(
      CompleteLesson(
        userId: widget.userId,
        lessonId: widget.lessonId,
        reflectionNote: note,
      ),
    );

    Navigator.pop(context);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Lesson completed! Your daily streak has been updated.'),
        backgroundColor: AppColors.success,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.of(context).size.height;
    final isKeyboardOpen = bottomInset > 0 || _focusNode.hasFocus;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      behavior: HitTestBehavior.opaque,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Container(
            constraints: BoxConstraints(
              maxHeight: screenHeight * 0.88,
            ),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(AppShapes.bottomSheetRadius),
                topRight: Radius.circular(AppShapes.bottomSheetRadius),
              ),
            ),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const SizedBox(width: 40),
                      Expanded(
                        child: Text(
                          'Daily Reflection',
                          style: AppTypography.h3,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      SizedBox(
                        width: 40,
                        child: isKeyboardOpen
                            ? IconButton(
                                icon: const Icon(Icons.keyboard_hide_rounded, size: 22),
                                color: AppColors.textSecondary,
                                tooltip: 'Dismiss Keyboard',
                                onPressed: () => FocusScope.of(context).unfocus(),
                              )
                            : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      widget.prompt,
                      style: AppTypography.body.copyWith(
                        fontWeight: FontWeight.w500,
                        color: AppColors.secondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'YOUR REFLECTION',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          fontSize: 11,
                        ),
                      ),
                      if (isKeyboardOpen)
                        GestureDetector(
                          onTap: () => FocusScope.of(context).unfocus(),
                          child: Text(
                            'Done',
                            style: AppTypography.uiSemiBold.copyWith(
                              color: AppColors.primary,
                              fontSize: 13,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    maxLines: 4,
                    maxLength: 300,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'How does this apply to your life? Jot down a quick reflection...',
                      hintMaxLines: 2,
                    ),
                    style: AppTypography.body,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _isCoaching ? null : _requestSocraticNudge,
                    icon: _isCoaching
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.lock_outline_rounded, size: 18),
                    label: Text(
                      _isCoaching
                          ? 'Thinking privately on-device...'
                          : 'Private Socratic Nudge (On-Device AI)',
                    ),
                  ),
                  if (_coachError != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _coachError!,
                      style: AppTypography.caption.copyWith(color: AppColors.error),
                    ),
                  ],
                  if (_coachResult != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          HybridSourceBadge(result: _coachResult!),
                          const SizedBox(height: 8),
                          Text(
                            _coachResult!.text,
                            style: AppTypography.body.copyWith(
                              fontSize: 14,
                              color: AppColors.secondary,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _isSubmitting ? null : _submitReflection,
                    child: _isSubmitting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Text('Save Journal & Complete Lesson'),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () {
                      FocusScope.of(context).unfocus();
                      Navigator.pop(context);
                    },
                    child: const Text('Maybe Later'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

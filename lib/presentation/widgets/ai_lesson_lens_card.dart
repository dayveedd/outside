import 'package:flutter/material.dart';
import '../../core/services/hybrid_ai_service.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/lesson.dart';
import 'hybrid_source_badge.dart';

class AiLessonLensCard extends StatefulWidget {
  final Lesson lesson;

  const AiLessonLensCard({super.key, required this.lesson});

  @override
  State<AiLessonLensCard> createState() => _AiLessonLensCardState();
}

class _AiLessonLensCardState extends State<AiLessonLensCard> {
  LessonLensType? _activeLens;
  bool _isLoading = false;
  HybridAIResult? _result;
  String? _error;

  @override
  void didUpdateWidget(covariant AiLessonLensCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lesson.id != widget.lesson.id) {
      setState(() {
        _activeLens = null;
        _result = null;
        _error = null;
        _isLoading = false;
      });
    }
  }

  Future<void> _runLens(LessonLensType lensType) async {
    setState(() {
      _activeLens = lensType;
      _isLoading = true;
      _error = null;
    });

    try {
      final result = await HybridAIService().generateLessonLens(
        lesson: widget.lesson,
        lensType: lensType,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppShapes.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  size: 16,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'HYBRID AI LENS',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        fontSize: 10,
                      ),
                    ),
                    Text(
                      'Explore this idea offline on-device or grounded in the cloud',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildLensChip(
                type: LessonLensType.quickTakeaway,
                icon: Icons.bolt_rounded,
                label: 'ELI5 & Analogy',
                hint: 'Local',
              ),
              _buildLensChip(
                type: LessonLensType.devilsAdvocate,
                icon: Icons.balance_rounded,
                label: "Devil's Advocate",
                hint: 'Local',
              ),
              _buildLensChip(
                type: LessonLensType.liveWorldContext,
                icon: Icons.public_rounded,
                label: 'Live World Context',
                hint: 'Cloud',
              ),
            ],
          ),
          if (_isLoading) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Text(
                  _activeLens == LessonLensType.liveWorldContext
                      ? 'Grounding with Gemini Cloud + Google Search...'
                      : 'Running Hybrid AI (On-Device preferred)...',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ] else if (_error != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Text(
                _error!,
                style: AppTypography.caption.copyWith(
                  color: AppColors.error,
                  fontSize: 12,
                ),
              ),
            ),
          ] else if (_result != null) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HybridSourceBadge(result: _result!),
                  const SizedBox(height: 10),
                  Text(
                    _result!.text,
                    style: AppTypography.body.copyWith(
                      fontSize: 15,
                      height: 1.5,
                    ),
                  ),
                  if (_result!.fallbackReason != null && !_result!.isOnDevice) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Routing note: ${_result!.fallbackReason}',
                      style: AppTypography.caption.copyWith(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLensChip({
    required LessonLensType type,
    required IconData icon,
    required String label,
    required String hint,
  }) {
    final isSelected = _activeLens == type;
    return ChoiceChip(
      selected: isSelected,
      avatar: Icon(
        icon,
        size: 15,
        color: isSelected ? Colors.white : AppColors.primary,
      ),
      label: Text(
        '$label • $hint',
        style: TextStyle(
          color: isSelected ? Colors.white : AppColors.textPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      backgroundColor: AppColors.background,
      selectedColor: AppColors.primary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isSelected ? AppColors.primary : AppColors.border,
        ),
      ),
      onSelected: _isLoading ? null : (_) => _runLens(type),
    );
  }
}

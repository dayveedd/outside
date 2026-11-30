import 'package:flutter/material.dart';
import '../../core/services/hybrid_ai_service.dart';
import '../../core/theme/app_theme.dart';
import 'editorial_card.dart';
import 'hybrid_source_badge.dart';

class BlindspotBridgeSheet extends StatefulWidget {
  final List<String> completedCategories;
  final List<String> recentReflections;

  const BlindspotBridgeSheet({
    super.key,
    required this.completedCategories,
    required this.recentReflections,
  });

  static const List<String> defaultDomains = [
    'Gaming & Play',
    'Arts & Craft',
    'Social Dynamics',
    'Science & Nature',
    'Cognitive Science',
    'Music & Sound',
    'Everyday Oddities',
    'Philosophy & Mind',
  ];

  static Future<void> show(
    BuildContext context, {
    required List<String> completedCategories,
    required List<String> recentReflections,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BlindspotBridgeSheet(
        completedCategories: completedCategories,
        recentReflections: recentReflections,
      ),
    );
  }

  @override
  State<BlindspotBridgeSheet> createState() => _BlindspotBridgeSheetState();
}

class _BlindspotBridgeSheetState extends State<BlindspotBridgeSheet> {
  bool _isRunning = false;
  BlindspotBridgeResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _generateBridge();
  }

  Future<void> _generateBridge() async {
    setState(() {
      _isRunning = true;
      _error = null;
    });

    try {
      final result = await HybridAIService().generateBlindspotBridge(
        completedCategories: widget.completedCategories,
        recentReflections: widget.recentReflections,
        allCategories: BlindspotBridgeSheet.defaultDomains,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _isRunning = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isRunning = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      height: screenHeight * 0.9,
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(AppShapes.bottomSheetRadius),
          topRight: Radius.circular(AppShapes.bottomSheetRadius),
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                const Icon(Icons.hub_outlined, color: AppColors.primary, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Echo-Chamber Blindspot Bridge',
                        style: AppTypography.uiSemiBold.copyWith(
                          fontSize: 16,
                          color: AppColors.secondary,
                        ),
                      ),
                      Text(
                        '2-Stage Privacy-Preserving Hybrid AI Pipeline',
                        style: AppTypography.caption.copyWith(fontSize: 11),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _isRunning
                ? _buildLoadingState()
                : _error != null
                    ? _buildErrorState()
                    : _buildResultState(_result!),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 24),
            Text(
              'Synthesizing Your Bridge Lesson...',
              style: AppTypography.h3.copyWith(
                fontSize: 18,
                color: AppColors.secondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            _buildStageTile(
              icon: Icons.lock_outline_rounded,
              title: 'Stage 1 • On-Device Privacy Extraction',
              subtitle:
                  'Extracting abstract curiosity themes locally so raw journal notes stay on your phone.',
            ),
            const SizedBox(height: 12),
            _buildStageTile(
              icon: Icons.cloud_outlined,
              title: 'Stage 2 • Cloud Bridge Generation',
              subtitle:
                  'Sending only anonymized themes to Gemini Cloud to craft a structured cross-disciplinary lesson.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStageTile({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.uiSemiBold.copyWith(fontSize: 13)),
                const SizedBox(height: 2),
                Text(subtitle, style: AppTypography.caption.copyWith(fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 40),
            const SizedBox(height: 12),
            Text(
              _error ?? 'Could not generate Bridge Lesson.',
              textAlign: TextAlign.center,
              style: AppTypography.body.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _generateBridge,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultState(BlindspotBridgeResult data) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'HYBRID PIPELINE TRACE',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    fontSize: 10,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Stage 1: Anonymized Themes Extracted',
                  style: AppTypography.uiSemiBold.copyWith(fontSize: 12),
                ),
                const SizedBox(height: 6),
                HybridSourceBadge(result: data.stage1Meta),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: data.extractedThemes
                      .map(
                        (theme) => Chip(
                          label: Text(
                            theme,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.secondary,
                            ),
                          ),
                          backgroundColor: const Color(0xFFF1F5F9),
                          side: BorderSide.none,
                          visualDensity: VisualDensity.compact,
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                Text(
                  'Stage 2: Custom Bridge (${data.favoriteDomain} → ${data.blindspotDomain})',
                  style: AppTypography.uiSemiBold.copyWith(fontSize: 12),
                ),
                const SizedBox(height: 6),
                HybridSourceBadge(result: data.stage2Meta),
              ],
            ),
          ),
          const SizedBox(height: 16),
          EditorialCard(lesson: data.bridgeLesson, isAlternative: true),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _generateBridge,
            icon: const Icon(Icons.auto_awesome_rounded),
            label: const Text('Generate Another Bridge'),
          ),
        ],
      ),
    );
  }
}
